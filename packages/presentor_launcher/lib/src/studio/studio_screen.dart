import "dart:async";
import "dart:math";

import "package:collection/collection.dart";
import "package:desktop_drop/desktop_drop.dart";
import "package:flutter/gestures.dart";
import "package:flutter/rendering.dart";
import "package:flutter/scheduler.dart";
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/engine.dart";
import "package:presentor/presentor.dart";
import "package:presentor/takes.dart";
import "package:presentor_launcher/src/playback_meter.dart";
import "package:presentor_launcher/src/studio/code_sound.dart";
import "package:presentor_launcher/src/studio/file_size.dart";
import "package:presentor_launcher/src/studio/sound_search.dart";
import "package:presentor_launcher/src/studio/studio_as_saved.dart";
import "package:presentor_launcher/src/studio/studio_audio_files.dart";
import "package:presentor_launcher/src/studio/studio_audio_lane.dart";
import "package:presentor_launcher/src/studio/studio_browser.dart";
import "package:presentor_launcher/src/studio/studio_clip_menu.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_export.dart"
    show showStudioExport;
import "package:presentor_launcher/src/studio/studio_key_names.dart";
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
import "package:presentor_launcher/src/studio/typed_dialog.dart";

part "studio_clip_fields.dart";
part "studio_conflict_panel.dart";
part "studio_inspector.dart";
part "studio_key_hints.dart";
part "studio_note_panel.dart";
part "studio_settings.dart";
part "studio_sound_fields.dart";
part "studio_text_fields.dart";
part "studio_top_bar.dart";
part "studio_version_value.dart";
part "take_inspector.dart";
part "take_list.dart";
part "take_outcome_editor.dart";
part "take_timeline.dart";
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

/// What the inspector shows the fields of: a visit of a performance, or what is
/// selected in the talk, or null for the talk itself.
typedef _Place = ({
  String? take,
  String? visit,
  StudioItem? item,
  bool isInWaveform,
});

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

  late final VoidCallback _unguard;

  @override
  void initState() {
    super.initState();
    _unguard = ControlGuard.install();
    _studio.addListener(_changed);
    _studio.takes?.addListener(_showUnsettled);
    if (widget.showTakes) unawaited(_studio.takes?.refresh());
  }

  late bool _inTakes = widget.showTakes && _studio.takes != null;

  final _browserMemory = BrowserMemory();

  int _asksAboutText = 0;

  /// What the fields of the inspector are about.
  _Place get _place {
    final takes = _inTakes ? _studio.takes : null;
    if (takes != null) {
      return (
        take: takes.opened?.take.id,
        visit: takes.selectedVisit,
        item: null,
        isInWaveform: false,
      );
    }
    return (
      take: null,
      visit: null,
      item: _studio.selected,
      isInWaveform: _studio.waveform != null,
    );
  }

  /// Where a field of the inspector is, for what is typed in it.
  TypedPlace get _typedPlace {
    final place = _place;
    return (
      name: _nameOf(place),
      isThere: () => _isThere(place),
      show: () => _goTo(place),
    );
  }

  TakeSegment? _partOf(_Place place) => _studio.takes?.resolved.segments
      .firstWhereOrNull((part) => part.visit.id == place.visit);

  String? _nameOf(_Place place) => _studio.nameOfItem(
    place.take == null
        ? place.item
        : switch (_partOf(place)) {
            final part? => SelectedStage(part.visit.key),
            null => null,
          },
  );

  bool _isThere(_Place place) => place.take == null
      ? _studio.holds(place.item)
      : _studio.takes?.opened?.take.id != place.take || _partOf(place) != null;

  void _goTo(_Place place) {
    final takes = place.take == null ? null : _studio.takes;
    setState(() => _inTakes = takes != null);
    if (takes != null) {
      unawaited(_goToVisit(takes, place.take!, place.visit));
      return;
    }
    _studio.select(place.item);
    if (place.isInWaveform) _studio.openWaveform();
  }

  Future<void> _goToVisit(StudioTakes takes, String take, String? visit) async {
    if (takes.opened?.take.id != take) await takes.open(take);
    if (takes.opened?.take.id == take) takes.select(visit: visit);
  }

  /// Shows the field [text] was typed in, if it is still there.
  void _showUnread(UnreadField text) {
    _openUnread(text);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _bringIntoView(text);
    });
  }

  final _unreadCards = GlobalKey();

  /// Shows what is asked about the texts that do not read, with the first of
  /// them open below it.
  void _askAboutUnread() {
    _openUnread(_studio.unreadTexts.first);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final cards = _unreadCards.currentContext;
      if (cards == null) return;
      unawaited(Scrollable.ensureVisible(cards, duration: 180.ms));
    });
  }

  void _openUnread(UnreadField text) {
    setState(() {
      _showInspector = true;
      if (text.field is StudioControl) _inTakes = false;
      if (MediaQuery.sizeOf(context).width < 900) _browser = false;
    });
    _studio.showUnread(text);
  }

  void _bringIntoView(UnreadField text) {
    void visit(Element element) {
      if (element.widget case KnobEntry(
        :final edit,
      ) when identical(edit.unread?[edit.spoken], text.unread)) {
        unawaited(Scrollable.ensureVisible(element, duration: 180.ms));
        return;
      }
      element.visitChildren(visit);
    }

    context.visitChildElements(visit);
  }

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
    _unguard();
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
    final asks = _studio.asksAboutText;
    final isAsked = asks > _asksAboutText;
    _asksAboutText = asks;
    if (isAsked) _askAboutUnread();
  }

  final _conflicts = GlobalKey();

  /// Shows what there is to choose, in the inspector.
  void _openConflicts() {
    final conflict = _studio.openConflict;
    if (conflict == null) return;
    if (_inTakes) _toggleTakes();
    _studio.closeWaveform();
    _openInspector();
    _studio.openToChoose(conflict);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final panel = _conflicts.currentContext;
      if (panel == null) return;
      unawaited(Scrollable.ensureVisible(panel, duration: 180.ms));
    });
  }

  /// Shows what there is to change where nothing is selected.
  void _openInspector() {
    _studio.select(null);
    _focus.requestFocus();
    setState(() {
      _showInspector = true;
      if (MediaQuery.sizeOf(context).width < 900) _browser = false;
    });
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
        StudioBrowser(
          studio: _studio,
          onImport: _import,
          memory: _browserMemory,
        ),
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
    final seen = _studio.seen;
    if (voice != null && !await _confirmReplace(stage.key, voice)) return;
    await seen.edit(() => _studio.startRecording(stage.key));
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
                    _studio.conflictCount,
                    (_showBrowser, _showTimeline, _inspectorVisible),
                    _inTakes,
                  ),
                  builder: () => _TopBar(
                    studio: _studio,
                    onClose: () => unawaited(_leave(widget.onClose)),
                    onSettings: _studio.hasControls ? _openInspector : null,
                    onConflicts: _openConflicts,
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
                      studio: _studio,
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
                  child: AsSaved(
                    studio: _studio,
                    child: RepaintBoundary(child: _audioBrowser()),
                  ),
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
                child: AsSaved(
                  studio: _studio,
                  child: StudioWatch(
                    shows: (
                      _studio,
                      _studio.picture,
                      _SlideView.moment(_studio),
                    ),
                    builder: () => _SlideView(studio: _studio),
                  ),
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
                    child: _Inspector(
                      studio: _studio,
                      onRecord: _record,
                      conflicts: _conflicts,
                    ),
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
    final color = visible ? StudioColors.accent : ChromeColors.muted;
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

class _ChromeButton extends StatefulWidget {
  const _ChromeButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.on = false,
    this.tint = const Color(0xFFB9AFFF),
    this.dense = false,
    super.key,
  });

  final String label;
  final IconData? icon;
  final bool on;

  /// The fill while it is [on].
  final Color tint;
  final bool dense;
  final VoidCallback? onPressed;

  @override
  State<_ChromeButton> createState() => _ChromeButtonState();
}

class _ChromeButtonState extends State<_ChromeButton> {
  bool _ringed = false;

  void _focused(bool focused) => setState(
    () => _ringed =
        focused &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional,
  );

  @override
  Widget build(BuildContext context) {
    final _ChromeButton(:label, :icon, :on, :tint, :dense, :onPressed) = widget;
    final ink = onPressed == null
        ? ChromeColors.muted
        : on
        ? const Color(0xFF14171D)
        : ChromeColors.text;
    return Material(
      color: on && onPressed != null ? tint : StudioColors.field,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: _ringed
            ? const BorderSide(
                color: ChromeColors.text,
                width: 2,
                strokeAlign: BorderSide.strokeAlignOutside,
              )
            : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onFocusChange: _focused,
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
                  playthrough: studio.picture,
                  slice: studio.picture == studio.play
                      ? StudioController.pictureSlice
                      : StudioController.slice,
                  overlay: studio.hasControls
                      ? _SlideHandles(studio: studio)
                      : null,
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
