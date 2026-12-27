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

/// Opens the Studio video export dialog for [studio].
///
/// With [take], pauses the open recording and requires its saved revision.
/// Otherwise flushes Studio edits before running `presentor deck film`.
/// Asks before replacing a file and reports progress and the result.
Future<void> showStudioExport(
  BuildContext context,
  StudioController studio, {
  bool take = false,
  @visibleForTesting StudioExportRunner? runner,
}) {
  if (take && (studio.takes?.playing ?? false)) studio.takes!.togglePlay();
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

  /// The end of the first stage in the film from [start], where all it builds
  /// is there, so the preview does not open on an empty slide.
  Duration _firstPicture(Duration start) => switch (_takes) {
    final takes? => takes.resolved.segmentAt(start)?.end ?? start,
    null => _studio.timeline.at(start)?.stage.end ?? start,
  };

  void _movePoster(Duration at) {
    setState(() => _poster = at);
    _takes?.preview?.want(at);
  }

  Widget? _posterPicture(Duration at) {
    final brightness = _theme == StudioExportTheme.dark
        ? Brightness.dark
        : Brightness.light;
    if (_takes case final takes?) {
      return TakePicture(takes: takes, at: at, brightness: brightness);
    }
    final frame = _studio.timeline.at(at);
    if (frame == null) return null;
    return _studio.deck
        .withStudio(_studio.layer)
        .buildSlide(
          context,
          frame.stage.slide,
          stage: frame.stage.index,
          time: frame.within.onFrame,
          playthrough: _studio.play,
          brightness: brightness,
        );
  }

  Widget _posterPanel(String summary, Duration start, Duration end) {
    final deck = _studio.deck;
    final last = end - 1.frames > start ? end - 1.frames : start;
    final chosen = _poster ?? _firstPicture(start);
    final at = chosen < start
        ? start
        : chosen > last
        ? last
        : chosen;
    return SizedBox(
      width: 254,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_posterPicture(at) case final picture?) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(7),
              child: AspectRatio(
                aspectRatio: deck.canvasSize.aspectRatio,
                child: IgnorePointer(
                  key: const ValueKey("export_poster"),
                  child: FittedBox(child: picture),
                ),
              ),
            ),
            if (last > start)
              Row(
                children: [
                  Expanded(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 3,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 6,
                        ),
                        overlayShape: const RoundSliderOverlayShape(
                          overlayRadius: 14,
                        ),
                      ),
                      child: Slider(
                        key: const ValueKey("export_poster_time"),
                        padding: const EdgeInsets.only(left: 7, right: 12),
                        value: at.inMicroseconds.toDouble(),
                        min: start.inMicroseconds.toDouble(),
                        max: last.inMicroseconds.toDouble(),
                        semanticFormatterCallback: (value) =>
                            studioTime(value.round().microseconds),
                        activeColor: const Color(0xFFC4B8FF),
                        inactiveColor: ChromeColors.line,
                        onChanged: (value) =>
                            _movePoster(value.round().microseconds.onFrame),
                      ),
                    ),
                  ),
                  Text(
                    studioTime(at),
                    style: 12.0
                        .chrome(color: ChromeColors.muted)
                        .copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                  ),
                ],
              ),
            const SizedBox(height: 10),
          ],
          Text(
            deck.title,
            style: 17.0.chrome(weight: 650),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 5),
          Text(summary, style: 12.0.chrome(color: ChromeColors.muted)),
          const SizedBox(height: 6),
          Text(
            "${_format.label} · ${_format.summary} · $_fps fps",
            style: 12.0.chrome(color: ChromeColors.muted),
          ),
        ],
      ),
    );
  }

  Widget _buildConfigure(_ConfigureView state) {
    final size = _studio.deck.canvasSize;
    final selectedRange = widget.take ? null : _studio.range;
    final (:skip, :stop) = widget.take
        ? (
            skip: 0,
            stop:
                (_takes!.resolved.length.inMicroseconds *
                        _fps /
                        Duration.microsecondsPerSecond)
                    .ceil(),
          )
        : _studio.timeline.filmFrames(
            _fps,
            range: _useSelectionRange ? selectedRange : null,
          );
    final frames = stop - skip;
    final length = (frames * (framesPerSecond ~/ _fps)).frames;
    final preview = _studio.monitorMix;
    final summary = [
      studioTime(length),
      if (frames == 1) "1 frame" else "$frames frames",
      "${size.width.round()}×${size.height.round()}",
    ].join(" · ");
    final validationError = _validationError;
    final exists = validationError == null && _targetExists;
    final canStart = !_studioBusy && validationError == null;

    final settings = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.take) ...[
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _OptionChip(
                key: const ValueKey("export_locked"),
                label: "Keep secrets hidden",
                selected: !_privateFilm,
                onTap: () => setState(() => _privateCopy = null),
              ),
              _OptionChip(
                key: const ValueKey("export_private"),
                label: "Include private content",
                selected: _privateFilm,
                onTap: () => setState(() => _privateCopy = _recording),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _StatusBanner(
            icon: _privateFilm
                ? Icons.warning_amber
                : Icons.movie_creation_outlined,
            color: _privateFilm
                ? const Color(0xFFFFBF78)
                : const Color(0xFFC4B8FF),
            text: _privateFilm
                ? "This file can reveal protected photos, answers and voices, even where this preview stays locked. Keep it private."
                : "Protected pictures and private audio stay hidden. Check visible names and voices before sharing.",
          ),
          const SizedBox(height: 12),
        ],
        if (state.notice case final notice?) ...[
          const SizedBox(height: 12),
          _StatusBanner(
            key: const ValueKey("export_notice"),
            icon: Icons.info_outline_rounded,
            color: const Color(0xFFC4B8FF),
            text: notice,
          ),
        ],
        if (_studio.recording) ...[
          const SizedBox(height: 12),
          _StatusBanner(
            key: const ValueKey("export_recording_warning"),
            icon: Icons.fiber_manual_record,
            color: ChromeColors.ink,
            text: "Recording is in progress. Stop recording before exporting.",
            action: _ExportButton(
              key: const ValueKey("export_stop_recording"),
              label: "Stop recording",
              onPressed: () => unawaited(_studio.stopRecording()),
            ),
          ),
        ] else if (_studio.importing) ...[
          const SizedBox(height: 12),
          const _StatusBanner(
            key: ValueKey("export_importing_warning"),
            icon: Icons.hourglass_top_rounded,
            color: Color(0xFFFFBF78),
            text: "Wait for audio import to finish before exporting.",
          ),
        ],
        Text("Save to", style: 13.0.chrome(weight: 600)),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey("export_output_field"),
                controller: _outputController,
                style: 13.0.chrome(),
                cursorColor: const Color(0xFFC4B8FF),
                onSubmitted: (_) {
                  if (canStart) _onExportPressed();
                },
                decoration: InputDecoration(
                  isDense: true,
                  filled: true,
                  fillColor: const Color(0xFF101318),
                  hintText: "~/Downloads/${_studio.talkId}.mp4",
                  hintStyle: 13.0.chrome(color: ChromeColors.muted),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: Color(0xFFC4B8FF)),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            _ExportButton(
              key: const ValueKey("export_browse"),
              label: "Browse...",
              onPressed: () => unawaited(_pickOutputPath()),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (validationError != null)
          Text(
            validationError,
            key: const ValueKey("export_validation_error"),
            style: 12.0.chrome(color: ChromeColors.ink),
          )
        else if (exists)
          Text(
            "A file already exists here. You will be asked before replacing it.",
            key: const ValueKey("export_exists_hint"),
            style: 12.0.chrome(color: const Color(0xFFFFBF78)),
          )
        else if (!_wide)
          Text(
            "${_format.label} · ${_format.summary} · $_fps fps",
            style: 12.0.chrome(color: ChromeColors.muted),
          ),
        const SizedBox(height: 16),
        Row(
          children: [
            Text("Frame rate", style: 13.0.chrome(color: ChromeColors.muted)),
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.end,
                runSpacing: 4,
                spacing: 5,
                children: [
                  for (final rate in studioExportPrimaryFrameRates)
                    _OptionChip(
                      key: ValueKey("export_fps_$rate"),
                      label: "$rate fps",
                      selected: _fps == rate,
                      onTap: () => setState(() => _fps = rate),
                    ),
                  PopupMenuButton<int>(
                    tooltip: "More frame rates",
                    color: const Color(0xFF1B1E26),
                    initialValue: _fps,
                    onSelected: (rate) => setState(() => _fps = rate),
                    itemBuilder: (_) => [
                      for (final rate in studioExportFrameRates)
                        if (!studioExportPrimaryFrameRates.contains(rate))
                          PopupMenuItem(
                            key: ValueKey("export_fps_$rate"),
                            value: rate,
                            child: Text("$rate fps", style: 13.0.chrome()),
                          ),
                    ],
                    child: Container(
                      height: 31,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: studioExportPrimaryFrameRates.contains(_fps)
                            ? const Color(0xFF13161C)
                            : const Color(0xFF393552),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            studioExportPrimaryFrameRates.contains(_fps)
                                ? "More"
                                : "$_fps fps",
                            style: 13.0.chrome(),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.expand_more_rounded,
                            color: ChromeColors.muted,
                            size: 15,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (selectedRange != null) ...[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 6,
            children: [
              Text("Range", style: 13.0.chrome(color: ChromeColors.muted)),

              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _OptionChip(
                    key: const ValueKey("export_range_full"),
                    label: "Full talk",
                    selected: !_useSelectionRange,
                    onTap: () => setState(() => _useSelectionRange = false),
                  ),
                  _OptionChip(
                    key: const ValueKey("export_range_selection"),
                    label:
                        "Selection  ${studioTime(selectedRange.end - selectedRange.start)}",
                    selected: _useSelectionRange,
                    onTap: () => setState(() => _useSelectionRange = true),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (_useSelectionRange)
            Text(
              "${studioTime(selectedRange.start)}  →  ${studioTime(selectedRange.end)}",
              textAlign: TextAlign.end,
              style: 12.0.chrome(color: const Color(0xFFC4B8FF)),
            ),
          const SizedBox(height: 12),
        ],
        if (preview.length < StudioAudioLane.all.length) ...[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 6,
            children: [
              Text("Audio", style: 12.0.chrome(color: ChromeColors.muted)),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _OptionChip(
                    key: const ValueKey("export_all_tracks"),
                    label: "All tracks",
                    selected: _audioLanes.length == StudioAudioLane.all.length,
                    onTap: () =>
                        setState(() => _audioLanes.addAll(StudioAudioLane.all)),
                  ),
                  _OptionChip(
                    key: const ValueKey("export_preview_tracks"),
                    label: preview.isEmpty
                        ? "Silent preview"
                        : "Preview · ${preview.map((lane) => lane.label).join(", ")}",
                    selected:
                        _audioLanes.length == preview.length &&
                        _audioLanes.containsAll(preview),
                    onTap: () => setState(
                      () => _audioLanes
                        ..clear()
                        ..addAll(preview),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        if (_audioTail case final extra when extra > Duration.zero) ...[
          _StatusBanner(
            key: const ValueKey("export_tail"),
            icon: Icons.warning_amber_rounded,
            color: const Color(0xFFFFBF78),
            text:
                "Audio continues for ${studioTime(extra)} past the video. "
                "Extend the final stage in Studio to include it.",
          ),
          const SizedBox(height: 12),
        ],
        _buildAdvancedDisclosure(),
      ],
    );
    final from = (skip * (framesPerSecond ~/ _fps)).frames;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeader(
          title: widget.take ? "Export film" : "Export video",
          subtitle: _wide ? null : "${_studio.deck.title} · $summary",
          showClose: false,
        ),
        const SizedBox(height: 20),
        Flexible(
          child: SingleChildScrollView(
            child: _wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _posterPanel(summary, from, from + length),
                      const SizedBox(width: 26),
                      Expanded(child: settings),
                    ],
                  )
                : settings,
          ),
        ),
        const Divider(height: 32, color: ChromeColors.line, thickness: 1),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            _ExportButton(
              key: const ValueKey("export_cancel"),
              label: "Cancel",
              onPressed: _closeDialog,
            ),
            const SizedBox(width: 10),
            _ExportButton(
              key: const ValueKey("export_start"),
              label: _privateFilm
                  ? "Export private film"
                  : widget.take
                  ? "Export film"
                  : "Export video",
              icon: Icons.movie_creation_outlined,
              primary: true,
              onPressed: canStart ? _onExportPressed : null,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAdvancedDisclosure() {
    final summaryParts = [
      if (_audioLanes.isEmpty)
        "Muted"
      else if (_audioLanes.length < StudioAudioLane.all.length)
        [
          for (final lane in StudioAudioLane.values)
            if (_audioLanes.contains(lane)) lane.label,
        ].join(", "),
      if (_audioLanes.length == StudioAudioLane.all.length) "All tracks",
      "${_theme.label} theme",
      if (!_wide) _format.label,
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        border: const Border(top: BorderSide(color: ChromeColors.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: const ValueKey("export_advanced_toggle"),
            borderRadius: BorderRadius.circular(10),
            onTap: () => setState(() => _showAdvanced = !_showAdvanced),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  Icon(
                    _showAdvanced
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 18,
                    color: ChromeColors.muted,
                  ),
                  const SizedBox(width: 6),
                  Text("Advanced options", style: 13.0.chrome(weight: 600)),
                  if (!_showAdvanced)
                    Expanded(
                      child: Text(
                        summaryParts.join(" · "),
                        textAlign: TextAlign.end,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: 12.0.chrome(color: ChromeColors.muted),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (_showAdvanced)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Text(
                        "Audio",
                        style: 12.0.chrome(color: ChromeColors.muted),
                      ),
                      const Spacer(),
                      Wrap(
                        spacing: 6,
                        children: [
                          for (final lane in StudioAudioLane.values)
                            _OptionChip(
                              key: ValueKey("export_audio_${lane.cliValue}"),
                              label: lane.label,
                              selected: _audioLanes.contains(lane),
                              onTap: () => _toggleAudioLane(lane),
                            ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Text(
                        "Theme",
                        style: 12.0.chrome(color: ChromeColors.muted),
                      ),
                      const Spacer(),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final theme in StudioExportTheme.values)
                            _OptionChip(
                              key: ValueKey("export_theme_${theme.cliValue}"),
                              label: theme.label,
                              selected: _theme == theme,
                              onTap: () => setState(() => _theme = theme),
                            ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Text(
                        "Format",
                        style: 12.0.chrome(color: ChromeColors.muted),
                      ),
                      const Spacer(),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final format in StudioExportFormat.values)
                            _OptionChip(
                              key: ValueKey("export_format_${format.name}"),
                              label: format.label,
                              selected: _format == format,
                              onTap: () => _setFormat(format),
                            ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildConfirmOverwrite(_ConfirmOverwriteView state) {
    final existingDisplay = _runner.displayPath(state.request.outputPath);
    final nextName = p.basename(state.nextAvailablePath);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeader(title: "Replace existing file?"),
        const SizedBox(height: 12),
        Text(
          "A video already exists at $existingDisplay. Replace it or save "
          "under a new name?",
          style: 14.0.chrome(color: ChromeColors.muted),
        ),
        const SizedBox(height: 20),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 8,
          children: [
            _ExportButton(
              key: const ValueKey("export_overwrite_back"),
              label: "Back",
              onPressed: () => setState(() => _view = const _ConfigureView()),
            ),
            _ExportButton(
              key: const ValueKey("export_overwrite_rename"),
              label: "Save as $nextName",
              primary: true,
              onPressed: () {
                _outputController.text = _runner.displayPath(
                  state.nextAvailablePath,
                );
                unawaited(
                  _beginExport(
                    state.request.copyWith(
                      outputPath: state.nextAvailablePath,
                      overwriteConfirmed: false,
                    ),
                  ),
                );
              },
            ),
            _ExportButton(
              key: const ValueKey("export_overwrite_confirm"),
              label: "Replace",
              destructive: true,
              onPressed: () => unawaited(
                _beginExport(state.request.copyWith(overwriteConfirmed: true)),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildRunning(_RunningView state) {
    final StudioExportProgress(:phase, :detail, :fraction, :left) =
        state.progress;
    final muted = 13.0.chrome(color: ChromeColors.muted);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeader(
          title: "Exporting video",
          subtitle: "${_studio.deck.title} · ${state.request.fps} fps",
          showClose: false,
          trailing: Text(
            "${formatExportElapsed(state.elapsed)} so far",
            key: const ValueKey("export_elapsed"),
            style: muted,
          ),
        ),
        const SizedBox(height: 18),
        if (phase.step case final step?) ...[
          Text("Step $step of ${StudioExportPhase.steps}", style: muted),
          const SizedBox(height: 2),
        ],
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Text(
                phase.label,
                key: const ValueKey("export_phase"),
                style: 16.0.chrome(weight: 600),
              ),
            ),
            if (fraction != null)
              Text(
                "${(fraction * 100).floor()}%",
                key: const ValueKey("export_percent"),
                style: 16.0.chrome(weight: 600, color: const Color(0xFFC4B8FF)),
              ),
          ],
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            key: const ValueKey("export_progress"),
            value: fraction,
            minHeight: 6,
            color: const Color(0xFFB9AFFF),
            backgroundColor: const Color(0xFF2C303A),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                detail ?? "",
                key: const ValueKey("export_phase_detail"),
                style: muted,
              ),
            ),
            if (left != null)
              Text(
                formatExportLeft(left),
                key: const ValueKey("export_left"),
                style: 13.0.chrome(weight: 600),
              )
            else if (phase == StudioExportPhase.rendering)
              Text("Working out the time left", style: muted),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          _runner.displayPath(state.request.outputPath),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: 12.0.chrome(color: ChromeColors.muted),
        ),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            _ExportButton(
              key: const ValueKey("export_cancel_run"),
              label: _cancelling ? "Cancelling..." : "Cancel export",
              onPressed: _cancelling ? null : () => unawaited(_cancelRunning()),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSucceeded(_SucceededView state) {
    final result = state.result;
    final metrics = [
      if (result.seconds case final seconds?) "${seconds.toStringAsFixed(2)}s",
      if (result.frames case final frames?) "$frames frames",
      "${result.fps} fps",
      result.theme.label,
      if (result.fileSizeBytes case final bytes?) bytes.asFileSize,
    ].join(" · ");

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeader(
          title: "Video exported",
          subtitle: metrics,
          trailing: const Icon(
            Icons.check_circle_rounded,
            size: 22,
            color: Color(0xFF75DFCA),
          ),
        ),
        const SizedBox(height: 16),
        DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xFF14171D),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: ChromeColors.line.withValues(alpha: 0.6)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: SelectableText(
                    _runner.displayPath(result.outputPath),
                    key: const ValueKey("export_success_path"),
                    style: 13.0.chrome(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  key: const ValueKey("export_copy_path"),
                  tooltip: _copiedFeedback ? "Copied" : "Copy path",
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    _copiedFeedback
                        ? Icons.check_rounded
                        : Icons.content_copy_rounded,
                    size: 16,
                    color: _copiedFeedback
                        ? const Color(0xFF75DFCA)
                        : ChromeColors.muted,
                  ),
                  onPressed: () => unawaited(_copyText(result.outputPath)),
                ),
              ],
            ),
          ),
        ),
        if (result.audioClipCount case final count? when count > 0) ...[
          const SizedBox(height: 10),
          Text(
            count == 1 ? "1 audio clip mixed." : "$count audio clips mixed.",
            style: 13.0.chrome(color: ChromeColors.muted),
          ),
        ],
        if (!_useSelectionRange && result.audioCuts.isNotEmpty) ...[
          const SizedBox(height: 12),
          _StatusBanner(
            key: const ValueKey("export_audio_cuts"),
            icon: Icons.warning_amber_rounded,
            color: const Color(0xFFFFBF78),
            text: _cutSummary(result.audioCuts),
          ),
        ],
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            _ExportButton(
              key: const ValueKey("export_reveal"),
              label: _runner.revealActionLabel,
              icon: Icons.folder_open_rounded,
              onPressed: () =>
                  unawaited(_runner.revealInFileManager(result.outputPath)),
            ),
            const SizedBox(width: 10),
            _ExportButton(
              key: const ValueKey("export_done"),
              label: "Done",
              primary: true,
              onPressed: _closeDialog,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildFailed(_FailedView state) {
    final failure = state.failure;
    final diagnosticBuffer = StringBuffer();
    if (failure.workingDirectory case final dir?) {
      diagnosticBuffer.writeln("Working folder: $dir");
    }
    if (failure.commandLine case final cmd?) {
      diagnosticBuffer.writeln("Command: $cmd");
    }
    if (failure.exitCode case final code?) {
      diagnosticBuffer.writeln("Exit code: $code");
    }
    if (failure.details case final details? when details.isNotEmpty) {
      if (diagnosticBuffer.isNotEmpty) diagnosticBuffer.writeln();
      diagnosticBuffer.write(details);
    }
    final diagnostics = diagnosticBuffer.toString().trim();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeader(
          title: "Export failed",
          subtitle: _studio.deck.title,
          trailing: const Icon(
            Icons.error_outline_rounded,
            size: 22,
            color: ChromeColors.ink,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          failure.message,
          key: const ValueKey("export_error_message"),
          style: 14.0.chrome(),
        ),
        if (diagnostics.isNotEmpty) ...[
          const SizedBox(height: 14),
          _DetailsDisclosure(
            toggleKey: const ValueKey("export_error_details_toggle"),
            label: "Technical details",
            expanded: _showErrorDetails,
            onToggle: () =>
                setState(() => _showErrorDetails = !_showErrorDetails),
            text: diagnostics,
            onCopy: () => unawaited(_copyText(diagnostics)),
            copied: _copiedFeedback,
          ),
        ],
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            _ExportButton(
              key: const ValueKey("export_close"),
              label: "Close",
              onPressed: _closeDialog,
            ),
            const SizedBox(width: 8),
            _ExportButton(
              key: const ValueKey("export_retry_back"),
              label: "Back",
              onPressed: () => setState(() => _view = const _ConfigureView()),
            ),
            const SizedBox(width: 8),
            _ExportButton(
              key: const ValueKey("export_retry"),
              label: "Try again",
              primary: true,
              onPressed: _onExportPressed,
            ),
          ],
        ),
      ],
    );
  }
}

class _OptionChip extends StatelessWidget {
  const _OptionChip({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? const Color(0xFF393552) : const Color(0xFF13161C),
      borderRadius: BorderRadius.circular(7),
      child: InkWell(
        borderRadius: BorderRadius.circular(7),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: selected ? const Color(0xFF746AAB) : Colors.transparent,
            ),
          ),
          child: Text(
            label,
            style: 13.0.chrome(
              weight: selected ? 600 : 500,
              color: selected ? const Color(0xFFE0DBFF) : ChromeColors.muted,
            ),
          ),
        ),
      ),
    );
  }
}

class _ExportButton extends StatelessWidget {
  const _ExportButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.primary = false,
    this.destructive = false,
    super.key,
  });

  final String label;
  final IconData? icon;
  final bool primary;
  final bool destructive;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null;
    final background = disabled
        ? const Color(0xFF232730)
        : destructive
        ? ChromeColors.ink.withValues(alpha: 0.85)
        : primary
        ? const Color(0xFFB9AFFF)
        : const Color(0xFF2C303A);
    final foreground = disabled
        ? ChromeColors.muted
        : primary && !destructive
        ? const Color(0xFF14171D)
        : ChromeColors.text;
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 17, color: foreground),
                const SizedBox(width: 6),
              ],
              Text(label, style: 13.0.chrome(weight: 600, color: foreground)),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({
    required this.icon,
    required this.color,
    required this.text,
    this.action,
    super.key,
  });

  final IconData icon;
  final Color color;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        child: Row(
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: 13.0.chrome())),
            if (action case final action?) ...[
              const SizedBox(width: 10),
              action,
            ],
          ],
        ),
      ),
    );
  }
}

class _DetailsDisclosure extends StatelessWidget {
  const _DetailsDisclosure({
    required this.toggleKey,
    required this.label,
    required this.expanded,
    required this.onToggle,
    required this.text,
    required this.onCopy,
    this.copied = false,
  });

  final Key toggleKey;
  final String label;
  final bool expanded;
  final VoidCallback onToggle;
  final String text;
  final VoidCallback onCopy;
  final bool copied;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFF14171D),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: ChromeColors.line.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: toggleKey,
            borderRadius: BorderRadius.circular(8),
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Icon(
                    expanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 17,
                    color: ChromeColors.muted,
                  ),
                  const SizedBox(width: 6),
                  Text(label, style: 12.0.chrome(weight: 600)),
                  const Spacer(),
                  if (expanded)
                    TextButton(
                      onPressed: onCopy,
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      child: Text(
                        copied ? "Copied" : "Copy",
                        style: 12.0.chrome(color: const Color(0xFFC4B8FF)),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (expanded)
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 160),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                child: SelectableText(
                  text,
                  style: 12.0
                      .chrome(color: ChromeColors.muted)
                      .copyWith(fontFamily: "JetBrainsMono"),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
