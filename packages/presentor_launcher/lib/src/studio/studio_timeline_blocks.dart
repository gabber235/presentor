part of "studio_timeline_view.dart";

/// A block on a track at [left], [width] wide, that drags: by its right
/// edge, or when it [moves] by its body, previewing [edit] until release; a
/// secondary tap opens its menu ([onMenu]) where it has one.
class _TimedBlock extends StatefulWidget {
  const _TimedBlock({
    required this.left,
    required this.width,
    required this.item,
    required this.studio,
    required this.edit,
    required this.builder,
    this.onTap,
    this.onMenu,
    this.moves = false,
    this.placed,
    this.onDrop,
    this.onCross,
    this.scroll,
    this.onEdge,
    this.top = 0,
    this.bottom = 0,
    this.trim,
    super.key,
  });

  final double left;
  final double width;
  final bool moves;
  final double top;
  final double bottom;
  final PlacedClip? placed;
  final void Function(Offset?, bool)? onDrop;
  final bool Function(Offset?, double, bool)? onCross;
  final double Function()? scroll;
  final void Function(Offset?, [Offset, VoidCallback?])? onEdge;
  final RowEdit Function(ClipField, double)? trim;
  final StudioItem item;
  final VoidCallback? onTap;
  final ValueChanged<Offset>? onMenu;
  final StudioController studio;
  final RowEdit Function(double dx) edit;
  final Widget Function(double width) builder;

  @override
  State<_TimedBlock> createState() => _TimedBlockState();
}

class _TimedBlockState extends State<_TimedBlock> {
  double _drag = 0;
  RowEdit Function(double)? _edit;
  bool Function(Offset?, double, bool)? _crossAtStart;

  Duration? _lastTap;
  late Offset _tapPosition;
  Duration _down = Duration.zero;
  Offset? _startAt;
  Offset _pointerAt = Offset.zero;
  double _scrollAt = 0;
  bool _linking = false;
  bool _trimming = false;
  void _start(DragStartDetails details, [ClipField? edge]) {
    widget.studio.cancelGesture = _cancel;
    _lastTap = null;
    _startAt = details.globalPosition;
    _pointerAt = details.globalPosition;
    _scrollAt = widget.scroll?.call() ?? 0;
    _trimming = edge != null;
    _crossAtStart = widget.onCross;
    final trim = widget.trim;
    _edit = edge == null ? widget.edit : (dx) => trim!(edge, dx);
    _drag = 0;
    if (widget.placed case final p?) {
      widget.studio.selectPlacement(p);
    } else {
      widget.studio.select(widget.item);
    }
  }

  int? _frame;

  void _update(DragUpdateDetails details) {
    if (_startAt == null) return;
    _pointerAt = details.globalPosition;
    final by = _pointerAt - _startAt!;
    if (!_trimming &&
        widget.onDrop != null &&
        HardwareKeyboard.instance.isShiftPressed) {
      _crossAtStart?.call(null, 0, false);
      widget.onEdge?.call(_pointerAt, by, _scrolled);
      _linking = true;
      _unschedule();
      widget.studio.preview(null);
      widget.onDrop!(details.globalPosition, false);
      return;
    }
    if (_linking) {
      _linking = false;
      widget.onDrop?.call(null, false);
    }
    if (!_trimming &&
        (_crossAtStart?.call(_pointerAt, _moved, false) ?? false)) {
      widget.onEdge?.call(_pointerAt, by, _scrolled);
      _unschedule();
      widget.studio.preview(null);
      return;
    }
    _drag = _moved;
    widget.onEdge?.call(_pointerAt, by, _scrolled);
    _frame ??= SchedulerBinding.instance.scheduleFrameCallback((_) {
      _frame = null;
      _preview();
    });
  }

  double get _moved =>
      _pointerAt.dx - _startAt!.dx + (widget.scroll?.call() ?? 0) - _scrollAt;

  void _scrolled() {
    if (_startAt == null || _edit == null) return;
    if (_linking) {
      widget.onDrop?.call(_pointerAt, false);
      return;
    }
    if (!_trimming &&
        (_crossAtStart?.call(_pointerAt, _moved, false) ?? false)) {
      return;
    }
    _drag = _moved;
    _unschedule();
    _preview();
  }

  void _preview() => widget.studio.preview(_drag == 0 ? null : _edit!(_drag));

  void _end(DragEndDetails details) {
    widget.onEdge?.call(null);
    if (_edit == null) return;
    widget.studio.cancelGesture = null;
    if (_linking) {
      _linking = false;
      _edit = null;
      widget.onDrop!(null, true);
      return;
    }
    if (!_trimming && (_crossAtStart?.call(null, 0, true) ?? false)) {
      _edit = null;
      return;
    }
    if (_frame != null) {
      _unschedule();
      _preview();
    }
    _edit = null;
    widget.studio.commitPreview();
  }

  void _unschedule() {
    if (_frame case final id?) {
      SchedulerBinding.instance.cancelFrameCallbackWithId(id);
    }
    _frame = null;
  }

  void _cancel() {
    _startAt = null;
    widget.studio.cancelGesture = null;
    widget.onEdge?.call(null);
    _crossAtStart?.call(null, 0, false);
    if (_linking) {
      _linking = false;
      widget.onDrop?.call(null, false);
    }
    if (_edit == null) return;
    _edit = null;
    _unschedule();
    widget.studio.preview(null);
  }

  @override
  void dispose() {
    if (widget.studio.cancelGesture == _cancel) {
      widget.onEdge?.call(null);
      final studio = widget.studio..cancelGesture = null;
      if (studio.previewing) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (studio.cancelGesture == null) studio.preview(null);
        });
      }
    }
    _unschedule();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: widget.left,
      width: widget.width,
      top: widget.top,
      bottom: widget.bottom,
      child: Listener(
        onPointerDown: (event) => _down = event.timeStamp,
        onPointerCancel: (_) => _cancel(),
        child: GestureDetector(
          supportedDevices: _dragDevices,
          dragStartBehavior: DragStartBehavior.down,
          onTapUp: (details) {
            if (widget.placed case final p?) {
              widget.studio.selectPlacement(p);
              final now = _down;
              if (widget.trim != null &&
                  _lastTap != null &&
                  now - _lastTap! <= kDoubleTapTimeout &&
                  (details.globalPosition - _tapPosition).distance <
                      kDoubleTapSlop) {
                _lastTap = null;
                final fraction = (details.localPosition.dx / widget.width)
                    .clamp(0.0, 1.0);
                widget.studio.openWaveform(
                  at: p.start + (p.end - p.start) * fraction,
                );
              } else {
                _lastTap = now;
                _tapPosition = details.globalPosition;
              }
            } else {
              widget.studio.select(widget.item);
            }
            widget.onTap?.call();
          },
          onSecondaryTapUp: widget.onMenu == null
              ? null
              : (details) => widget.onMenu!(details.globalPosition),
          onPanStart: widget.moves ? _start : null,
          onPanCancel: widget.moves ? _cancel : null,
          onPanUpdate: widget.moves ? _update : null,
          onPanEnd: widget.moves ? _end : null,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: Opacity(
                  opacity: (widget.placed?.clip.muted ?? false) ? .38 : 1,
                  child: widget.builder(widget.width),
                ),
              ),
              if (widget.placed?.clip.muted ?? false)
                const Positioned.fill(
                  child: IgnorePointer(
                    child: Center(
                      child: ColoredBox(
                        color: Color(0xB0C7CCD8),
                        child: SizedBox(height: 1, width: double.infinity),
                      ),
                    ),
                  ),
                ),
              if (widget.trim != null &&
                  widget.width >= 38 &&
                  widget.studio.selected == widget.item)
                for (final edge in [ClipField.cutIn, ClipField.cutOut])
                  Positioned(
                    left: edge == ClipField.cutIn ? 0 : null,
                    right: edge == ClipField.cutOut ? 0 : null,
                    top: 0,
                    bottom: 0,
                    width: 9,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.resizeLeftRight,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        dragStartBehavior: DragStartBehavior.down,
                        supportedDevices: _dragDevices,
                        onHorizontalDragStart: (d) => _start(d, edge),
                        onHorizontalDragUpdate: _update,
                        onHorizontalDragEnd: _end,
                        onHorizontalDragCancel: _cancel,
                        child: const Center(
                          child: ColoredBox(
                            color: Color(0xCCFFFFFF),
                            child: SizedBox(width: 2, height: 14),
                          ),
                        ),
                      ),
                    ),
                  ),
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
                      supportedDevices: _dragDevices,
                      dragStartBehavior: DragStartBehavior.down,
                      onHorizontalDragStart: _start,
                      onHorizontalDragCancel: _cancel,
                      onHorizontalDragUpdate: _update,
                      onHorizontalDragEnd: _end,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StageBody extends StatelessWidget {
  const _StageBody({
    required this.name,
    required this.solid,
    required this.fromStudio,
    required this.selected,
  });

  final String name;
  final double solid;
  final bool fromStudio;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    const color = Color(0xFF9488DE);
    return Container(
      margin: const EdgeInsets.only(right: 1),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: selected ? ChromeColors.text : color,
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
                overflow: TextOverflow.ellipsis,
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
      Paint()..color = color.withValues(alpha: 0.45),
    );
    final hold = Rect.fromLTWH(solid, 0, size.width - solid, size.height);
    canvas
      ..drawRect(hold, Paint()..color = color.withValues(alpha: 0.25))
      ..save()
      ..clipRect(hold);
    final line = Paint()
      ..color = color.withValues(alpha: 0.28)
      ..strokeWidth = 1.5;
    final visible = canvas.getLocalClipBounds().intersect(hold);
    final first =
        solid - size.height + ((visible.left - solid) / 8).floor() * 8;
    for (var x = first; x < visible.right; x += 8) {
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
        overflow: TextOverflow.ellipsis,
        style: 11.0.chrome(weight: 550),
      ),
    );
  }
}

class _AudioLabel extends StatelessWidget {
  const _AudioLabel({
    required this.name,
    required this.inset,
    required this.alignment,
  });

  final String name;
  final double inset;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(left: inset + 5, right: 5, top: 1),
    child: Align(
      alignment: alignment,
      child: Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: 11.0
            .chrome(weight: 550)
            .copyWith(backgroundColor: const Color(0xB8141921)),
      ),
    ),
  );
}

class _VoiceBody extends StatelessWidget {
  const _VoiceBody({
    required this.clip,
    required this.sound,
    required this.peaks,
    required this.selected,
    required this.inset,
  });

  final StudioClip clip;
  final StudioSound sound;
  final Future<List<double>?> peaks;
  final bool selected;
  final double inset;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFF1E8C6E).withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: selected ? ChromeColors.text : const Color(0xFF2FBF95),
          width: selected ? 2 : 1,
        ),
      ),
      child: _Waveform(
        clip: clip,
        sound: sound,
        peaks: peaks,
        color: const Color(0xFF61D8BE),
        child: _AudioLabel(
          name: sound.name,
          inset: inset,
          alignment: Alignment.topLeft,
        ),
      ),
    );
  }
}

class _Waveform extends StatelessWidget {
  const _Waveform({
    required this.clip,
    required this.sound,
    required this.peaks,
    required this.color,
    required this.child,
  });
  final StudioClip clip;
  final StudioSound sound;
  final Future<List<double>?> peaks;
  final Color color;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final length = max(1, sound.length.inMicroseconds);
    return FutureBuilder(
      future: peaks,
      builder: (context, snapshot) => CustomPaint(
        painter: _WavePainter(
          peaks: snapshot.data ?? const [],
          color: color,
          from: clip.fromIn(sound).inMicroseconds / length,
          to: clip.toIn(sound).inMicroseconds / length,
        ),
        child: child,
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  const _WavePainter({
    required this.color,
    required this.peaks,
    required this.from,
    required this.to,
  });

  final Color color;
  final List<double> peaks;
  final double from;
  final double to;

  @override
  void paint(Canvas canvas, Size size) {
    if (peaks.isEmpty || to <= from) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    final middle = size.height / 2;
    final visible = canvas.getLocalClipBounds().intersect(Offset.zero & size);
    for (var x = (visible.left / 2).floor() * 2.0; x < visible.right; x += 2) {
      final at = from + (to - from) * x / size.width;
      final first = (at * peaks.length).floor().clamp(0, peaks.length - 1);
      final end = min(
        peaks.length,
        ((at + (to - from) * 2 / size.width) * peaks.length).ceil(),
      );
      var peak = peaks[first];
      for (var i = first + 1; i < end; i++) {
        peak = max(peak, peaks[i]);
      }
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
      oldDelegate.color != color ||
      oldDelegate.peaks != peaks ||
      oldDelegate.from != from ||
      oldDelegate.to != to;
}

class _SoundTick extends StatelessWidget {
  const _SoundTick({
    required this.selected,
    required this.name,
    required this.showName,
  });

  final bool showName;

  final bool selected;
  final String name;

  @override
  Widget build(BuildContext context) {
    const color = Color(0xFFF5BE83);
    return Tooltip(
      message: name,
      child: Stack(
        children: [
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                border: selected
                    ? Border.all(color: ChromeColors.text, width: 1.5)
                    : null,
                color: color.withValues(alpha: selected ? .35 : .18),
                borderRadius: BorderRadius.circular(4),
              ),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.only(left: 7),
              child: !showName
                  ? null
                  : Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: 11.0
                          .chrome(color: color)
                          .copyWith(backgroundColor: const Color(0xDB2E2927)),
                    ),
            ),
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
    required this.peaks,
    required this.clip,
    required this.sound,
    required this.selected,
    required this.inset,
  });

  final String name;
  final double? fade;
  final Future<List<double>?> peaks;
  final StudioClip clip;
  final StudioSound sound;
  final bool selected;
  final double inset;

  @override
  Widget build(BuildContext context) {
    const color = Color(0xFF6386CF);
    final fade = this.fade;
    return DecoratedBox(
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
      child: _Waveform(
        clip: clip,
        sound: sound,
        peaks: peaks,
        color: const Color(0x8898B8FF),
        child: _AudioLabel(
          name: name,
          inset: inset,
          alignment: Alignment.centerLeft,
        ),
      ),
    );
  }
}
