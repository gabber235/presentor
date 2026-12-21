part of "studio_browser.dart";

class _SourceEditor extends StatefulWidget {
  const _SourceEditor({
    required this.studio,
    required this.sound,
    required this.onChanged,
    required this.onFocus,
    this.waveHeight = 42,
    super.key,
  });
  final StudioController studio;
  final StudioSound sound;
  final VoidCallback onChanged;
  final VoidCallback onFocus;
  final double waveHeight;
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
    final left = (x - b.start * width / _length).abs();
    final right = (x - b.end * width / _length).abs();
    _edge = widget.studio.sourceRange(widget.sound) == null
        ? null
        : left <= 7 && left <= right
        ? true
        : right <= 7
        ? false
        : null;
    _anchor = switch (_edge) {
      true => b.end,
      false => b.start,
      null => _at(x, width),
    };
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

  @override
  Widget build(BuildContext context) {
    final sound = widget.sound;
    final b = _bounds;
    final marked = widget.studio.sourceRange(sound) != null || _draft != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: const Color(0xFF101318),
        borderRadius: BorderRadius.circular(5),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(7, 6, 7, 2),
          child: Column(
            children: [
              LayoutBuilder(
                builder: (context, size) {
                  final width = size.maxWidth;
                  final left = width * b.start / _length;
                  final right = width * b.end / _length;
                  return MouseRegion(
                    cursor: SystemMouseCursors.precise,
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
                                      color: const Color(0x25C4B8FF),
                                      border: Border.all(color: _iris),
                                    ),
                                  ),
                                ),
                                for (final x in [left, right])
                                  Positioned(
                                    left: (x - 2).clamp(0.0, width - 4),
                                    width: 4,
                                    top: 11,
                                    bottom: 11,
                                    child: const ColoredBox(color: _iris),
                                  ),
                              ],
                              if (_cursor case final cursor?)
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
              Row(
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
                  else if (widget.waveHeight == 42)
                    Tooltip(
                      message: "Clear source marks (Alt I)",
                      child: _IconAction(
                        icon: Icons.restart_alt_rounded,
                        color: marked ? _iris : _line,
                        size: 16,
                        onTap: marked ? clear : null,
                      ),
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
                child: Align(
                  alignment: widget.wide && !widget.start
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      "$label  $value",
                      style: (widget.wide ? 14.0 : 11.0).chrome(color: _soft),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
