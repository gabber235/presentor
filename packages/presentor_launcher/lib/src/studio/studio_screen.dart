import "dart:async";
import "dart:math";

import "package:flutter/gestures.dart";
import "package:flutter/scheduler.dart";
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_timeline_view.dart";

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
      case LogicalKeyboardKey.keyN when event is KeyDownEvent:
        _studio.toggleSnap();
      case LogicalKeyboardKey.keyS when event is KeyDownEvent:
        widget.onClose();
      case LogicalKeyboardKey.space when event is KeyDownEvent:
        _studio.togglePlay();
      case LogicalKeyboardKey.arrowLeft:
        _studio.stepFrame(-1);
      case LogicalKeyboardKey.arrowRight:
        _studio.stepFrame(1);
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
        if (_studio.waveform != null) {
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

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: ColoredBox(
        key: const ValueKey("studio"),
        color: const Color(0xFF101217),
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
                      onToggle: () {
                        if (_studio.waveform != null) _studio.closeWaveform();
                        setState(() => _showTimeline = !_showTimeline);
                      },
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
        StudioTimelineView(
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
                  color: const Color(0xFF464260),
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
      color: on ? const Color(0xFF464260) : const Color(0xFF2C303A),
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
        color: Color(0xFF191C23),
        border: Border(left: BorderSide(color: ChromeColors.line)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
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
      _Heading("Stage", studioName(stage.key)),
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
      _Heading("Beat", studioName(beat.key)),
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
    final placed = studio.placement;
    final name = placed?.sound.name ?? clip.talkSound?.name ?? "Automatic";
    return [
      Row(
        children: [
          Expanded(child: _Heading(_title(clip.track.name), name)),
          if (placed != null)
            IconButton(
              tooltip: "Listen",
              icon: const Icon(
                Icons.headphones_rounded,
                size: 18,
                color: ChromeColors.text,
              ),
              onPressed: studio.listen,
            ),
        ],
      ),
      if (placed != null && !clip.track.onePerKey)
        _Placement(studio: studio, placed: placed)
      else
        _Fact("Stage", studioName(clip.key)),
      _ClipField(
        key: const ValueKey("inspector_offset"),
        label: clip.key == StudioClip.fixed ? "Start" : "Offset",
        clip: clip,
        field: ClipField.offset,
        onSet: studio.setClip,
      ),
      const SizedBox(height: 4),
      if (placed != null && placed.kind == null)
        _ChromeButton(
          label: studio.waveform == null ? "Edit waveform" : "Back to timeline",
          icon: Icons.graphic_eq_rounded,
          on: studio.waveform != null,
          onPressed: studio.waveform == null
              ? studio.openWaveform
              : studio.closeWaveform,
        ),
      const SizedBox(height: 4),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final edge in [ClipField.cutIn, ClipField.cutOut])
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(right: 6),
                child: _ClipField(
                  key: ValueKey(
                    edge == ClipField.cutIn ? "inspector_in" : "inspector_out",
                  ),
                  label: edge == ClipField.cutIn ? "In" : "Out",
                  clip: clip,
                  field: edge,
                  onSet: (updated) {
                    if (edge == ClipField.cutIn &&
                        placed != null &&
                        placed.kind == null) {
                      final delta =
                          updated.fromIn(placed.sound) -
                          clip.fromIn(placed.sound);
                      studio.setClip(
                        updated.copyWith(offset: clip.offset + delta),
                      );
                    } else {
                      studio.setClip(updated);
                    }
                  },
                ),
              ),
            ),
        ],
      ),
      _Gain(
        key: ValueKey(clip.id),
        value: clip.gain,
        onSet: (gain) => studio.setClip(clip.copyWith(gain: gain)),
      ),
    ];
  }
}

class _Placement extends StatelessWidget {
  const _Placement({required this.studio, required this.placed});
  final StudioController studio;
  final PlacedClip placed;
  @override
  Widget build(BuildContext context) {
    final clip = placed.clip;
    final current = studio
        .targets(clip)
        .where(
          (t) =>
              t.key == clip.key &&
              (t.occurrence == null || t.occurrence == placed.key),
        )
        .firstOrNull;
    return Column(
      children: [
        Row(
          children: [
            Text("Placement", style: 12.0.chrome(color: ChromeColors.muted)),
            const SizedBox(width: 8),
            Expanded(
              child: PopupMenuButton<StudioTarget>(
                key: const ValueKey("placement"),
                tooltip: "Change placement",
                onSelected: studio.attach,
                itemBuilder: (_) => [
                  for (final target in studio.targets(clip))
                    PopupMenuItem(
                      value: target,
                      child: Text(target.label, style: 13.0.chrome()),
                    ),
                ],
                child: Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2C303A),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          current?.label ?? studioName(clip.key),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: 13.0.chrome(),
                        ),
                      ),
                      const Icon(
                        Icons.expand_more,
                        size: 16,
                        color: ChromeColors.muted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              "Starts ${_seconds(placed.start)}",
              style: 12.0.chrome(color: ChromeColors.muted),
            ),
            TextButton(
              onPressed: () => studio.setClip(
                clip.copyWith(
                  offset: clip.key == StudioClip.fixed
                      ? studio.playhead
                      : Duration.zero,
                ),
              ),
              child: Text(
                clip.key == StudioClip.fixed ? "At playhead" : "Align",
                style: 12.0.chrome(color: const Color(0xFFC4B8FF)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Gain extends StatefulWidget {
  const _Gain({required this.value, required this.onSet, super.key});

  final double value;
  final ValueChanged<double> onSet;

  @override
  State<_Gain> createState() => _GainState();
}

class _GainState extends State<_Gain> {
  double? _drag;

  @override
  Widget build(BuildContext context) {
    final gain = _drag ?? widget.value;
    return Row(
      children: [
        Text("Gain ${gain.toStringAsFixed(1)} dB", style: 13.0.chrome()),
        Expanded(
          child: Slider(
            key: const ValueKey("inspector_gain"),
            value: gain.clamp(-30, 12).toDouble(),
            min: -30,
            max: 12,
            divisions: 84,
            activeColor: const Color(0xFFC4B8FF),
            inactiveColor: ChromeColors.line,
            onChanged: (value) => setState(() => _drag = value),
            onChangeEnd: (value) {
              setState(() => _drag = null);
              widget.onSet(value);
            },
          ),
        ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.kind, this.name);

  final String kind;
  final String name;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(kind, style: 12.0.chrome(color: const Color(0xFFFFBF78))),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: 19.0.chrome(weight: 650),
          ),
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
    final inline = widget.label == "Start" || widget.label == "Offset";
    final label = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(widget.label, style: 12.0.chrome(color: ChromeColors.muted)),
        if (widget.note case final note?)
          Text(" ($note)", style: 12.0.chrome(color: ChromeColors.muted)),
        if (widget.onReset case final reset?) ...[
          const SizedBox(width: 8),
          GestureDetector(
            onTap: reset,
            child: Text(
              widget.note == null ? "Reset" : "use code",
              style: 12.0.chrome(color: const Color(0xFFC4B8FF)),
            ),
          ),
        ],
      ],
    );
    final input = TextField(
      controller: _text,
      textAlign: inline ? TextAlign.end : TextAlign.start,
      style: 13.0.chrome().copyWith(
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      cursorColor: const Color(0xFFC4B8FF),
      onSubmitted: _submit,
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        fillColor: const Color(0xFF2C303A),
        hintText: widget.hint,
        hintStyle: 13.0.chrome(color: ChromeColors.muted),
        errorText: _problem,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(5),
          borderSide: BorderSide.none,
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: inline
          ? Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                label,
                SizedBox(width: 112, child: input),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [label, const SizedBox(height: 4), input],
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

String _title(String word) => "${word[0].toUpperCase()}${word.substring(1)}";

String _seconds(Duration time) =>
    "${(time.inMilliseconds / 1000).toStringAsFixed(2)}s";

String _ms(Duration time) => "${time.inMilliseconds}ms";

/// The talk's own sound a clip plays, or null for a pick.
extension on StudioClip {
  StudioSound? get talkSound => switch (sound) {
    TalkSound(:final sound) => sound,
    _ => null,
  };
}
