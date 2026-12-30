import "dart:async";

import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:path/path.dart" as p;
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/file_size.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_export_io.dart"
    if (dart.library.js_interop) "package:presentor_launcher/src/studio/studio_export_none.dart"
    as platform;
import "package:presentor_launcher/src/studio/studio_export_types.dart";
import "package:presentor_launcher/src/studio/studio_time.dart";
import "package:presentor_launcher/src/studio/take_controller.dart";
import "package:presentor_launcher/src/studio/take_picture.dart";
import "package:presentor_launcher/src/studio/take_preview.dart";

export "package:presentor_launcher/src/studio/studio_export_io.dart"
    if (dart.library.js_interop) "package:presentor_launcher/src/studio/studio_export_none.dart"
    show canExportStudioVideo;
export "package:presentor_launcher/src/studio/studio_export_types.dart";

part "studio_export_configure.dart";
part "studio_export_parts.dart";
part "studio_export_progress.dart";

/// Opens the Studio video export dialog for [studio].
///
/// With [take], pauses the open recording and requires its saved revision.
/// Otherwise flushes Studio edits before running `presentor deck film`.
/// Asks before replacing a file and reports progress and the result.
///
/// Says how many choices a merge left open, except for a recording, which
/// plays with the settings it was made with. A press on that closes the dialog
/// and calls [onChoose].
Future<void> showStudioExport(
  BuildContext context,
  StudioController studio, {
  bool take = false,
  VoidCallback? onChoose,
  @visibleForTesting StudioExportRunner? runner,
}) {
  if (take && (studio.takes?.playing ?? false)) studio.takes!.togglePlay();
  studio.look(null);
  final initialTheme = Theme.of(context).brightness == Brightness.dark
      ? StudioExportTheme.dark
      : StudioExportTheme.light;
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => StudioExportDialog(
      studio: studio,
      runner: runner ?? platform.createStudioExportRunner(),
      initialTheme: initialTheme,
      take: take,
      onChoose: onChoose,
    ),
  );
}

/// Modal dialog that configures, runs, and reports a local Studio video export.
class StudioExportDialog extends StatefulWidget {
  /// Creates the export dialog for [studio].
  const StudioExportDialog({
    required this.studio,
    required this.runner,
    this.take = false,
    this.initialTheme = StudioExportTheme.light,
    this.onChoose,
    super.key,
  });

  /// The active Studio controller for the talk being exported.
  final StudioController studio;

  /// Platform runner executing `presentor deck film` and local file checks.
  final StudioExportRunner runner;

  /// Whether to film the open recording with its saved edits.
  final bool take;

  /// Initial theme choice matching the active Studio view brightness.
  final StudioExportTheme initialTheme;

  /// Shows the first choice a merge left open, after the dialog closed.
  final VoidCallback? onChoose;

  @override
  State<StudioExportDialog> createState() => _StudioExportDialogState();
}

sealed class _ExportView {
  const _ExportView();
}

final class _ConfigureView extends _ExportView {
  const _ConfigureView({this.notice});

  final String? notice;
}

final class _ConfirmOverwriteView extends _ExportView {
  const _ConfirmOverwriteView({
    required this.request,
    required this.nextAvailablePath,
  });

  final StudioExportRequest request;
  final String nextAvailablePath;
}

final class _RunningView extends _ExportView {
  const _RunningView({
    required this.request,
    required this.progress,
    required this.elapsed,
  });

  final StudioExportRequest request;
  final StudioExportProgress progress;
  final Duration elapsed;
}

final class _SucceededView extends _ExportView {
  const _SucceededView(this.result);

  final StudioExportSucceeded result;
}

final class _FailedView extends _ExportView {
  const _FailedView(this.failure);

  final StudioExportFailed failure;
}

class _StudioExportDialogState extends State<StudioExportDialog> {
  late final TextEditingController _outputController;
  late StudioExportTheme _theme = widget.initialTheme;
  final _audioLanes = {...StudioAudioLane.all};
  bool _useSelectionRange = false;
  ({String folder, int revision})? _privateCopy;

  ({String folder, int revision})? get _recording {
    final folder = _takeFolder;
    return folder == null
        ? null
        : (folder: folder, revision: _takes!.branch.revision);
  }

  bool get _privateFilm => _privateCopy != null && _privateCopy == _recording;
  int _fps = 60;
  bool _showAdvanced = false;
  bool _showErrorDetails = false;
  bool _copiedFeedback = false;
  bool _cannotOpen = false;
  _ExportView _view = const _ConfigureView();

  StudioExportJob? _job;
  StreamSubscription<StudioExportEvent>? _subscription;
  Timer? _elapsedTimer;
  Timer? _copiedTimer;
  Stopwatch? _stopwatch;
  bool _cancelling = false;
  TakePreview? _pausedPreview;

  StudioController get _studio => widget.studio;
  StudioTakes? get _takes => widget.take ? _studio.takes : null;
  String? get _takeFolder {
    final takes = _takes;
    if (takes == null || takes.opened == null) return null;
    return platform.takeExportFolder(takes.store, takes.opened!.take.id);
  }

  StudioExportRunner get _runner => widget.runner;
  bool get _isRunning => _view is _RunningView;
  bool get _studioBusy => _studio.recording || _studio.importing;

  String? get _unavailableReason {
    if (!_runner.supported) {
      return _runner.unsupportedReason ??
          "Video export is only available in the desktop launcher.";
    }
    final workspace = _studio.workspacePath;
    if (workspace == null || workspace.trim().isEmpty) {
      return "This talk was not opened from a local talks workspace folder.";
    }
    final talkId = _studio.talkId;
    if (talkId == null || talkId.trim().isEmpty) {
      return "This talk does not have a package id to export with.";
    }
    if (!widget.take) return null;
    final takes = _takes;
    if (takes == null || takes.opened == null || _takeFolder == null) {
      return "Open a recording saved on this computer to export a film.";
    }
    final opened = takes.opened!;
    if (opened.isDamaged || !opened.take.isClosed) {
      return "This recording is incomplete or damaged.";
    }
    if (takes.resolved.length <= Duration.zero ||
        takes.resolved.conflicts.isNotEmpty) {
      return "Resolve the edits and keep at least one visit before exporting.";
    }
    if (!takes.isSaved || takes.lost != null) {
      return "The recording has unsaved edits. Wait for them to save or reopen it.";
    }
    return null;
  }

  StudioExportFormat get _format =>
      StudioExportFormat.fromPath(_outputController.text) ??
      StudioExportFormat.mp4;

  String get _resolvedOutputPath {
    final workspace = _studio.workspacePath;
    if (workspace == null) return _outputController.text.trim();
    return _runner.resolveOutputPath(
      _outputController.text,
      workspacePath: workspace,
    );
  }

  String? get _validationError {
    final resolved = _resolvedOutputPath;
    return validateStudioExportInput(
      outputPath: resolved,
      fps: _fps,
      isExistingDirectory: resolved.isNotEmpty && _runner.isDirectory(resolved),
    );
  }

  bool get _targetExists {
    final resolved = _resolvedOutputPath;
    return resolved.isNotEmpty &&
        !_runner.isDirectory(resolved) &&
        _runner.fileExists(resolved);
  }

  @override
  void initState() {
    super.initState();
    final talkId = _studio.talkId;
    final workspace = _studio.workspacePath;
    final initialPath = talkId != null && workspace != null && _runner.supported
        ? _runner.displayPath(
            _runner.defaultOutputPath(
              talkId: widget.take ? "$talkId-take" : talkId,
              workspacePath: workspace,
            ),
          )
        : "";
    _outputController = TextEditingController(text: initialPath)
      ..addListener(_onOutputChanged);
    _studio.addListener(_onStudioChanged);
    _takes?.addListener(_onStudioChanged);
    _pausedPreview = _takes?.preview?..want(_firstPicture(.zero));
  }

  @override
  void dispose() {
    _studio.removeListener(_onStudioChanged);
    _takes?.removeListener(_onStudioChanged);
    _outputController
      ..removeListener(_onOutputChanged)
      ..dispose();
    _elapsedTimer?.cancel();
    _copiedTimer?.cancel();
    unawaited(_subscription?.cancel());
    unawaited(_letPreviewGo(_job));
    super.dispose();
  }

  /// Lets the preview draw again once nothing of [job] runs.
  Future<void> _letPreviewGo(StudioExportJob? job) async {
    await job?.cancel();
    _pausedPreview
      ?..want(widget.studio.takes?.playhead ?? .zero)
      ..resume();
  }

  void _onOutputChanged() {
    if (_view is _ConfigureView) setState(() {});
  }

  void _onStudioChanged() {
    if (mounted) setState(() {});
  }

  void _setFormat(StudioExportFormat format) {
    final updated = withStudioExportFormat(_outputController.text, format);
    if (updated == _outputController.text) return;
    _outputController.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: updated.length),
    );
  }

  Future<void> _pickOutputPath() async {
    final picked = await _runner.pickOutputPath(
      currentPath: _resolvedOutputPath,
    );
    if (!mounted || picked == null || picked.trim().isEmpty) return;
    final display = _runner.displayPath(picked);
    _outputController.value = TextEditingValue(
      text: display,
      selection: TextSelection.collapsed(offset: display.length),
    );
  }

  void _toggleAudioLane(StudioAudioLane lane) {
    setState(() {
      if (!_audioLanes.remove(lane)) _audioLanes.add(lane);
    });
  }

  void _onExportPressed() {
    if (_studioBusy || _validationError != null) return;
    final talkId = _studio.talkId;
    final workspace = _studio.workspacePath;
    if (talkId == null || workspace == null) return;
    final resolved = _resolvedOutputPath;
    final request = StudioExportRequest(
      talkId: talkId,
      workspacePath: workspace,
      outputPath: resolved,
      fps: _fps,
      theme: _theme,
      audioLanes: Set.unmodifiable(_audioLanes),
      range: _useSelectionRange ? _studio.range : null,
      take: _recording,
      privateFilm: _privateFilm,
    );
    if (_runner.fileExists(resolved)) {
      setState(() {
        _view = _ConfirmOverwriteView(
          request: request,
          nextAvailablePath: nextAvailableExportPath(
            resolved,
            exists: _runner.fileExists,
          ),
        );
      });
      return;
    }
    unawaited(_beginExport(request));
  }

  Future<void> _beginExport(StudioExportRequest request) async {
    if (_studio.playing) _studio.togglePlay();
    if (_studio.previewing) _studio.commitPreview();
    _cancelling = false;
    _showErrorDetails = false;
    _stopwatch = Stopwatch()..start();
    _elapsedTimer?.cancel();
    _elapsedTimer = Timer.periodic(1.seconds, (_) {
      if (!mounted) return;
      if (_view case final _RunningView running) {
        setState(() {
          _view = _RunningView(
            request: running.request,
            progress: running.progress,
            elapsed: _stopwatch?.elapsed ?? running.elapsed,
          );
        });
      }
    });

    setState(() {
      _view = _RunningView(
        request: request,
        progress: const StudioExportProgress(phase: StudioExportPhase.saving),
        elapsed: Duration.zero,
      );
    });

    try {
      widget.take ? await _pausedPreview?.pause() : await _studio.flush();
    } on Object catch (error) {
      _stopTracking();
      if (!mounted) return;
      if (_cancelling) {
        setState(() {
          _cancelling = false;
          _view = const _ConfigureView(notice: "Export cancelled.");
        });
        return;
      }
      final message = error is StateError ? error.message : "$error";
      setState(() {
        _view = _FailedView(
          StudioExportFailed(
            message: "Could not save studio changes before exporting: $message",
          ),
        );
      });
      return;
    }

    if (!mounted || _cancelling) {
      _stopTracking();
      if (mounted) {
        setState(() {
          _cancelling = false;
          _view = const _ConfigureView(notice: "Export cancelled.");
        });
      }
      return;
    }

    final job = _runner.start(request);
    _job = job;
    _subscription = job.events.listen(
      _onExportEvent,
      onError: (Object error) {
        _stopTracking();
        if (!mounted) return;
        setState(() {
          _view = _FailedView(
            StudioExportFailed(
              message: "The export stopped unexpectedly: $error",
              details: "$error",
            ),
          );
        });
      },
    );
  }

  void _onExportEvent(StudioExportEvent event) {
    if (!mounted) return;
    switch (event) {
      case final StudioExportProgress progress:
        if (_view case final _RunningView running) {
          setState(() {
            _view = _RunningView(
              request: running.request,
              progress: progress,
              elapsed: _stopwatch?.elapsed ?? running.elapsed,
            );
          });
        }
      case final StudioExportSucceeded succeeded:
        _stopTracking();
        setState(() {
          _cancelling = false;
          _view = _SucceededView(succeeded);
        });
      case final StudioExportFailed failed:
        _stopTracking();
        if (failed.requiresOverwriteConsent && _view is _RunningView) {
          final request = (_view as _RunningView).request;
          setState(() {
            _cancelling = false;
            _view = _ConfirmOverwriteView(
              request: request,
              nextAvailablePath: nextAvailableExportPath(
                request.outputPath,
                exists: _runner.fileExists,
              ),
            );
          });
          return;
        }
        setState(() {
          _cancelling = false;
          _view = _FailedView(failed);
        });
      case StudioExportCancelled():
        _stopTracking();
        setState(() {
          _cancelling = false;
          _view = const _ConfigureView(notice: "Export cancelled.");
        });
    }
  }

  Future<void> _cancelRunning() async {
    if (_cancelling) return;
    setState(() => _cancelling = true);
    await _job?.cancel();
  }

  void _stopTracking() {
    _elapsedTimer?.cancel();
    _elapsedTimer = null;
    _stopwatch?.stop();
    _stopwatch = null;
    unawaited(_subscription?.cancel());
    _subscription = null;
    _job = null;
  }

  Future<void> _copyText(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    setState(() => _copiedFeedback = true);
    _copiedTimer?.cancel();
    _copiedTimer = Timer(2.seconds, () {
      if (mounted) setState(() => _copiedFeedback = false);
    });
  }

  void _closeDialog() {
    if (_isRunning) return;
    Navigator.of(context).pop();
  }

  void _openChoices() {
    _closeDialog();
    widget.onChoose?.call();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isRunning,
      child: CallbackShortcuts(
        bindings: {
          if (!_isRunning)
            const SingleActivator(LogicalKeyboardKey.escape): _closeDialog,
        },
        child: Focus(
          autofocus: true,
          child: Dialog(
            key: const ValueKey("studio_export_dialog"),
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 20,
            ),
            backgroundColor: const Color(0xFF1B1E26),
            surfaceTintColor: Colors.transparent,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              side: const BorderSide(color: ChromeColors.line),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: _wide ? 784 : 520,
                  maxHeight: 680,
                ),
                child: _view is _ConfigureView && _unavailableReason == null
                    ? _buildConfigure(_view as _ConfigureView)
                    : SingleChildScrollView(
                        child: switch (_unavailableReason) {
                          final reason? => _buildUnavailable(reason),
                          null => switch (_view) {
                            final _ConfigureView state => _buildConfigure(
                              state,
                            ),
                            final _ConfirmOverwriteView state =>
                              _buildConfirmOverwrite(state),
                            final _RunningView state => _buildRunning(state),
                            final _SucceededView state => _buildSucceeded(
                              state,
                            ),
                            final _FailedView state => _buildFailed(state),
                          },
                        },
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader({
    required String title,
    String? subtitle,
    Widget? trailing,
    bool showClose = true,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: 21.0.chrome(weight: 650)),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(subtitle, style: 13.0.chrome(color: ChromeColors.muted)),
              ],
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 12), trailing],
        if (showClose && !_isRunning)
          IconButton(
            key: const ValueKey("export_close_icon"),
            tooltip: "Close",
            visualDensity: VisualDensity.compact,
            icon: const Icon(
              Icons.close_rounded,
              size: 18,
              color: ChromeColors.muted,
            ),
            onPressed: _closeDialog,
          ),
      ],
    );
  }

  Widget _buildUnavailable(String reason) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeader(
          title: widget.take ? "Export film" : "Export video",
          subtitle: _studio.deck.title,
        ),
        const SizedBox(height: 16),
        Text(reason, style: 14.0.chrome(color: ChromeColors.muted)),
        const SizedBox(height: 22),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            _ExportButton(
              key: const ValueKey("export_close"),
              label: "Close",
              primary: true,
              onPressed: _closeDialog,
            ),
          ],
        ),
      ],
    );
  }

  Duration get _audioTail {
    if (widget.take || (_useSelectionRange && _studio.range != null)) {
      return Duration.zero;
    }
    final timeline = _studio.timeline;
    var end = timeline.length;
    for (final placed in timeline.clips) {
      if (placed.clip.muted || placed.end <= end) continue;
      final lane = StudioAudioLane.of(placed.clip.track);
      if (_audioLanes.contains(lane)) end = placed.end;
    }
    return end - timeline.length;
  }

  String _cutSummary(List<StudioExportAudioCut> cuts) {
    final names = {
      for (final p in _studio.timeline.clips) p.clip.id: p.sound.name,
    };
    return [
      for (final cut in cuts.take(3)) cut.describe(name: names[cut.clipId]),
      if (cuts.length > 3) "And ${cuts.length - 3} more.",
    ].join("\n");
  }

  bool get _wide =>
      MediaQuery.sizeOf(context).width >= 900 &&
      _view is _ConfigureView &&
      _unavailableReason == null;

  /// The moment of the film its preview shows, or null until the presenter
  /// moves it.
  Duration? _poster;

  void _redraw(VoidCallback change) => setState(change);
}
