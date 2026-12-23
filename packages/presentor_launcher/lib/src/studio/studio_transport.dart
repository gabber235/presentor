part of "studio_timeline_view.dart";

class _Magnet extends CustomPainter {
  const _Magnet(this.active);
  final bool active;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = active ? const Color(0xFFC4B8FF) : ChromeColors.text
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      Path()
        ..moveTo(3, 3)
        ..lineTo(7, 3)
        ..lineTo(7, 10)
        ..arcToPoint(
          const Offset(11, 10),
          radius: const Radius.circular(2),
          clockwise: false,
        )
        ..lineTo(11, 3)
        ..lineTo(15, 3)
        ..lineTo(15, 10)
        ..arcToPoint(const Offset(3, 10), radius: const Radius.circular(6))
        ..close()
        ..moveTo(3, 6)
        ..lineTo(7, 6)
        ..moveTo(11, 6)
        ..lineTo(15, 6),
      paint,
    );
  }

  @override
  bool shouldRepaint(_Magnet oldDelegate) => oldDelegate.active != active;
}

class _Transport extends StatelessWidget {
  const _Transport({
    required this.studio,
    required this.clockFocus,
    required this.onFit,
    required this.onZoom,
    required this.onRange,
    required this.zoomed,
    required this.visible,
  });
  final StudioController studio;
  final FocusNode clockFocus;
  final VoidCallback onFit;
  final ValueChanged<double> onZoom;
  final VoidCallback onRange;
  final bool zoomed;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    final source = studio.waveform;
    final range = studio.waveform == null ? studio.range : null;
    return Material(
      color: const Color(0xFF191C23),
      child: SizedBox(
        height: 46,
        child: LayoutBuilder(
          builder: (context, size) {
            final compact = size.maxWidth < 760;
            final rangeChip = range != null && size.maxWidth >= 1000;
            Widget action(
              String label,
              IconData? icon,
              VoidCallback? run, {
              bool on = false,
            }) {
              return Tooltip(
                message: label,
                child: InkWell(
                  onTap: run,
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    height: 32,
                    padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 8),
                    decoration: BoxDecoration(
                      color: on ? const Color(0xFF464260) : null,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (icon == null)
                          CustomPaint(
                            size: const Size.square(18),
                            painter: _Magnet(on),
                          )
                        else
                          Icon(
                            icon,
                            size: 18,
                            color: run == null
                                ? ChromeColors.line
                                : ChromeColors.text,
                          ),
                      ],
                    ),
                  ),
                ),
              );
            }

            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: _ClockReadout(
                            studio: studio,
                            focus: clockFocus,
                            compact: compact,
                          ),
                        ),
                        if (rangeChip)
                          Container(
                            margin: const EdgeInsets.only(left: 16),
                            padding: const EdgeInsets.only(left: 10),
                            decoration: BoxDecoration(
                              color: const Color(0xFF353149),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  "${studioTime(range.start)}  →  ${studioTime(range.end)}",
                                  style: 12.0.chrome(
                                    color: const Color(0xFFDDD8FF),
                                  ),
                                ),
                                action(
                                  "Clear range",
                                  Icons.close_rounded,
                                  studio.clearRange,
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  action(
                    source == null ? "Previous stage" : "Go to clip start",
                    Icons.skip_previous_rounded,
                    source != null
                        ? () => studio.seek(source.start, sound: false)
                        : () => studio.jumpStage(forward: false),
                  ),
                  action(
                    "Previous frame",
                    Icons.chevron_left_rounded,
                    () => studio.stepFrame(-1),
                  ),
                  Tooltip(
                    message: studio.listening
                        ? "Stop preview"
                        : studio.playing
                        ? "Pause"
                        : "Play",
                    child: Material(
                      color: const Color(0xFFB9AFFF),
                      shape: const CircleBorder(),
                      child: InkWell(
                        key: const ValueKey("studio_play"),
                        customBorder: const CircleBorder(),
                        onTap: studio.listening
                            ? studio.stopPreview
                            : studio.togglePlay,
                        child: SizedBox.square(
                          dimension: 34,
                          child: studio.preparingAudio
                              ? const Padding(
                                  padding: EdgeInsets.all(8),
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Color(0xFF14171D),
                                  ),
                                )
                              : Icon(
                                  studio.listening
                                      ? Icons.stop_rounded
                                      : studio.playing
                                      ? Icons.pause_rounded
                                      : Icons.play_arrow_rounded,
                                  color: const Color(0xFF14171D),
                                  size: 22,
                                ),
                        ),
                      ),
                    ),
                  ),
                  action(
                    "Next frame",
                    Icons.chevron_right_rounded,
                    () => studio.stepFrame(1),
                  ),
                  action(
                    source == null ? "Next stage" : "Go to clip end",
                    Icons.skip_next_rounded,
                    source != null
                        ? () => studio.seek(source.end, sound: false)
                        : () => studio.jumpStage(forward: true),
                  ),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (range != null && !rangeChip)
                          action(
                            "Clear range",
                            Icons.close_rounded,
                            studio.clearRange,
                          ),
                        if (studio.waveform == null)
                          action(
                            range == null
                                ? "Right drag on the timeline to select a part"
                                : "Loop range",
                            Icons.repeat_rounded,
                            range == null ? null : studio.toggleLoop,
                            on: studio.looping && studio.waveform == null,
                          ),
                        if (visible && studio.waveform == null)
                          action(
                            "Snap (N)",
                            null,
                            studio.toggleSnap,
                            on: studio.snapping,
                          ),
                        if (visible || source != null) ...[
                          if (!compact)
                            const SizedBox(
                              height: 18,
                              child: VerticalDivider(
                                width: 20,
                                color: ChromeColors.line,
                              ),
                            ),
                          if (range != null && !zoomed)
                            action(
                              "Zoom to range",
                              Icons.zoom_in_rounded,
                              onRange,
                            ),
                          if (!compact)
                            action(
                              source == null
                                  ? "Zoom out"
                                  : "Zoom out of source",
                              Icons.remove_rounded,
                              () => onZoom(.5),
                            ),
                          action(
                            source == null ? "Fit talk" : "Fit source",
                            Icons.fit_screen_rounded,
                            onFit,
                          ),
                          if (!compact)
                            action(
                              source == null ? "Zoom in" : "Zoom into source",
                              Icons.add_rounded,
                              () => onZoom(2),
                            ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ClockReadout extends StatefulWidget {
  const _ClockReadout({
    required this.studio,
    required this.focus,
    required this.compact,
  });
  final StudioController studio;
  final FocusNode focus;
  final bool compact;
  @override
  State<_ClockReadout> createState() => _ClockReadoutState();
}

class _ClockReadoutState extends State<_ClockReadout> {
  final _text = TextEditingController();
  bool _editing = false;
  bool _invalid = false;
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Duration get _clock {
    final studio = widget.studio;
    final p = studio.waveform;
    return p == null ? studio.playhead : p.sourceAt(studio.playhead);
  }

  void _focus(bool active) {
    if (!mounted || active == _editing) return;
    if (active) {
      if (widget.studio.playing) widget.studio.togglePlay();
      final value = studioTime(_clock);
      _text.value = TextEditingValue(
        text: value,
        selection: TextSelection(baseOffset: 0, extentOffset: value.length),
      );
    }
    setState(() {
      _editing = active;
      _invalid = false;
    });
  }

  void _finish() => Focus.of(context, createDependency: false).requestFocus();

  void _submit(String raw) {
    try {
      final text = raw.trim();
      final value = RegExp(r"^\d+(?:\.\d+)?$").hasMatch(text)
          ? "${text}s"
          : studioTimeInput(text);
      final time = StudioValue.duration.parse(value);
      final p = widget.studio.waveform;
      final start = p?.part.start ?? Duration.zero;
      final end = p == null
          ? widget.studio.timeline.length
          : p.loops
          ? p.part.end
          : p.sourceAt(p.end);
      if (time is! Duration || time < start || time > end) {
        throw const FormatException();
      }
      widget.studio.seek(p == null ? time : p.timeAt(time), sound: false);
      _finish();
    } on FormatException {
      setState(() => _invalid = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final studio = widget.studio;
    final range = studio.waveform == null ? studio.range : null;
    return Focus(
      focusNode: widget.focus,
      onFocusChange: _focus,
      child: _editing
          ? Align(
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: 120,
                child: CallbackShortcuts(
                  bindings: {
                    const SingleActivator(LogicalKeyboardKey.escape): _finish,
                  },
                  child: TextField(
                    key: const ValueKey("seek_time"),
                    autofocus: true,
                    controller: _text,
                    onEditingComplete: () {},
                    onSubmitted: _submit,
                    onTapOutside: (_) => _finish(),
                    onChanged: (_) {
                      if (_invalid) setState(() => _invalid = false);
                    },
                    style: 14.0
                        .chrome(weight: 600)
                        .copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                    decoration: InputDecoration(
                      isDense: true,
                      filled: true,
                      fillColor: const Color(0xFF2C303A),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 7,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(5),
                        borderSide: BorderSide(
                          color: _invalid
                              ? const Color(0xFFFF906B)
                              : const Color(0xFFB9AFFF),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            )
          : Tooltip(
              message: "Go to time (G) · mm:ss.sss or seconds",
              child: InkWell(
                onTap: widget.focus.requestFocus,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      studio.waveform != null
                          ? "Source  ${studioTime(_clock)}"
                          : "${studioTime(_clock)}${widget.compact ? "" : " / ${studioTime(studio.timeline.length)}"}",
                      key: const ValueKey("studio_time"),
                      style: 14.0
                          .chrome(weight: 600)
                          .copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (range != null &&
                        !widget.compact &&
                        MediaQuery.sizeOf(context).width < 1000)
                      Text(
                        "${studioTime(range.start)} to ${studioTime(range.end)}",
                        style: 11.0.chrome(color: const Color(0xFFCBC4FF)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
            ),
    );
  }
}
