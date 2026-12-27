import "dart:async";
import "dart:math";

import "package:desktop_drop/desktop_drop.dart";
import "package:flutter/gestures.dart";
import "package:flutter/scheduler.dart";
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/takes.dart";
import "package:presentor_launcher/src/playback_meter.dart";
import "package:presentor_launcher/src/studio/code_sound.dart";
import "package:presentor_launcher/src/studio/file_size.dart";
import "package:presentor_launcher/src/studio/sound_search.dart";
import "package:presentor_launcher/src/studio/studio_audio_files.dart";
import "package:presentor_launcher/src/studio/studio_audio_lane.dart";
import "package:presentor_launcher/src/studio/studio_browser.dart";
import "package:presentor_launcher/src/studio/studio_clip_menu.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_export.dart"
    show showStudioExport;
import "package:presentor_launcher/src/studio/studio_selection.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio/studio_sound_chooser.dart";
import "package:presentor_launcher/src/studio/studio_switch.dart";
import "package:presentor_launcher/src/studio/studio_time.dart";
import "package:presentor_launcher/src/studio/studio_timeline_view.dart";
import "package:presentor_launcher/src/studio/studio_watch.dart";
import "package:presentor_launcher/src/studio/studio_wave_painter.dart";
import "package:presentor_launcher/src/studio/take_controller.dart";
import "package:presentor_launcher/src/studio/take_outcome_fields.dart";
import "package:presentor_launcher/src/studio/take_picture.dart";
import "package:presentor_launcher/src/studio/take_store.dart";
import "package:presentor_launcher/src/studio/talk_code.dart";

part "studio_inspector.dart";
part "studio_note_panel.dart";
part "studio_parameters.dart";
part "take_outcome_editor.dart";
part "take_workspace.dart";

/// The launcher's studio for one talk: a top bar with the talk's name
/// and what another process changed last, the slide at the playhead
/// with an inspector of what is selected beside it, and the timeline
/// below, with playback controls, a ruler and the tracks of the stages (their hold hatched),
/// beats, voice, sounds and music, all in the launcher's chrome.
///
/// | Key | Action |
/// | --- | --- |
/// | S | Leave the studio ([onClose]) |
/// | Space | Play from the playhead, or stop |
/// | Comma, Period | Nudge the selected end or clips by 10 ms |
/// | Z, Shift Z | Undo, redo |
/// | Cmd A, Ctrl A | Select every sound, or those of the marked range |
/// | M | Leave a note on the selected sounds, the marked range or the playhead |
/// | Shift M | Play the next note, or the next answer to check |
/// | R | Record a voice take on the selected stage, or stop |
class StudioScreen extends StatefulWidget {
  /// Creates the studio of [controller]; [onClose] leaves it.
  const StudioScreen({
    required this.controller,
    required this.onClose,
    this.onPerform,
    this.showTakes = false,
    super.key,
  });

  /// The studio's state.
  final StudioController controller;

  /// Leaves the studio and records the performance that follows as a take,
  /// or null where that cannot be done.
  final VoidCallback? onPerform;

  /// Whether the studio opens on the takes, such as after one was recorded.
  final bool showTakes;

  /// Leaves the studio.
  final VoidCallback onClose;

  @override
  State<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends State<StudioScreen>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  final _focus = FocusNode(debugLabel: "studio");
  final _clockFocus = FocusNode(debugLabel: "time entry");
  bool? _browser;
  double _browserWidth = 266;
  bool _hovering = false;
  bool get _showBrowser => _browser ?? MediaQuery.sizeOf(context).width >= 1024;
  bool _showInspector = true;
  bool get _inspectorVisible =>
      _showInspector &&
      (!_showBrowser || MediaQuery.sizeOf(context).width >= 900);
  bool _showTimeline = true;
  double? _inspectorWidth;
  double? _timelineHeight;

  StudioController get _studio => widget.controller;

  @override
  void initState() {
    super.initState();
    _studio.addListener(_changed);
    _studio.takes?.addListener(_showUnsettled);
    if (widget.showTakes) unawaited(_studio.takes?.refresh());
  }

  late bool _inTakes = widget.showTakes && _studio.takes != null;

  /// Shows the performance whose edits hold up leaving the studio.
  void _showUnsettled() {
    if (_inTakes || !(_studio.takes?.asksToSettle ?? false)) return;
    setState(() => _inTakes = true);
  }

  /// Does [then], which leaves the studio, once nothing would be lost by it.
  Future<void> _leave(VoidCallback then) async {
    if (await _studio.settle() && mounted) then();
  }

  void _toggleTakes() {
    final takes = _studio.takes;
    if (takes == null || _studio.recording) return;
    if (_studio.playing) _studio.togglePlay();
    _studio.stopPreview();
    if (takes.playing) takes.togglePlay();
    setState(() => _inTakes = !_inTakes);
    _focus.requestFocus();
    if (_inTakes) unawaited(takes.refresh());
  }

  @override
  void didUpdateWidget(StudioScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) return;
    oldWidget.controller
      ..removeListener(_changed)
      ..takes?.removeListener(_showUnsettled);
    widget.controller
      ..addListener(_changed)
      ..takes?.addListener(_showUnsettled);
  }

  @override
  void dispose() {
    _studio
      ..removeListener(_changed)
      ..takes?.removeListener(_showUnsettled);
    _ticker.dispose();
    _focus.dispose();
    _clockFocus.dispose();
    super.dispose();
  }

  void _changed() {
    final ticking = _studio.playing && !_studio.preparingAudio;
    if (ticking && !_ticker.isActive) {
      _last = Duration.zero;
      unawaited(_ticker.start());
    }
    if (!ticking && _ticker.isActive) _ticker.stop();
    setState(_showNote);
  }

  StudioItem? _lastSelected;

  /// Opens the inspector for a note that was just selected, since only the
  /// inspector shows its answers.
  void _showNote() {
    final selected = _studio.selected;
    if (selected == _lastSelected) return;
    _lastSelected = selected;
    if (selected is! SelectedNote || _inspectorVisible) return;
    _showInspector = true;
    if (MediaQuery.sizeOf(context).width < 900) _browser = false;
  }

  void _tick(Duration elapsed) {
    final step = elapsed - _last;
    _last = elapsed;
    _studio.advance(step);
  }

  bool _choosing = false;

  Future<void> _import() async {
    if (_choosing ||
        _studio.importing ||
        _studio.recording ||
        _studio.session.readAudio == null) {
      return;
    }
    _choosing = true;
    final List<String> files;
    try {
      files = await chooseAudioFiles();
    } on Object {
      if (mounted) _studio.pickerFailed();
      return;
    } finally {
      _choosing = false;
      if (mounted) _focus.requestFocus();
    }
    if (!mounted || files.isEmpty) return;
    setState(() => _browser = true);
    await _studio.importAudio(files);
  }

  Widget _audioBrowser() => DropTarget(
    enable:
        _studio.session.readAudio != null &&
        !_studio.recording &&
        !_studio.importing &&
        (ModalRoute.of(context)?.isCurrent ?? true),
    onDragEntered: (_) => setState(() => _hovering = true),
    onDragExited: (_) => setState(() => _hovering = false),
    onDragDone: (e) {
      setState(() => _hovering = false);
      unawaited(_studio.importAudio(e.files.map((file) => file.path)));
    },
    child: Stack(
      fit: StackFit.expand,
      children: [
        StudioBrowser(studio: _studio, onImport: _import),
        if (_hovering)
          ColoredBox(
            color: const Color(0xE6191C23),
            child: Center(child: Text("Drop to import", style: 14.0.chrome())),
          ),
      ],
    ),
  );

  Future<void> _record() async {
    if (_studio.recording) {
      await _studio.stopRecording();
      return;
    }
    final stage = _studio.selectedStage;
    if (stage == null) return;
    final voice = _studio.voiceOf(stage.key);
    if (voice != null && !await _confirmReplace(stage.key, voice)) return;
    await _studio.startRecording(stage.key);
  }

  final _timeline = GlobalKey();

  Future<void> _note() async {
    await _writeNote(context, _studio);
    if (mounted) _focus.requestFocus();
  }

  Future<bool> _confirmReplace(String key, StudioClip voice) async {
    final replace = await showDialog<bool>(
      context: context,
      builder: (context) => _ReplaceDialog(stage: key, voice: voice),
    );
    _focus.requestFocus();
    return replace ?? false;
  }

  /// The studio's keys. Its own focus scope listens for them, as the focus
  /// falls back to that scope when a click leaves a text field.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (FocusManager.instance.primaryFocus?.context
            ?.findAncestorWidgetOfExactType<EditableText>() !=
        null) {
      return KeyEventResult.ignored;
    }
    if (_studio.cancelGesture != null &&
        event.logicalKey != LogicalKeyboardKey.escape) {
      return KeyEventResult.ignored;
    }
    if (_inTakes) return _onTakeKey(_studio.takes!, event);
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final command =
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    if (command &&
        !{
          LogicalKeyboardKey.keyA,
          LogicalKeyboardKey.keyB,
          LogicalKeyboardKey.keyD,
          LogicalKeyboardKey.keyI,
          LogicalKeyboardKey.keyZ,
        }.contains(event.logicalKey)) {
      return KeyEventResult.ignored;
    }
    switch (event.logicalKey) {
      case LogicalKeyboardKey.keyA when command && event is KeyDownEvent:
        _studio.selectEveryClip();
      case LogicalKeyboardKey.keyG when event is KeyDownEvent:
        _clockFocus.requestFocus();
      case LogicalKeyboardKey.keyI when !command && event is KeyDownEvent:
        _studio.markRange(start: true);
      case LogicalKeyboardKey.keyO when event is KeyDownEvent:
        _studio.markRange(start: false);
      case LogicalKeyboardKey.home:
        _studio.seek(Duration.zero, sound: false);
      case LogicalKeyboardKey.end:
        _studio.seek(
          _studio.waveform?.end ?? _studio.timeline.length,
          sound: false,
        );
      case LogicalKeyboardKey.keyD
          when command && event is KeyDownEvent && _studio.waveform == null:
        _studio.duplicate();
      case LogicalKeyboardKey.keyB when command && event is KeyDownEvent:
        _studio.split();
      case LogicalKeyboardKey.keyI when command && event is KeyDownEvent:
        unawaited(_import());
      case LogicalKeyboardKey.delete || LogicalKeyboardKey.backspace
          when event is KeyDownEvent && _studio.waveform == null:
        if (_studio.selectedNote case final placed?) {
          _studio.finishNote(placed.note.id);
        } else if (_studio.range != null &&
            _studio.selected is! SelectedClips) {
          _studio.lift();
        } else {
          _studio.removePlacement();
        }
      case LogicalKeyboardKey.keyM when shift && event is KeyDownEvent:
        _studio.stepNote();
      case LogicalKeyboardKey.keyM when event is KeyDownEvent:
        unawaited(_note());
      case LogicalKeyboardKey.keyN when event is KeyDownEvent:
        _studio.toggleSnap();
      case LogicalKeyboardKey.keyS when event is KeyDownEvent:
        unawaited(_leave(widget.onClose));
      case LogicalKeyboardKey.space when event is KeyDownEvent:
        if (_studio.listening) {
          _studio.stopPreview();
        } else {
          _studio.togglePlay();
        }
      case LogicalKeyboardKey.arrowLeft:
        _studio.stepFrame(-1);
      case LogicalKeyboardKey.arrowRight:
        _studio.stepFrame(1);
      case LogicalKeyboardKey.comma:
        _studio.nudge(-1);
      case LogicalKeyboardKey.period:
        _studio.nudge(1);
      case LogicalKeyboardKey.keyZ when shift && event is KeyDownEvent:
        unawaited(_studio.redo());
      case LogicalKeyboardKey.keyZ when event is KeyDownEvent:
        unawaited(_studio.undo());
      case LogicalKeyboardKey.keyR when event is KeyDownEvent:
        unawaited(_record());
      case LogicalKeyboardKey.escape when event is KeyDownEvent:
        if (_studio.cancelGesture case final cancel?) {
          cancel();
        } else if (_studio.waveform != null) {
          _studio.closeWaveform();
        } else if (_studio.range != null) {
          _studio.clearRange();
        } else {
          _studio.select(null);
        }
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  /// The keys while the takes are shown.
  KeyEventResult _onTakeKey(StudioTakes takes, KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed || keyboard.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final isPress = event is KeyDownEvent;
    if (isPress && event.logicalKey == LogicalKeyboardKey.keyS) {
      unawaited(_leave(widget.onClose));
      return KeyEventResult.handled;
    }
    if (isPress && event.logicalKey == LogicalKeyboardKey.escape) {
      takes.selectedVisit == null && takes.selectedOutcome == null
          ? _toggleTakes()
          : takes.select();
      return KeyEventResult.handled;
    }
    if (takes.opened == null) return KeyEventResult.ignored;
    final shift = keyboard.isShiftPressed;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.space when isPress:
        takes.togglePlay();
      case LogicalKeyboardKey.arrowLeft when shift:
        takes.jumpVisit(forward: false);
      case LogicalKeyboardKey.arrowRight when shift:
        takes.jumpVisit(forward: true);
      case LogicalKeyboardKey.arrowLeft:
        takes.stepFrame(-1);
      case LogicalKeyboardKey.arrowRight:
        takes.stepFrame(1);
      case LogicalKeyboardKey.home:
        takes.seek(Duration.zero);
      case LogicalKeyboardKey.end:
        takes.seek(takes.resolved.length);
      case LogicalKeyboardKey.keyI when isPress:
        takes.trimToPlayhead(start: true);
      case LogicalKeyboardKey.keyO when isPress:
        takes.trimToPlayhead(start: false);
      case LogicalKeyboardKey.delete || LogicalKeyboardKey.backspace
          when isPress:
        takes.removeSelected();
      case LogicalKeyboardKey.keyZ when shift && isPress:
        takes.redo();
      case LogicalKeyboardKey.keyZ when isPress:
        takes.undo();
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    return FocusScope(
      debugLabel: "studio keys",
      onKeyEvent: _onKey,
      child: Focus(
        focusNode: _focus,
        autofocus: true,
        child: ColoredBox(
          key: const ValueKey("studio"),
          color: const Color(0xFF101217),
          child: _StudioTooltips(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                StudioWatch(
                  shows: (
                    _studio,
                    (_studio.error, _studio.toast, _studio.brokenFile),
                    (_studio.importStatus, _studio.importFile),
                    (_studio.recording, _studio.savingVoice, _studio.importing),
                    (_studio.canUndo, _studio.canRedo),
                    (_showBrowser, _showTimeline, _inspectorVisible),
                    _inTakes,
                  ),
                  builder: () => _TopBar(
                    studio: _studio,
                    onClose: () => unawaited(_leave(widget.onClose)),
                    onTakes: _studio.takes == null ? null : _toggleTakes,
                    inTakes: _inTakes,
                    panels: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _PanelToggle(
                          name: "audio",
                          visible: _showBrowser,
                          onToggle: () =>
                              setState(() => _browser = !_showBrowser),
                        ),
                        _PanelToggle(
                          name: "timeline",
                          visible: _showTimeline,
                          onToggle: () {
                            if (_studio.waveform != null) {
                              _studio.closeWaveform();
                            }
                            setState(() => _showTimeline = !_showTimeline);
                          },
                        ),
                        _PanelToggle(
                          name: "inspector",
                          visible: _inspectorVisible,
                          onToggle: () {
                            _focus.requestFocus();
                            setState(() {
                              _showInspector = !_inspectorVisible;
                              if (_showInspector &&
                                  MediaQuery.sizeOf(context).width < 900) {
                                _browser = false;
                              }
                            });
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                if (_studio.takes case final takes? when _inTakes) ...[
                  Expanded(
                    child: _TakeWorkspace(
                      takes: takes,
                      onPerform: switch (widget.onPerform) {
                        null => null,
                        final perform => () => unawaited(_leave(perform)),
                      },
                      onFilm:
                          _studio.talkId == null ||
                              _studio.workspacePath == null
                          ? null
                          : () => unawaited(
                              showStudioExport(context, _studio, take: true),
                            ),
                      onLeaveField: _focus.requestFocus,
                    ),
                  ),
                  const _TakeKeyHints(),
                ] else ...[
                  Expanded(child: LayoutBuilder(builder: _workspace)),
                  if (!_inspectorVisible && _studio.placement != null)
                    _ClipStrip(studio: _studio, placed: _studio.placement!)
                  else
                    _KeyHints(studio: _studio),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _workspace(BuildContext context, BoxConstraints size) {
    final maxWidth = size.maxWidth * .46;
    final maxHeight = size.maxHeight * .65;
    double fitWidth(double width) =>
        width.clamp(min(260.0, maxWidth), maxWidth).toDouble();
    double fitHeight(double height) =>
        height.clamp(min(210.0, maxHeight), maxHeight).toDouble();
    double width() =>
        fitWidth(_inspectorWidth ?? min(340.0, size.maxWidth * .24));
    double height() =>
        fitHeight(_timelineHeight ?? min(320.0, size.maxHeight * .36));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_showBrowser) ...[
                SizedBox(
                  width: _browserWidth
                      .clamp(240, min(360, max(240, size.maxWidth * .42)))
                      .toDouble(),
                  child: RepaintBoundary(child: _audioBrowser()),
                ),
                _PanelDivider(
                  key: const ValueKey("resize_audio"),
                  axis: Axis.horizontal,
                  onResize: (delta) => setState(
                    () =>
                        _browserWidth = (_browserWidth + delta).clamp(240, 360),
                  ),
                  onReset: () => setState(() => _browserWidth = 266),
                ),
              ],
              Expanded(
                child: StudioWatch(
                  shows: (_studio, _studio.play, _SlideView.moment(_studio)),
                  builder: () => _SlideView(studio: _studio),
                ),
              ),
              if (_inspectorVisible) ...[
                _PanelDivider(
                  key: const ValueKey("resize_inspector"),
                  axis: Axis.horizontal,
                  onResize: (delta) => setState(
                    () => _inspectorWidth = fitWidth(width() - delta),
                  ),
                  onReset: () => setState(() => _inspectorWidth = null),
                ),
                SizedBox(
                  width: width(),
                  child: RepaintBoundary(
                    child: _Inspector(studio: _studio, onRecord: _record),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (_showTimeline)
          _PanelDivider(
            key: const ValueKey("resize_timeline"),
            axis: Axis.vertical,
            onResize: (delta) =>
                setState(() => _timelineHeight = fitHeight(height() - delta)),
            onReset: () => setState(() => _timelineHeight = null),
          ),
        StudioTimelineView(
          key: _timeline,
          clockFocus: _clockFocus,
          studio: _studio,
          height: height(),
          visible: _showTimeline,
        ),
      ],
    );
  }
}

class _PanelToggle extends StatelessWidget {
  const _PanelToggle({
    required this.name,
    required this.visible,
    required this.onToggle,
  });
  final String name;
  final bool visible;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final timeline = name == "timeline";
    final color = visible ? const Color(0xFFC4B8FF) : ChromeColors.muted;
    return Tooltip(
      message: "${visible ? "Hide" : "Show"} $name",
      child: Semantics(
        button: true,
        toggled: visible,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onToggle,
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.all(9),
              child: Container(
                width: 19,
                height: 16,
                alignment: timeline
                    ? Alignment.bottomCenter
                    : name == "audio"
                    ? Alignment.centerLeft
                    : Alignment.centerRight,
                decoration: BoxDecoration(
                  border: Border.all(color: color, width: 1.5),
                  borderRadius: BorderRadius.circular(3),
                ),
                padding: const EdgeInsets.all(1.5),
                child: ColoredBox(
                  color: color,
                  child: SizedBox(
                    width: timeline ? double.infinity : 5,
                    height: timeline ? 4 : double.infinity,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PanelDivider extends StatefulWidget {
  const _PanelDivider({
    required this.axis,
    required this.onResize,
    required this.onReset,
    super.key,
  });
  final Axis axis;
  final ValueChanged<double> onResize;
  final VoidCallback onReset;

  @override
  State<_PanelDivider> createState() => _PanelDividerState();
}

class _PanelDividerState extends State<_PanelDivider> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) {
    final horizontal = widget.axis == Axis.horizontal;
    void resize(DragUpdateDetails details) =>
        widget.onResize(details.primaryDelta!);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: horizontal
          ? SystemMouseCursors.resizeLeftRight
          : SystemMouseCursors.resizeUpDown,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onHorizontalDragUpdate: horizontal ? resize : null,
        onVerticalDragUpdate: horizontal ? null : resize,
        onDoubleTap: widget.onReset,
        child: SizedBox(
          width: horizontal ? 10 : null,
          height: horizontal ? null : 10,
          child: Center(
            child: AnimatedContainer(
              duration: 120.ms,
              width: horizontal ? (_hover ? 3 : 1) : 38,
              height: horizontal ? 38 : (_hover ? 3 : 1),
              decoration: BoxDecoration(
                color: _hover ? const Color(0xFFB9AFFF) : ChromeColors.line,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.studio,
    required this.onClose,
    required this.panels,
    required this.onTakes,
    required this.inTakes,
  });

  final Widget panels;

  /// Shows the takes or the talk, or null where no takes are kept.
  final VoidCallback? onTakes;
  final bool inTakes;

  final StudioController studio;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final toast = studio.toast;
    final error = studio.error;
    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: ChromeColors.line)),
      ),
      child: Row(
        children: [
          if (studio.deck.presenter.parameters.isEmpty ||
              MediaQuery.sizeOf(context).width >= 1040)
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * .22,
              ),
              child: Text(
                studio.deck.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: 16.0.chrome(weight: 650),
              ),
            ),
          const SizedBox(width: 16),
          _ChromeButton(
            key: const ValueKey("studio_toggle"),
            label: "Studio",
            icon: Icons.chevron_left_rounded,
            onPressed: onClose,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: studio.importStatus != null
                  ? _ImportProgress(
                      status: studio.importStatus!,
                      file: studio.importFile,
                    )
                  : switch ((studio.brokenFile, error, toast)) {
                      (final broken?, _, _) => _BrokenFile(
                        broken,
                        onRepair: () => unawaited(studio.repair()),
                      ),
                      (_, final error?, _) => _Toast(
                        key: const ValueKey("studio_error"),
                        text: error,
                        color: ChromeColors.ink,
                      ),
                      (_, _, final toast?) => _Toast(
                        key: const ValueKey("studio_toast"),
                        text: toast,
                        color: const Color(0xFF464260),
                      ),
                      _ => const PlaybackMeter(),
                    },
            ),
          ),
          if (studio.recording) ...[
            const Icon(Icons.fiber_manual_record, color: ChromeColors.ink),
            const SizedBox(width: 6),
            Text("Recording", style: 14.0.chrome(color: ChromeColors.ink)),
            const SizedBox(width: 16),
          ],
          if (!inTakes && MediaQuery.sizeOf(context).width >= 760) ...[
            IconButton(
              tooltip: "Undo (Z)",
              icon: const Icon(Icons.undo_rounded, size: 18),
              color: ChromeColors.text,
              disabledColor: ChromeColors.line,
              onPressed: studio.canUndo && !studio.recording
                  ? studio.undo
                  : null,
            ),
            IconButton(
              tooltip: "Redo (Shift Z)",
              icon: const Icon(Icons.redo_rounded, size: 18),
              color: ChromeColors.text,
              disabledColor: ChromeColors.line,
              onPressed: studio.canRedo && !studio.recording
                  ? studio.redo
                  : null,
            ),
            const SizedBox(
              height: 18,
              child: VerticalDivider(width: 20, color: ChromeColors.line),
            ),
          ],
          if (!inTakes && studio.deck.presenter.parameters.isNotEmpty) ...[
            _ChromeButton(
              key: const ValueKey("studio_behavior"),
              label: "Behavior",
              icon: Icons.tune_rounded,
              onPressed: studio.recording || studio.importing
                  ? null
                  : () {
                      if (studio.playing) studio.togglePlay();
                      studio.stopPreview();
                      unawaited(
                        showDialog<void>(
                          context: context,
                          builder: (_) => _BehaviorDialog(studio: studio),
                        ),
                      );
                    },
            ),
            const SizedBox(width: 10),
          ],
          if (onTakes != null) ...[
            _ChromeButton(
              key: const ValueKey("studio_takes"),
              label: "Performances",
              icon: Icons.history_rounded,
              on: inTakes,
              onPressed: studio.recording ? null : onTakes,
            ),
            const SizedBox(width: 14),
          ],
          if (!inTakes) panels,
          if (!inTakes &&
              studio.talkId != null &&
              studio.workspacePath != null) ...[
            const SizedBox(width: 14),
            _ChromeButton(
              key: const ValueKey("studio_export"),
              label: "Export",
              on: true,
              icon: Icons.ios_share_rounded,
              onPressed: studio.recording || studio.importing
                  ? null
                  : () {
                      if (studio.playing) studio.togglePlay();
                      studio.stopPreview();
                      unawaited(showStudioExport(context, studio));
                    },
            ),
          ],
        ],
      ),
    );
  }
}

class _ImportProgress extends StatelessWidget {
  const _ImportProgress({required this.status, required this.file});
  final String status;
  final String? file;

  @override
  Widget build(BuildContext context) {
    final name = file;
    final dot = name?.lastIndexOf(".") ?? -1;
    final title = name == null
        ? null
        : audioTitle(dot > 0 ? name.substring(0, dot) : name);
    return Tooltip(
      message: name ?? status,
      child: LayoutBuilder(
        builder: (context, box) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (box.maxWidth >= 18)
              const SizedBox.square(
                dimension: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Color(0xFFC4B8FF),
                ),
              ),
            if (box.maxWidth >= 64) ...[
              const SizedBox(width: 9),
              Flexible(
                child: Text(
                  status,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: 13.0.chrome(weight: 550),
                ),
              ),
              if (title != null && box.maxWidth >= 260) ...[
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: 13.0.chrome(color: ChromeColors.muted),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// Says that nothing of the talk's studio file reads, and offers the way
/// back.
class _BrokenFile extends StatelessWidget {
  const _BrokenFile(this.broken, {required this.onRepair});

  final StudioFileBroken broken;
  final VoidCallback onRepair;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Flexible(
        child: _Toast(
          key: const ValueKey("studio_broken_file"),
          text: "The timings and sounds of this talk cannot be read",
          detail: broken.reason,
          color: ChromeColors.ink,
        ),
      ),
      const SizedBox(width: 10),
      _ChromeButton(
        key: const ValueKey("studio_repair"),
        label: switch (broken.backup) {
          final made? => "Restore the copy of ${made.stamp}",
          null => "Start a new file",
        },
        icon: Icons.settings_backup_restore_rounded,
        onPressed: onRepair,
      ),
    ],
  );
}

class _Toast extends StatelessWidget {
  const _Toast({
    required this.text,
    required this.color,
    this.detail,
    super.key,
  });

  final String text;
  final Color color;

  /// What the tooltip says, [text] when null.
  final String? detail;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Tooltip(
          message: detail ?? text,
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: 13.0.chrome(weight: 550),
          ),
        ),
      ),
    );
  }
}

class _ChromeButton extends StatelessWidget {
  const _ChromeButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.on = false,
    this.dense = false,
    super.key,
  });

  final String label;
  final IconData? icon;
  final bool on;
  final bool dense;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final ink = onPressed == null
        ? ChromeColors.muted
        : on
        ? const Color(0xFF14171D)
        : ChromeColors.text;
    return Material(
      color: on && onPressed != null
          ? const Color(0xFFB9AFFF)
          : const Color(0xFF2C303A),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onPressed,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: dense ? 6 : 12,
            vertical: 7,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 17, color: ink),
                const SizedBox(width: 4),
              ],
              Flexible(
                child: Text(label, style: 13.0.chrome(weight: 600, color: ink)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SlideView extends StatelessWidget {
  const _SlideView({required this.studio});

  final StudioController studio;

  /// The slide, the stage and the time in it that the slide shows.
  static (PresentationPosition, Duration)? moment(StudioController studio) {
    final shown = studio.shown;
    if (shown == null) return null;
    return (shown.stage.position, shown.within.onFrame);
  }

  @override
  Widget build(BuildContext context) {
    final moment = _SlideView.moment(studio);
    if (moment == null) return const SizedBox();
    final (position, time) = moment;
    final deck = studio.deck;
    final size = deck.canvasSize;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: AspectRatio(
          aspectRatio: size.width / size.height,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: ChromeColors.line),
            ),
            child: ClipRect(
              child: FittedBox(
                child: deck.buildSlide(
                  context,
                  position.slide,
                  stage: position.stage,
                  time: time,
                  playthrough: studio.play,
                  slice: StudioController.pictureSlice,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReplaceDialog extends StatelessWidget {
  const _ReplaceDialog({required this.stage, required this.voice});

  final String stage;
  final StudioClip voice;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      child: ChromeSurface(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text("Replace the voice?", style: 17.0.chrome(weight: 650)),
              const SizedBox(height: 10),
              Text(
                "$stage has the voice ${voice.talkSound?.name}. A new recording takes "
                "its place; its sound stays in the studio until a prune, "
                "and undo brings it back.",
                style: 14.0.chrome(color: ChromeColors.muted),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  _ChromeButton(
                    key: const ValueKey("replace_cancel"),
                    label: "Keep it",
                    onPressed: () => Navigator.of(context).pop(false),
                  ),
                  const SizedBox(width: 8),
                  _ChromeButton(
                    key: const ValueKey("replace_confirm"),
                    label: "Record voice",
                    on: true,
                    onPressed: () => Navigator.of(context).pop(true),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KeyHints extends StatelessWidget {
  const _KeyHints({required this.studio});
  final StudioController studio;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: ChromeColors.line)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Wrap(
          spacing: 18,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const ChromeKeyHint(keys: ["Space"], label: "play / stop"),
            ChromeKeyHint(
              keys: const ["M"],
              label: switch (studio.placements.length) {
                _ when studio.playing => "note",
                0 => "note",
                1 => "note on this sound",
                final count => "note on these $count sounds",
              },
            ),
            if (studio.notes.isNotEmpty)
              ChromeKeyHint(
                keys: const ["Shift", "M"],
                label: studio.notesToCheck.isEmpty
                    ? "next note"
                    : "next answer",
              ),
            if (studio.selected is SelectedClips) ...const [
              ChromeKeyHint(keys: ["Shift", "click"], label: "add or drop one"),
              ChromeKeyHint(keys: ["Del"], label: "remove all"),
            ] else if (studio.placement case final p?) ...[
              if (studio.waveform == null)
                const ChromeKeyHint(
                  keys: ["Shift", "click"],
                  label: "select more",
                ),
              if (studio.waveform == null && !p.clip.track.onePerKey)
                const ChromeKeyHint(
                  keys: ["Shift", "drag"],
                  label: "link to a sound",
                ),
              if (studio.canSplit)
                ChromeKeyHint(
                  keys: [
                    if (Theme.of(context).platform == TargetPlatform.macOS)
                      "Cmd"
                    else
                      "Ctrl",
                    "B",
                  ],
                  label: "split",
                ),
              if (studio.canLift)
                const ChromeKeyHint(keys: ["Del"], label: "lift range"),
              if (studio.waveform != null)
                const ChromeKeyHint(keys: ["Esc"], label: "back"),
            ] else if (studio.selectedStage != null) ...const [
              ChromeKeyHint(
                keys: ["Shift", "drag end"],
                label: "keep the rest in place",
              ),
              ChromeKeyHint(keys: ["R"], label: "record"),
            ] else ...[
              const ChromeKeyHint(keys: ["G"], label: "go to time"),
              const ChromeKeyHint(keys: ["I", "O"], label: "mark range"),
              ChromeKeyHint(
                keys: [
                  if (Theme.of(context).platform == TargetPlatform.macOS)
                    "Option"
                  else
                    "Alt",
                  "scroll",
                ],
                label: "row height",
              ),
            ],
            if (studio.waveform != null)
              const ChromeKeyHint(keys: [",", "."], label: "slip 10 ms")
            else if (studio.selected != null)
              const ChromeKeyHint(keys: [",", "."], label: "nudge 10 ms"),
            if (studio.canUndo) const ChromeKeyHint(keys: ["Z"], label: "undo"),
            if (studio.canRedo)
              const ChromeKeyHint(keys: ["Shift", "Z"], label: "redo"),
          ],
        ),
      ),
    );
  }
}

/// The talk's own sound a clip plays, or null for a pick.
extension on StudioClip {
  StudioSound? get talkSound => switch (sound) {
    TalkSound(:final sound) => sound,
    _ => null,
  };
}

/// The studio's text and tooltips in its own look, instead of the deck's.
class _StudioTooltips extends StatelessWidget {
  const _StudioTooltips({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DefaultTextStyle(
    style: 14.0.chrome(),
    child: TooltipTheme(
      data: TooltipThemeData(
        waitDuration: 600.ms,
        verticalOffset: 18,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFF353945),
          borderRadius: BorderRadius.circular(7),
        ),
        textStyle: 12.0.chrome(),
      ),
      child: child,
    ),
  );
}
