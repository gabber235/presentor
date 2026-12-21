import "dart:async";
import "dart:math";

import "package:flutter/gestures.dart";
import "package:flutter/scheduler.dart";
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";

/// The launcher's studio for one talk: a top bar with the talk's name,
/// play and what another process changed last, the slide at the playhead
/// with an inspector of what is selected beside it, and the timeline
/// below, with a ruler and the tracks of the stages (their hold hatched),
/// beats, voice, sounds and music, all in the launcher's chrome.
///
/// | Key | Action |
/// | --- | --- |
/// | S | Leave the studio ([onClose]) |
/// | Space | Play from the playhead, or stop |
/// | Comma, Period | Nudge the selected end or clip by 10 ms |
/// | Z, Shift Z | Undo, redo |
/// | R | Record a voice take on the selected stage, or stop |
class StudioScreen extends StatefulWidget {
  /// Creates the studio of [controller]; [onClose] leaves it.
  const StudioScreen({
    required this.controller,
    required this.onClose,
    super.key,
  });

  /// The studio's state.
  final StudioController controller;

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
  bool _showInspector = true;
  bool _showTimeline = true;
  double? _inspectorWidth;
  double? _timelineHeight;

  StudioController get _studio => widget.controller;

  @override
  void initState() {
    super.initState();
    _studio.addListener(_changed);
  }

  @override
  void didUpdateWidget(StudioScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) return;
    oldWidget.controller.removeListener(_changed);
    widget.controller.addListener(_changed);
  }

  @override
  void dispose() {
    _studio.removeListener(_changed);
    _ticker.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _changed() {
    if (_studio.playing && !_ticker.isActive) {
      _last = Duration.zero;
      unawaited(_ticker.start());
    }
    if (!_studio.playing && _ticker.isActive) _ticker.stop();
    setState(() {});
  }

  void _tick(Duration elapsed) {
    final step = elapsed - _last;
    _last = elapsed;
    _studio.advance(step);
  }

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

  Future<bool> _confirmReplace(String key, StudioClip voice) async {
    final replace = await showDialog<bool>(
      context: context,
      builder: (context) => _ReplaceDialog(stage: key, voice: voice),
    );
    _focus.requestFocus();
    return replace ?? false;
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final shift = HardwareKeyboard.instance.isShiftPressed;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.keyS when event is KeyDownEvent:
        widget.onClose();
      case LogicalKeyboardKey.space when event is KeyDownEvent:
        _studio.togglePlay();
      case LogicalKeyboardKey.comma:
        _studio.nudge(-1);
      case LogicalKeyboardKey.period:
        _studio.nudge(1);
      case LogicalKeyboardKey.keyZ when shift:
        unawaited(_studio.redo());
      case LogicalKeyboardKey.keyZ:
        unawaited(_studio.undo());
      case LogicalKeyboardKey.keyR when event is KeyDownEvent:
        unawaited(_record());
      case LogicalKeyboardKey.escape when event is KeyDownEvent:
        _studio.select(null);
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: ColoredBox(
        key: const ValueKey("studio"),
        color: ChromeColors.navy,
        child: DefaultTextStyle(
          style: 14.0.chrome(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _TopBar(
                studio: _studio,
                onClose: widget.onClose,
                panels: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _PanelToggle(
                      name: "timeline",
                      visible: _showTimeline,
                      onToggle: () =>
                          setState(() => _showTimeline = !_showTimeline),
                    ),
                    _PanelToggle(
                      name: "inspector",
                      visible: _showInspector,
                      onToggle: () {
                        _focus.requestFocus();
                        setState(() => _showInspector = !_showInspector);
                      },
                    ),
                  ],
                ),
              ),
              Expanded(child: LayoutBuilder(builder: _workspace)),
              const _KeyHints(),
            ],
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
              Expanded(child: _SlideView(studio: _studio)),
              if (_showInspector) ...[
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
                  child: _Inspector(studio: _studio, onRecord: _record),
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
        Visibility(
          visible: _showTimeline,
          maintainState: true,
          child: SizedBox(
            height: height(),
            child: _TimelineView(studio: _studio),
          ),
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
    final color = visible ? ChromeColors.accentLight : ChromeColors.muted;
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

class _PanelDivider extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final horizontal = axis == Axis.horizontal;
    void resize(DragUpdateDetails details) => onResize(details.primaryDelta!);
    return MouseRegion(
      cursor: horizontal
          ? SystemMouseCursors.resizeLeftRight
          : SystemMouseCursors.resizeUpDown,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onHorizontalDragUpdate: horizontal ? resize : null,
        onVerticalDragUpdate: horizontal ? null : resize,
        onDoubleTap: onReset,
        child: SizedBox(
          width: horizontal ? 10 : null,
          height: horizontal ? null : 10,
          child: Center(
            child: Container(
              width: horizontal ? 3 : 38,
              height: horizontal ? 38 : 3,
              decoration: BoxDecoration(
                color: ChromeColors.muted,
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
  });

  final Widget panels;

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
            on: true,
            onPressed: onClose,
          ),
          const SizedBox(width: 8),
          _ChromeButton(
            key: const ValueKey("studio_play"),
            label: studio.playing ? "Stop" : "Play",
            icon: studio.playing
                ? Icons.stop_rounded
                : Icons.play_arrow_rounded,
            on: studio.playing,
            onPressed: studio.togglePlay,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: switch ((error, toast)) {
                (final error?, _) => _Toast(
                  key: const ValueKey("studio_error"),
                  text: error,
                  color: ChromeColors.ink,
                ),
                (_, final toast?) => _Toast(
                  key: const ValueKey("studio_toast"),
                  text: toast,
                  color: ChromeColors.accent,
                ),
                _ => const SizedBox(),
              },
            ),
          ),
          if (studio.recording) ...[
            const Icon(Icons.fiber_manual_record, color: ChromeColors.ink),
            const SizedBox(width: 6),
            Text("Recording", style: 14.0.chrome(color: ChromeColors.ink)),
            const SizedBox(width: 16),
          ],
          Text(
            "${_clock(studio.playhead)} / ${_clock(studio.timeline.length)}",
            key: const ValueKey("studio_time"),
            style: 15.0.chrome(weight: 600),
          ),
          const SizedBox(width: 12),
          panels,
        ],
      ),
    );
  }
}

class _Toast extends StatelessWidget {
  const _Toast({required this.text, required this.color, super.key});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Text(
          text,
          overflow: TextOverflow.ellipsis,
          style: 13.0.chrome(weight: 550),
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
    super.key,
  });

  final String label;
  final IconData? icon;
  final bool on;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: on ? ChromeColors.accent : ChromeColors.raised,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: ChromeColors.text),
                const SizedBox(width: 4),
              ],
              Text(label, style: 13.0.chrome(weight: 600)),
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

  @override
  Widget build(BuildContext context) {
    final shown = studio.shown;
    if (shown == null) return const SizedBox();
    final deck = studio.deck.withStudio(studio.layer);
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
                  shown.stage.slide,
                  stage: shown.stage.index,
                  time: Animator.onFrame(shown.within),
                  playthrough: studio.play,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Inspector extends StatelessWidget {
  const _Inspector({required this.studio, required this.onRecord});

  final StudioController studio;
  final Future<void> Function() onRecord;

  @override
  Widget build(BuildContext context) {
    final children = switch (studio.selected) {
      SelectedStage() => _stage(studio.selectedStage),
      SelectedBeat() => _beat(studio.selectedBeat),
      SelectedClip() => _clip(studio.selectedClip),
      null => [
        Text(
          "Select a stage, beat or clip on the timeline to change it.",
          style: 14.0.chrome(color: ChromeColors.muted),
        ),
      ],
    };
    return Container(
      key: const ValueKey("studio_inspector"),
      decoration: const BoxDecoration(
        color: ChromeColors.raised,
        border: Border(left: BorderSide(color: ChromeColors.line)),
      ),
      padding: const EdgeInsets.all(16),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }

  List<Widget> _stage(TimelineStage? stage) {
    if (stage == null) return const [];
    final voice = studio.voiceOf(stage.key);
    return [
      _Heading("Stage", stage.key),
      _Fact("Starts", _seconds(stage.start)),
      _Fact("Rests after", _seconds(stage.rests)),
      _TimeField(
        key: const ValueKey("inspector_hold"),
        label: "Hold",
        value: stage.hold ?? stage.length,
        from: stage.holdFrom,
        onSet: (hold) => studio.setHold(stage.key, hold),
        onReset: stage.holdFrom == StudioSource.studio
            ? () => studio.unset(StudioSetting.hold.on(stage.key))
            : null,
      ),
      const SizedBox(height: 16),
      _Fact("Voice", voice?.talkSound?.name ?? "none"),
      const SizedBox(height: 8),
      _ChromeButton(
        key: const ValueKey("inspector_record"),
        label: studio.recording ? "Stop recording" : "Record a take",
        icon: studio.recording ? Icons.stop_rounded : Icons.mic_rounded,
        on: studio.recording,
        onPressed: () => unawaited(onRecord()),
      ),
    ];
  }

  List<Widget> _beat(TimelineBeat? beat) {
    if (beat == null) return const [];
    final key = ScriptKey.withoutRounds(beat.key);
    return [
      _Heading("Beat", beat.key),
      _Fact("Starts", _seconds(beat.start)),
      _TimeField(
        key: const ValueKey("inspector_length"),
        label: "Length",
        value: beat.length,
        from: beat.lengthFrom,
        onSet: (length) => studio.setLength(beat.key, length),
        onReset:
            studio.layer.settings.cells.containsKey(
              StudioSetting.length.on(key),
            )
            ? () => studio.unset(StudioSetting.length.on(key))
            : null,
      ),
    ];
  }

  List<Widget> _clip(StudioClip? clip) {
    if (clip == null) return const [];
    return [
      _Heading("${_title(clip.track.name)} clip", clip.id),
      _Fact("Sound", switch (clip.sound) {
        TalkSound(:final sound) => sound.name,
        PinnedSound(:final hash) =>
          studio.layer.library.sounds[hash]?.name ?? hash,
        AutoSound() => StudioTable.auto,
      }),
      _Fact("On", clip.key),
      _ClipField(
        key: const ValueKey("inspector_offset"),
        label: "Offset",
        clip: clip,
        field: ClipField.offset,
        onSet: studio.setClip,
      ),
      const SizedBox(height: 12),
      Text("Gain ${clip.gain.toStringAsFixed(1)} dB", style: 13.0.chrome()),
      Slider(
        key: const ValueKey("inspector_gain"),
        value: clip.gain.clamp(-30, 12).toDouble(),
        min: -30,
        max: 12,
        divisions: 84,
        activeColor: ChromeColors.accentLight,
        inactiveColor: ChromeColors.line,
        onChanged: (_) {},
        onChangeEnd: (gain) => studio.setClip(clip.copyWith(gain: gain)),
      ),
      _ClipField(
        key: const ValueKey("inspector_in"),
        label: "Cut in",
        clip: clip,
        field: ClipField.cutIn,
        onSet: studio.setClip,
      ),
      _ClipField(
        key: const ValueKey("inspector_out"),
        label: "Cut out",
        clip: clip,
        field: ClipField.cutOut,
        onSet: studio.setClip,
      ),
    ];
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.kind, this.name);

  final String kind;
  final String name;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(kind, style: 12.0.chrome(color: ChromeColors.muted)),
          Text(name, style: 15.0.chrome(weight: 650)),
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: 96,
            child: Text(label, style: 13.0.chrome(color: ChromeColors.muted)),
          ),
          Expanded(child: Text(value, style: 13.0.chrome())),
        ],
      ),
    );
  }
}

/// A field that edits a time and says where its value comes from.
class _TimeField extends StatelessWidget {
  const _TimeField({
    required this.label,
    required this.value,
    required this.from,
    required this.onSet,
    this.onReset,
    super.key,
  });

  final String label;
  final Duration value;
  final StudioSource? from;
  final ValueChanged<Duration> onSet;
  final VoidCallback? onReset;

  @override
  Widget build(BuildContext context) {
    return _TextEntry(
      label: label,
      text: _seconds(value),
      note: from?.name,
      onSubmit: (text) {
        final time = StudioValue.duration.parse(text);
        if (time is Duration) onSet(time);
      },
      onReset: onReset,
    );
  }
}

class _ClipField extends StatelessWidget {
  const _ClipField({
    required this.label,
    required this.clip,
    required this.field,
    required this.onSet,
    super.key,
  });

  final String label;
  final StudioClip clip;
  final ClipField field;
  final ValueChanged<StudioClip> onSet;

  @override
  Widget build(BuildContext context) {
    final set = clip.values[field] != null;
    return _TextEntry(
      label: label,
      text: set ? clip.show(field) : "",
      hint: switch ((field, clip.talkSound)) {
        (ClipField.cutIn, final sound?) => _ms(clip.fromIn(sound)),
        (ClipField.cutOut, final sound?) => _ms(clip.toIn(sound)),
        _ => null,
      },
      onSubmit: (text) => onSet(
        clip.withText(
          field,
          text,
          sounds: {?clip.talkSound?.hash: ?clip.talkSound},
        ),
      ),
      onReset: set && field.fallback == null
          ? () => onSet(clip.withValues({field: null}))
          : null,
    );
  }
}

class _TextEntry extends StatefulWidget {
  const _TextEntry({
    required this.label,
    required this.text,
    required this.onSubmit,
    this.note,
    this.hint,
    this.onReset,
  });

  final String label;
  final String text;
  final String? note;
  final String? hint;
  final ValueChanged<String> onSubmit;
  final VoidCallback? onReset;

  @override
  State<_TextEntry> createState() => _TextEntryState();
}

class _TextEntryState extends State<_TextEntry> {
  late final _text = TextEditingController(text: widget.text);
  String? _problem;

  @override
  void didUpdateWidget(_TextEntry oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) _text.text = widget.text;
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit(String text) {
    try {
      widget.onSubmit(text.trim());
      setState(() => _problem = null);
    } on FormatException catch (error) {
      setState(() => _problem = error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(widget.label, style: 13.0.chrome(color: ChromeColors.muted)),
              if (widget.note case final note?) ...[
                const SizedBox(width: 6),
                Text("($note)", style: 12.0.chrome(color: ChromeColors.muted)),
              ],
              const Spacer(),
              if (widget.onReset case final reset?)
                GestureDetector(
                  onTap: reset,
                  child: Text(
                    "use code",
                    style: 12.0.chrome(color: ChromeColors.accentLight),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          TextField(
            controller: _text,
            style: 14.0.chrome(),
            cursorColor: ChromeColors.accentLight,
            onSubmitted: _submit,
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: ChromeColors.navy,
              hintText: widget.hint,
              hintStyle: 14.0.chrome(color: ChromeColors.muted),
              errorText: _problem,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: const BorderSide(color: ChromeColors.line),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: const BorderSide(color: ChromeColors.line),
              ),
            ),
          ),
        ],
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
                "$stage has the voice ${voice.talkSound?.name}. A new take takes "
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
                    label: "Record a new take",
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
  const _KeyHints();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: ChromeColors.line)),
      ),
      child: const Wrap(
        spacing: 18,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ChromeKeyHint(keys: ["S"], label: "studio"),
          ChromeKeyHint(keys: ["Space"], label: "play / stop"),
          Text("Drag edges or clips"),
          ChromeKeyHint(keys: [",", "."], label: "nudge 10 ms"),
          ChromeKeyHint(keys: ["Z"], label: "undo"),
          ChromeKeyHint(keys: ["⇧", "Z"], label: "redo"),
          ChromeKeyHint(keys: ["R"], label: "record"),
        ],
      ),
    );
  }
}

/// The tracks of the timeline, each with its height.
enum _Track {
  stages("Stages", 40),
  beats("Beats", 26),
  voice("Voice", 44, {ClipTrack.voice}),
  sounds("Sounds", 26, {ClipTrack.sound, ClipTrack.pick}),
  music("Music", 26, {ClipTrack.music});

  const _Track(this.label, this.height, [this.clips = const {}]);

  final String label;
  final double height;

  /// The clip tracks whose clips it shows.
  final Set<ClipTrack> clips;
}

class _TimelineView extends StatefulWidget {
  const _TimelineView({required this.studio});

  final StudioController studio;

  @override
  State<_TimelineView> createState() => _TimelineViewState();
}

class _TimelineViewState extends State<_TimelineView> {
  static const _labels = 84.0;
  static const _ruler = 26.0;
  double _perSecond = 80;
  double _scroll = 0;
  double _width = 0;
  final _peaks = <String, Future<List<double>?>>{};

  StudioController get _studio => widget.studio;

  double _x(Duration time) =>
      time.inMicroseconds / 1000000 * _perSecond - _scroll;

  Duration _time(double x) => ((x + _scroll) / _perSecond).seconds;

  Duration _span(double dx) => (dx / _perSecond).seconds;

  void _follow() {
    final x = _x(_studio.playhead);
    if (x >= 0 && x <= _width) return;
    _scroll = max(0, _scroll + x - _width * 0.2);
  }

  void _wheel(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final zoom =
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isControlPressed;
    setState(() {
      if (zoom) {
        final at = _time(event.localPosition.dx - _labels);
        _perSecond = (_perSecond * pow(1.002, -event.scrollDelta.dy))
            .clamp(4, 2000)
            .toDouble();
        _scroll = max(
          0,
          at.inMicroseconds / 1000000 * _perSecond -
              (event.localPosition.dx - _labels),
        );
        return;
      }
      final delta = event.scrollDelta.dx != 0
          ? event.scrollDelta.dx
          : event.scrollDelta.dy;
      final end = _studio.timeline.length.inMicroseconds / 1000000 * _perSecond;
      _scroll = (_scroll + delta).clamp(0, max(0, end - _width / 2)).toDouble();
    });
  }

  /// The waveform of [sound], read once; one that cannot be read yet, such
  /// as audio not pulled, is read again on a later build, as playback
  /// loads it again, so it shows once its file is there.
  Future<List<double>?> _peaksOf(PlacedClip placed) =>
      _peaks[placed.sound.hash] ??= _studio.session.audio
          .peaks(placed, 400)
          .then((peaks) {
            if (peaks == null) _peaks.remove(placed.sound.hash);
            return peaks;
          });

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerSignal: _wheel,
      child: LayoutBuilder(
        builder: (context, constraints) {
          _width = constraints.maxWidth - _labels;
          if (_studio.playing) _follow();
          final from = _time(0);
          final to = _time(_width);
          bool seen(Duration start, Duration end) => end >= from && start <= to;
          final rows = <Widget>[];
          final available = max(
            0.0,
            constraints.maxHeight - _ruler - 4 * _Track.values.length,
          );
          final scale =
              available /
              _Track.values.fold<double>(0, (sum, track) => sum + track.height);
          var top = _ruler;
          for (final track in _Track.values) {
            final height = track.height * scale;
            rows.add(
              Positioned(
                left: 0,
                top: top,
                width: _labels,
                height: height,
                child: Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      track.label,
                      style: 12.0.chrome(color: ChromeColors.muted),
                    ),
                  ),
                ),
              ),
            );
            final items = switch (track) {
              _Track.stages => [
                for (final stage in _studio.timeline.stages)
                  if (seen(stage.start, stage.end)) _stageBlock(stage),
              ],
              _Track.beats => [
                for (final stage in _studio.timeline.stages)
                  for (final beat in stage.beats)
                    if (seen(beat.start, beat.end)) _beatBlock(beat),
              ],
              _Track.voice || _Track.sounds || _Track.music => [
                for (final placed in _studio.timeline.clips)
                  if (track.clips.contains(placed.clip.track) &&
                      seen(placed.start, placed.end))
                    _clipBlock(placed, track),
              ],
            };
            rows.add(
              Positioned(
                left: _labels,
                right: 0,
                top: top,
                height: height,
                child: ClipRect(
                  key: ValueKey("track:${track.label}"),
                  child: Stack(clipBehavior: Clip.none, children: items),
                ),
              ),
            );
            top += height + 4;
          }
          final playhead = _x(_studio.playhead);
          return ColoredBox(
            color: ChromeColors.navy,
            child: Stack(
              children: [
                Positioned(
                  left: _labels,
                  right: 0,
                  top: 0,
                  height: _ruler,
                  child: GestureDetector(
                    key: const ValueKey("studio_ruler"),
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (details) =>
                        _studio.seek(_time(details.localPosition.dx)),
                    onHorizontalDragUpdate: (details) =>
                        _studio.seek(_time(details.localPosition.dx)),
                    child: CustomPaint(
                      painter: _RulerPainter(
                        perSecond: _perSecond,
                        scroll: _scroll,
                      ),
                    ),
                  ),
                ),
                ...rows,
                if (playhead >= 0 && playhead <= _width)
                  Positioned(
                    key: const ValueKey("studio_playhead"),
                    left: _labels + playhead - 1,
                    top: 0,
                    bottom: 0,
                    width: 2,
                    child: const IgnorePointer(
                      child: ColoredBox(color: ChromeColors.ink),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _stageBlock(TimelineStage stage) {
    final rests = stage.rests < stage.length ? stage.rests : stage.length;
    final selected = _studio.selected == SelectedStage(stage.key);
    return _TimedBlock(
      key: ValueKey("stage:${stage.key}"),
      left: _x(stage.start),
      width: _x(stage.end) - _x(stage.start),
      selected: selected,
      onTap: () {
        _studio
          ..select(SelectedStage(stage.key))
          ..seek(stage.start, sound: false);
      },
      onEnd: (dx) =>
          _studio.setHold(stage.key, (stage.hold ?? stage.length) + _span(dx)),
      builder: (width) => _StageBody(
        name: stage.key.split("/").last,
        solid: min(width, rests.inMicroseconds / 1000000 * _perSecond),
        width: width,
        fromStudio: stage.holdFrom != StudioSource.code,
        selected: selected,
      ),
    );
  }

  Widget _beatBlock(TimelineBeat beat) {
    final selected = _studio.selected == SelectedBeat(beat.key);
    return _TimedBlock(
      key: ValueKey("beat:${beat.key}"),
      left: _x(beat.start),
      width: max(2, _x(beat.end) - _x(beat.start)),
      selected: selected,
      onTap: () => _studio.select(SelectedBeat(beat.key)),
      onEnd: (dx) => _studio.setLength(beat.key, beat.length + _span(dx)),
      builder: (width) => _Bar(
        label: beat.key.split("/").last,
        color: const Color(0xFF7C5CD6),
        selected: selected,
      ),
    );
  }

  /// The menu of the pick [placed], at [at]: every sound of its kind's
  /// group to pin it to, and the automatic pick.
  Future<void> _pickMenu(PlacedClip placed, Offset at) async {
    final kind = placed.kind!;
    final pinned = placed.clip.sound is PinnedSound;
    final chosen = await showMenu<({StudioSound? sound})>(
      context: context,
      position: RelativeRect.fromLTRB(at.dx, at.dy, at.dx, at.dy),
      items: [
        PopupMenuItem(
          key: const ValueKey("pick:auto"),
          value: (sound: null),
          child: Text(
            pinned ? "Automatic pick" : "Automatic pick (now)",
            style: 13.0.chrome(),
          ),
        ),
        for (final sound in _studio.layer.library.groupOf(kind.name))
          PopupMenuItem(
            key: ValueKey("pick:${sound.hash}"),
            value: (sound: sound),
            child: Text(
              sound.hash == placed.sound.hash && pinned
                  ? "${sound.name} (pinned)"
                  : sound.name,
              style: 13.0.chrome(),
            ),
          ),
      ],
    );
    if (!mounted || chosen == null) return;
    _studio.pin(placed.key, chosen.sound);
  }

  Widget _clipBlock(PlacedClip placed, _Track track) {
    final clip = placed.clip;
    final selected = _studio.selected == SelectedClip(clip.id);
    final left = _x(placed.start);
    final width = max(3.0, _x(placed.end) - left);
    return _TimedBlock(
      key: ValueKey("clip:${clip.id}:${placed.key}"),
      left: left,
      width: width,
      selected: selected,
      moves: true,
      onTap: () => _studio.select(SelectedClip(clip.id)),
      onMenu: placed.kind == null
          ? null
          : (at) => unawaited(_pickMenu(placed, at)),
      onEnd: (dx) =>
          _studio.setClip(clip.copyWith(offset: clip.offset + _span(dx))),
      builder: (width) => switch (track) {
        _Track.voice => _VoiceBody(
          clip: clip,
          sound: placed.sound,
          peaks: _peaksOf(placed),
          selected: selected,
        ),
        _Track.sounds => _SoundTick(
          selected: selected,
          name: switch (placed.kind) {
            final kind? => "${kind.name}: ${placed.sound.name}",
            null => clip.id,
          },
        ),
        _ => _MusicBar(
          name: placed.sound.name,
          fade: placed.fadeAt == null
              ? null
              : (placed.fadeAt! - placed.start).inMicroseconds /
                    max(1, (placed.end - placed.start).inMicroseconds),
          selected: selected,
        ),
      },
    );
  }
}

/// A block on a track at [left], [width] wide, that drags: by its right
/// edge, or when it [moves] by its body, telling [onEnd] how far; a
/// secondary tap opens its menu ([onMenu]) where it has one.
class _TimedBlock extends StatefulWidget {
  const _TimedBlock({
    required this.left,
    required this.width,
    required this.selected,
    required this.onTap,
    required this.onEnd,
    required this.builder,
    this.onMenu,
    this.moves = false,
    super.key,
  });

  final double left;
  final double width;
  final bool selected;
  final bool moves;
  final VoidCallback onTap;
  final ValueChanged<Offset>? onMenu;
  final ValueChanged<double> onEnd;
  final Widget Function(double width) builder;

  @override
  State<_TimedBlock> createState() => _TimedBlockState();
}

class _TimedBlockState extends State<_TimedBlock> {
  double _drag = 0;

  void _update(DragUpdateDetails details) =>
      setState(() => _drag += details.delta.dx);

  void _end(DragEndDetails details) {
    final drag = _drag;
    setState(() => _drag = 0);
    if (drag != 0) widget.onEnd(drag);
  }

  @override
  Widget build(BuildContext context) {
    final width = widget.moves ? widget.width : max(2.0, widget.width + _drag);
    final left = widget.moves ? widget.left + _drag : widget.left;
    return Positioned(
      left: left,
      width: width,
      top: 0,
      bottom: 0,
      child: GestureDetector(
        dragStartBehavior: DragStartBehavior.down,
        onTap: widget.onTap,
        onSecondaryTapUp: widget.onMenu == null
            ? null
            : (details) => widget.onMenu!(details.globalPosition),
        onHorizontalDragStart: widget.moves ? (_) => widget.onTap() : null,
        onHorizontalDragUpdate: widget.moves ? _update : null,
        onHorizontalDragEnd: widget.moves ? _end : null,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(child: widget.builder(width)),
            if (!widget.moves)
              Positioned(
                key: const ValueKey("edge"),
                right: -4,
                top: 0,
                bottom: 0,
                width: 10,
                child: MouseRegion(
                  cursor: SystemMouseCursors.resizeLeftRight,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    dragStartBehavior: DragStartBehavior.down,
                    onHorizontalDragStart: (_) => widget.onTap(),
                    onHorizontalDragUpdate: _update,
                    onHorizontalDragEnd: _end,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StageBody extends StatelessWidget {
  const _StageBody({
    required this.name,
    required this.solid,
    required this.width,
    required this.fromStudio,
    required this.selected,
  });

  final String name;
  final double solid;
  final double width;
  final bool fromStudio;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    const color = ChromeColors.accent;
    return Container(
      margin: const EdgeInsets.only(right: 1),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: selected ? ChromeColors.text : ChromeColors.accentLight,
          width: selected ? 2 : 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: CustomPaint(
          painter: _HatchPainter(solid: solid, color: color),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.clip,
                style: 12.0.chrome(weight: fromStudio ? 700 : 550),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HatchPainter extends CustomPainter {
  const _HatchPainter({required this.solid, required this.color});

  final double solid;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Rect.fromLTWH(0, 0, solid, size.height),
      Paint()..color = color.withValues(alpha: 0.85),
    );
    final hold = Rect.fromLTWH(solid, 0, size.width - solid, size.height);
    canvas
      ..drawRect(hold, Paint()..color = color.withValues(alpha: 0.25))
      ..save()
      ..clipRect(hold);
    final line = Paint()
      ..color = color.withValues(alpha: 0.7)
      ..strokeWidth = 1.5;
    for (var x = solid - size.height; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), line);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HatchPainter oldDelegate) =>
      oldDelegate.solid != solid || oldDelegate.color != color;
}

class _Bar extends StatelessWidget {
  const _Bar({
    required this.label,
    required this.color,
    required this.selected,
  });

  final String label;
  final Color color;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(right: 1),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(3),
        border: selected
            ? Border.all(color: ChromeColors.text, width: 2)
            : null,
      ),
      alignment: Alignment.centerLeft,
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.clip,
        style: 11.0.chrome(weight: 550),
      ),
    );
  }
}

class _VoiceBody extends StatelessWidget {
  const _VoiceBody({
    required this.clip,
    required this.sound,
    required this.peaks,
    required this.selected,
  });

  final StudioClip clip;
  final StudioSound sound;
  final Future<List<double>?> peaks;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final length = max(1, sound.length.inMicroseconds);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFF1E8C6E).withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: selected ? ChromeColors.text : const Color(0xFF2FBF95),
          width: selected ? 2 : 1,
        ),
      ),
      child: FutureBuilder(
        future: peaks,
        builder: (context, snapshot) => CustomPaint(
          painter: _WavePainter(
            peaks: snapshot.data ?? const [],
            from: clip.fromIn(sound).inMicroseconds / length,
            to: clip.toIn(sound).inMicroseconds / length,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            child: Align(
              alignment: Alignment.topLeft,
              child: Text(
                sound.name,
                maxLines: 1,
                overflow: TextOverflow.clip,
                style: 11.0.chrome(weight: 550),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  const _WavePainter({
    required this.peaks,
    required this.from,
    required this.to,
  });

  final List<double> peaks;
  final double from;
  final double to;

  @override
  void paint(Canvas canvas, Size size) {
    if (peaks.isEmpty || to <= from) return;
    final paint = Paint()
      ..color = const Color(0xFF2FBF95)
      ..strokeWidth = 1;
    final middle = size.height / 2;
    for (var x = 0.0; x < size.width; x += 2) {
      final at = from + (to - from) * x / size.width;
      final peak =
          peaks[(at * peaks.length).floor().clamp(0, peaks.length - 1)];
      final half = peak * (size.height / 2 - 2);
      canvas.drawLine(
        Offset(x, middle - half),
        Offset(x, middle + half),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_WavePainter oldDelegate) =>
      oldDelegate.peaks != peaks ||
      oldDelegate.from != from ||
      oldDelegate.to != to;
}

class _SoundTick extends StatelessWidget {
  const _SoundTick({required this.selected, required this.name});

  final bool selected;
  final String name;

  @override
  Widget build(BuildContext context) {
    const color = Color(0xFFF2A93B);
    return Tooltip(
      message: name,
      child: Stack(
        children: [
          Positioned.fill(
            child: ColoredBox(color: color.withValues(alpha: 0.22)),
          ),
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: selected ? 4 : 3,
            child: ColoredBox(color: selected ? ChromeColors.text : color),
          ),
        ],
      ),
    );
  }
}

class _MusicBar extends StatelessWidget {
  const _MusicBar({
    required this.name,
    required this.fade,
    required this.selected,
  });

  final String name;
  final double? fade;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    const color = Color(0xFFD65C8A);
    final fade = this.fade;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(3),
        border: selected
            ? Border.all(color: ChromeColors.text, width: 2)
            : null,
        gradient: LinearGradient(
          colors: [
            color.withValues(alpha: 0.7),
            color.withValues(alpha: 0.7),
            color.withValues(alpha: fade == null ? 0.7 : 0.05),
          ],
          stops: [0, fade ?? 1, 1],
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.centerLeft,
      child: Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.clip,
        style: 11.0.chrome(weight: 550),
      ),
    );
  }
}

class _RulerPainter extends CustomPainter {
  const _RulerPainter({required this.perSecond, required this.scroll});

  final double perSecond;
  final double scroll;

  @override
  void paint(Canvas canvas, Size size) {
    final step = [
      0.1,
      0.5,
      1,
      5,
      10,
      30,
      60,
      300,
    ].firstWhere((seconds) => seconds * perSecond >= 60, orElse: () => 600);
    final line = Paint()..color = ChromeColors.line;
    canvas.drawLine(
      Offset(0, size.height - 1),
      Offset(size.width, size.height - 1),
      line,
    );
    final first = (scroll / perSecond / step).floor();
    for (var index = first; ; index++) {
      final seconds = index * step;
      final x = seconds * perSecond - scroll;
      if (x > size.width) break;
      canvas.drawLine(Offset(x, size.height - 8), Offset(x, size.height), line);
      TextPainter(
          text: TextSpan(
            text: _clock(seconds.seconds),
            style: 10.0.chrome(color: ChromeColors.muted),
          ),
          textDirection: TextDirection.ltr,
        )
        ..layout()
        ..paint(canvas, Offset(x + 3, 2))
        ..dispose();
    }
  }

  @override
  bool shouldRepaint(_RulerPainter oldDelegate) =>
      oldDelegate.perSecond != perSecond || oldDelegate.scroll != scroll;
}

String _title(String word) => "${word[0].toUpperCase()}${word.substring(1)}";

String _seconds(Duration time) =>
    "${(time.inMilliseconds / 1000).toStringAsFixed(2)}s";

String _ms(Duration time) => "${time.inMilliseconds}ms";

String _clock(Duration time) {
  final minutes = time.inMinutes;
  final seconds = time.inMilliseconds % 60000 / 1000;
  return "$minutes:${seconds.toStringAsFixed(2).padLeft(5, "0")}";
}

/// The talk's own sound a clip plays, or null for a pick.
extension on StudioClip {
  StudioSound? get talkSound => switch (sound) {
    TalkSound(:final sound) => sound,
    _ => null,
  };
}
