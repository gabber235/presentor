part of "studio_browser.dart";

/// How a source editor stands below the list: folded to its name or open.
typedef _Dock = ({bool folded, VoidCallback onFold});

class _SourceEditor extends StatefulWidget {
  const _SourceEditor({
    required this.studio,
    required this.sound,
    required this.onChanged,
    required this.onFocus,
    this.waveHeight = 42,
    this.dock,
    super.key,
  });
  final StudioController studio;
  final StudioSound sound;
  final VoidCallback onChanged;
  final VoidCallback onFocus;
  final double waveHeight;

  /// Where it stands away from the sound's row and names the sound itself,
  /// or null under that row.
  final _Dock? dock;
  @override
  State<_SourceEditor> createState() => _SourceEditorState();
}

class _SourceEditorState extends State<_SourceEditor> {
  late Future<List<double>?> _peaks = widget.studio.sourcePeaks(widget.sound);
  int? _cursor;
  int? _anchor;
  bool? _edge;
  ({int start, int end})? _draft;
  int get _length => widget.sound.length.inMilliseconds;
  ({int start, int end}) get _bounds {
    final marks = widget.studio.sourceRange(widget.sound);
    return _draft ??
        (
          start: marks?.start.inMilliseconds ?? 0,
          end: marks?.end.inMilliseconds ?? _length,
        );
  }

  @override
  void didUpdateWidget(_SourceEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.sound.hash != oldWidget.sound.hash ||
        widget.studio != oldWidget.studio) {
      _peaks = widget.studio.sourcePeaks(widget.sound);
      _anchor = null;
      _cursor = null;
      _draft = null;
    }
  }

  void _save(int start, int end) {
    widget.studio.markSource(widget.sound, start.ms, end.ms);
    widget.onChanged();
  }

  void clear() {
    cancelDrag();
    widget.studio.clearSourceRange(widget.sound);
    widget.onChanged();
  }

  bool cancelDrag() {
    if (_anchor == null) return false;
    setState(() {
      _draft = null;
      _anchor = null;
    });
    return true;
  }

  void mark({required bool start}) {
    final at = _cursor;
    if (at == null || _anchor != null) return;
    final b = _bounds;
    if (start && at < _length) {
      _save(at, at < b.end ? b.end : _length);
    } else if (!start && at > 0) {
      _save(at > b.start ? b.start : 0, at);
    }
  }

  void _begin(double x, double width) {
    widget.onFocus();
    final b = _bounds;
    _edge = _edgeAt(x, width);
    _anchor = switch (_edge) {
      true => b.end,
      false => b.start,
      null => _at(x, width),
    };
  }

  /// Whether [x] is on the handle of the start (true) or the end (false), or
  /// null for neither.
  bool? _edgeAt(double x, double width) {
    final b = _bounds;
    final left = x - b.start * width / _length;
    final right = b.end * width / _length - x;
    if (left >= -7 && left <= 11 && left.abs() <= right.abs()) return true;
    if (right >= -7 && right <= 11) return false;
    return null;
  }

  int _at(double x, double width) =>
      (x / width * _length).round().clamp(0, _length);

  void _drag(int at) {
    final anchor = _anchor;
    if (anchor == null) return;
    setState(() {
      _cursor = at;
      _draft = switch (_edge) {
        true => (start: at.clamp(0, anchor - 1), end: anchor),
        false => (start: anchor, end: at.clamp(anchor + 1, _length)),
        null when at < anchor => (start: at, end: anchor),
        null when at > anchor => (start: anchor, end: at),
        _ => null,
      };
    });
  }

  void _end() {
    final draft = _draft;
    if (!cancelDrag() || draft == null) return;
    _save(draft.start, draft.end);
  }

  static const _heard = 8000;

  Widget _reset() => Tooltip(
    message: "Clear source marks (Alt I)",
    child: _IconAction(
      icon: Icons.close_rounded,
      color: _iris,
      size: 15,
      onTap: clear,
    ),
  );

  Widget _header(_Dock dock, ({int start, int end}) b, {required bool marked}) {
    final playing = widget.studio.auditioning?.hash == widget.sound.hash;
    final whole = widget.sound.length.listLabel;
    final small = 12.0.chrome(weight: 450, color: _soft);
    return Row(
      children: [
        SoundPlayButton(
          key: const ValueKey("browser:editor:play"),
          title: audioTitle(widget.sound.name),
          playback: playing ? SoundPlayback.sounding : SoundPlayback.silent,
          selected: true,
          onTap: () => widget.studio.audition(widget.sound),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SoundTitle(audioTitle(widget.sound.name)),
              const SizedBox(height: 2),
              Text(
                marked
                    ? "${(b.end - b.start).ms.listLabel} selected of $whole"
                    : whole,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: marked ? small.copyWith(color: _iris) : small,
              ),
            ],
          ),
        ),
        if (marked)
          Tooltip(
            message: "Clear source marks (Alt I)",
            child: InkWell(
              borderRadius: BorderRadius.circular(6),
              canRequestFocus: false,
              onTap: clear,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
                child: Text("Reset", style: 12.0.chrome()),
              ),
            ),
          ),
        Semantics(
          button: true,
          expanded: !dock.folded,
          label: "Trim",
          child: _IconAction(
            key: const ValueKey("browser:editor:fold"),
            icon: dock.folded
                ? Icons.expand_less_rounded
                : Icons.expand_more_rounded,
            color: _soft,
            size: 18,
            onTap: dock.onFold,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final sound = widget.sound;
    final b = _bounds;
    final marked = widget.studio.sourceRange(sound) != null || _draft != null;
    return Padding(
      padding: EdgeInsets.zero,
      child: Material(
        color: const Color(0xFF14161D),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            children: [
              if (widget.dock case final dock?)
                _header(dock, b, marked: marked),
              if (!(widget.dock?.folded ?? false)) ...[
                if (widget.dock != null) const SizedBox(height: 8),
                LayoutBuilder(
                  builder: (context, size) {
                    final width = size.maxWidth;
                    final left = width * b.start / _length;
                    final right = width * b.end / _length;
                    final grip = ((right - left) / 2).clamp(1.0, 10.0);
                    return MouseRegion(
                      cursor: switch (_cursor) {
                        final at?
                            when _edgeAt(at * width / _length, width) != null =>
                          SystemMouseCursors.resizeLeftRight,
                        _ => SystemMouseCursors.precise,
                      },
                      onHover: (e) => setState(
                        () => _cursor = _at(e.localPosition.dx, width),
                      ),
                      child: Tooltip(
                        message:
                            "Drag to select · I / O to mark · Click to listen",
                        triggerMode: TooltipTriggerMode.manual,
                        waitDuration: 800.ms,
                        child: GestureDetector(
                          key: ValueKey("browser:wave:${sound.hash}"),
                          behavior: HitTestBehavior.opaque,
                          dragStartBehavior: DragStartBehavior.down,
                          onHorizontalDragStart: (d) =>
                              _begin(d.localPosition.dx, width),
                          onHorizontalDragUpdate: (d) =>
                              _drag(_at(d.localPosition.dx, width)),
                          onHorizontalDragEnd: (_) => _end(),
                          onHorizontalDragCancel: cancelDrag,
                          onTapUp: (d) {
                            widget.onFocus();
                            setState(
                              () => _cursor = _at(d.localPosition.dx, width),
                            );
                            widget.studio.audition(sound);
                          },
                          child: SizedBox(
                            height: widget.waveHeight,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                FutureBuilder(
                                  future: _peaks,
                                  builder: (context, snapshot) {
                                    final data = snapshot.data;
                                    if (data == null || data.isEmpty) {
                                      return const Center(
                                        child: Divider(color: _line),
                                      );
                                    }
                                    return CustomPaint(
                                      painter: StudioWavePainter(
                                        color: _iris,
                                        peaks: data,
                                        from: 0,
                                        to: 1,
                                      ),
                                    );
                                  },
                                ),
                                if (marked) ...[
                                  Positioned(
                                    left: 0,
                                    width: left,
                                    top: 0,
                                    bottom: 0,
                                    child: ColoredBox(
                                      color: widget.waveHeight > 42
                                          ? const Color(0x62101318)
                                          : const Color(0xAA101318),
                                    ),
                                  ),
                                  Positioned(
                                    left: right,
                                    right: 0,
                                    top: 0,
                                    bottom: 0,
                                    child: ColoredBox(
                                      color: widget.waveHeight > 42
                                          ? const Color(0x62101318)
                                          : const Color(0xAA101318),
                                    ),
                                  ),
                                  Positioned(
                                    left: left,
                                    width: right - left,
                                    top: 0,
                                    bottom: 0,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: const Color(0x30C4B8FF),
                                      ),
                                    ),
                                  ),
                                ],
                                for (final start in [true, false])
                                  Positioned(
                                    left: start ? left : right - grip,
                                    width: grip,
                                    top: 0,
                                    bottom: 0,
                                    child: _Grip(start: start, on: marked),
                                  ),
                                if (widget.studio.auditioning?.hash ==
                                    sound.hash)
                                  _Playhead(
                                    key: ValueKey((b.start, b.end)),
                                    from: b.start / _length,
                                    to: min(b.start + _heard, b.end) / _length,
                                    plays: min(b.end - b.start, _heard).ms,
                                  )
                                else if (_cursor case final cursor?)
                                  Positioned(
                                    left: cursor * width / _length,
                                    top: 0,
                                    bottom: 0,
                                    width: 1,
                                    child: const ColoredBox(
                                      color: ChromeColors.text,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                if (widget.waveHeight == 42)
                  SizedBox(
                    height: 15,
                    width: double.infinity,
                    child: CustomPaint(painter: _RulerPainter(_length)),
                  ),
                const SizedBox(height: 8),
                Row(
                  spacing: 8,
                  children: [
                    for (final start in [true, false]) ...[
                      if (!start && widget.waveHeight > 42)
                        Text(
                          (b.end - b.start).ms.browserLabel,
                          style: 13.0.chrome(color: _iris, weight: 600),
                        ),
                      Expanded(
                        child: _SourceTime(
                          key: ValueKey("${sound.hash}:$start"),
                          wide: widget.waveHeight > 42,
                          start: start,
                          value: start ? b.start : b.end,
                          onSet: (ms) {
                            if (ms < 0 ||
                                ms > _length ||
                                (start ? ms >= b.end : ms <= b.start)) {
                              return false;
                            }
                            _save(start ? ms : b.start, start ? b.end : ms);
                            return true;
                          },
                          onExit: widget.onFocus,
                        ),
                      ),
                    ],
                    if (widget.waveHeight > 42 && marked)
                      Padding(
                        padding: const EdgeInsets.only(left: 12),
                        child: Tooltip(
                          message: "Clear source marks (Alt I)",
                          child: InkWell(
                            onTap: clear,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 5,
                              ),
                              child: Text(
                                "Reset",
                                style: 12.0.chrome(color: _iris),
                              ),
                            ),
                          ),
                        ),
                      )
                    else if (widget.waveHeight == 42 &&
                        marked &&
                        widget.dock == null)
                      _reset(),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The seconds of a source below its waveform, a mark at each round step.
class _RulerPainter extends CustomPainter {
  const _RulerPainter(this.length);

  /// How long the source is, in milliseconds.
  final int length;

  static const _steps = [
    50, 100, 200, 500, 1000, 2000, 5000, 10000, 15000, 30000, 60000, //
    120000, 300000, 600000,
  ];

  static String _label(int ms) => switch (ms) {
    0 => "0s",
    >= 60000 => ms.ms.browserLabel,
    _ =>
      "${(ms / 1000).toStringAsFixed(2).replaceFirst(RegExp(r"\.?0+$"), "")}s",
  };

  @override
  void paint(Canvas canvas, Size size) {
    final step = _steps.firstWhere(
      (step) => step * size.width / length >= 44,
      orElse: () => length,
    );
    final line = Paint()..color = const Color(0xFF4A4F5D);
    for (var at = 0; at <= length; at += step) {
      final x = at * size.width / length;
      canvas.drawRect(Rect.fromLTWH(x.clamp(0, size.width - 1), 2, 1, 3), line);
      final label = TextPainter(
        text: TextSpan(
          text: _label(at),
          style: 10.0.chrome(weight: 450, color: const Color(0xFF8B93A5)),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final left = at == 0 ? 0.0 : x - label.width / 2;
      if (left + label.width <= size.width) {
        label.paint(canvas, Offset(left, 5));
      }
      label.dispose();
    }
  }

  @override
  bool shouldRepaint(_RulerPainter old) => old.length != length;
}

/// The line that crosses the waveform from [from] to [to] while it plays.
class _Playhead extends StatelessWidget {
  const _Playhead({
    required this.from,
    required this.to,
    required this.plays,
    super.key,
  });

  final double from;
  final double to;
  final Duration plays;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: from, end: to),
    duration: plays,
    builder: (context, at, _) => Align(
      alignment: Alignment(at * 2 - 1, 0),
      child: const SizedBox(
        width: 2,
        height: double.infinity,
        child: ColoredBox(color: ChromeColors.text),
      ),
    ),
  );
}

class _Grip extends StatelessWidget {
  const _Grip({required this.start, required this.on});

  final bool start;
  final bool on;

  @override
  Widget build(BuildContext context) {
    const round = Radius.circular(5);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: on ? _iris : const Color(0xFF6A6590),
        borderRadius: BorderRadius.horizontal(
          left: start ? round : Radius.zero,
          right: start ? Radius.zero : round,
        ),
      ),
      child: const Center(
        child: SizedBox(
          width: 2,
          height: 14,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: _panel,
              borderRadius: BorderRadius.all(Radius.circular(1)),
            ),
          ),
        ),
      ),
    );
  }
}

class _SourceTime extends StatefulWidget {
  const _SourceTime({
    required this.wide,
    required this.start,
    required this.value,
    required this.onSet,
    required this.onExit,
    super.key,
  });
  final bool wide;
  final bool start;
  final int value;
  final bool Function(int ms) onSet;
  final VoidCallback onExit;
  @override
  State<_SourceTime> createState() => _SourceTimeState();
}

class _SourceTimeState extends State<_SourceTime> {
  bool _edit = false;
  bool _invalid = false;
  void _finish() {
    setState(() {
      _edit = false;
      _invalid = false;
    });
    widget.onExit();
  }

  void _submit(String raw) {
    try {
      final text = raw.trim();
      final time = StudioValue.duration.parse(
        RegExp(r"^\d+(?:\.\d+)?$").hasMatch(text)
            ? "${text}s"
            : studioTimeInput(text),
      );
      if (time is Duration && widget.onSet(time.inMilliseconds)) {
        return _finish();
      }
    } on FormatException {
      setState(() => _invalid = true);
      return;
    }
    setState(() => _invalid = true);
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.start ? "In" : "Out";
    final value = studioTime(widget.value.ms);
    return SizedBox(
      height: 30,
      child: _edit
          ? CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.escape): _finish,
              },
              child: TextFormField(
                autofocus: true,
                initialValue: value,
                style: 12.0.chrome(),
                onEditingComplete: () {},
                onFieldSubmitted: _submit,
                onTapOutside: (_) => _finish(),
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 6),
                  focusedBorder: UnderlineInputBorder(
                    borderSide: BorderSide(
                      color: _invalid ? ChromeColors.ink : _iris,
                    ),
                  ),
                ),
              ),
            )
          : Tooltip(
              message: "Edit source $label",
              child: InkWell(
                canRequestFocus: false,
                onTap: () => setState(() => _edit = true),
                borderRadius: BorderRadius.circular(6),
                child: Ink(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: _field,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    children: [
                      Text(label, style: 12.0.chrome(color: _soft)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text(
                            value,
                            style: (widget.wide ? 14.0 : 12.0).chrome(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
