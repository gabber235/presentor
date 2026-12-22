part of "studio_timeline_view.dart";

/// A block on a track at [left], [width] wide, that drags by its body
/// ([move]) or its right edge ([stretch]), previewing the edit until release;
/// a secondary tap opens its menu ([onMenu]) where it has one.
///
/// It keeps its content while its width and what it [shows] stay the same,
/// so a block that only shifts along with a drag elsewhere costs next to
/// nothing.
class _TimedBlock extends StatefulWidget {
  const _TimedBlock({
    required this.left,
    required this.width,
    required this.item,
    required this.studio,
    required this.shows,
    required this.builder,
    this.onTap,
    this.onMenu,
    this.move,
    this.stretch,
    this.placed,
    this.onDrop,
    this.linksAt,
    this.onCross,
    this.scroll,
    this.onEdge,
    this.top = 0,
    this.bottom = 0,
    this.trim,
    this.fade,
    super.key,
  });

  final double left;
  final double width;
  final double top;
  final double bottom;
  final PlacedClip? placed;
  final void Function(Offset?, bool)? onDrop;

  /// Whether a drag to there links the block without Shift held.
  final bool Function(Offset)? linksAt;
  final bool Function(Offset?, double, bool)? onCross;
  final double Function()? scroll;
  final void Function(Offset?, [Offset, VoidCallback?])? onEdge;
  final RowEdit Function(ClipField, double)? trim;

  /// The edit of a fade ([ClipField.fadeIn] or [ClipField.fadeOut]) whose
  /// handle moved so far, for a block that fades.
  final RowEdit Function(ClipField, double)? fade;
  final StudioItem item;
  final VoidCallback? onTap;
  final ValueChanged<Offset>? onMenu;
  final StudioController studio;

  /// The edit of the body dragged so far, for a block that moves.
  final RowEdit Function(double dx)? move;

  /// The edit of the right edge dragged so far, for a block whose end moves.
  final RowEdit Function(double dx)? stretch;

  /// Everything [builder] draws besides the width, compared by value.
  final List<Object?> shows;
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
  void _start(DragStartDetails details, RowEdit Function(double) edit) {
    _begin(details, edit, trims: false);
  }

  void _startEdge(DragStartDetails details, ClipField edge) {
    final (trim, fade) = (widget.trim, widget.fade);
    _begin(details, switch (edge) {
      ClipField.fadeIn || ClipField.fadeOut => (dx) => fade!(edge, dx),
      _ => (dx) => trim!(edge, dx),
    }, trims: true);
  }

  void _begin(
    DragStartDetails details,
    RowEdit Function(double) edit, {
    required bool trims,
  }) {
    widget.studio.cancelGesture = _cancel;
    _lastTap = null;
    _startAt = details.globalPosition;
    _pointerAt = details.globalPosition;
    _scrollAt = widget.scroll?.call() ?? 0;
    _trimming = trims;
    _crossAtStart = widget.onCross;
    _edit = edit;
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
        (HardwareKeyboard.instance.isShiftPressed ||
            (widget.linksAt?.call(_pointerAt) ?? false))) {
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

  List<Object?>? _shown;
  late Widget _content;

  @override
  void reassemble() {
    super.reassemble();
    _shown = null;
  }

  @override
  Widget build(BuildContext context) {
    final shows = [
      widget.width,
      widget.studio.selected == widget.item,
      widget.placed?.clip.muted,
      ...widget.shows,
    ];
    if (!listEquals(_shown, shows)) {
      _shown = shows;
      _content = _build();
    }
    return Positioned(
      left: widget.left,
      width: widget.width,
      top: widget.top,
      bottom: widget.bottom,
      child: _content,
    );
  }

  Widget _build() {
    return Listener(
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
              final fraction = (details.localPosition.dx / widget.width).clamp(
                0.0,
                1.0,
              );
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
        onPanStart: switch (widget.move) {
          final move? => (d) => _start(d, move),
          null => null,
        },
        onPanCancel: widget.move == null ? null : _cancel,
        onPanUpdate: widget.move == null ? null : _update,
        onPanEnd: widget.move == null ? null : _end,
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
                      onHorizontalDragStart: (d) => _startEdge(d, edge),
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
            if (widget.placed case final placed?
                when widget.fade != null && widget.width >= 48) ...[
              _fadeHandle(placed, ClipField.fadeIn),
              if (placed.fadeAt == null) _fadeHandle(placed, ClipField.fadeOut),
            ],
            if (widget.stretch case final stretch?)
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
                    onHorizontalDragStart: (d) => _start(d, stretch),
                    onHorizontalDragCancel: _cancel,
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

/// The dot at the top corner of a clip that drags its fade.
extension on _TimedBlockState {
  static const _reach = 24.0;

  Widget _fadeHandle(PlacedClip placed, ClipField edge) {
    final rises = edge == ClipField.fadeIn;
    final fade = rises ? placed.fadeIn : placed.fadeOut;
    final selected = widget.studio.selected == widget.item;
    if (!selected && fade == Duration.zero) return const SizedBox.shrink();
    final wide =
        fade.inMicroseconds /
        max(1, placed.played.inMicroseconds) *
        widget.width;
    final x = (rises ? wide : widget.width - wide).clamp(8.0, widget.width - 8);
    return Positioned(
      key: ValueKey(edge.columnName),
      left: x - _reach / 2,
      top: _ClipBody.head + 4 - _reach / 2,
      width: _reach,
      height: _reach,
      child: Tooltip(
        message: rises ? "Drag to fade in" : "Drag to fade out",
        child: MouseRegion(
          cursor: SystemMouseCursors.resizeLeftRight,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            dragStartBehavior: DragStartBehavior.down,
            supportedDevices: _dragDevices,
            onHorizontalDragStart: (details) => _startEdge(details, edge),
            onHorizontalDragUpdate: _update,
            onHorizontalDragEnd: _end,
            onHorizontalDragCancel: _cancel,
            child: Center(
              child: SizedBox.square(
                dimension: selected ? 11 : 7,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [BoxShadow(blurRadius: 2)],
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

/// A clip on an audio track: its name on a strip of its own, and below it
/// the wave it plays, shaped by its fades.
class _ClipBody extends StatelessWidget {
  const _ClipBody({
    required this.placed,
    required this.ink,
    required this.fill,
    required this.tint,
    required this.inset,
    required this.peaks,
    required this.selected,
    required this.named,
  });

  /// How tall the strip with the name is.
  static const head = 17.0;

  final PlacedClip placed;
  final Color ink;
  final Color fill;
  final Color tint;

  /// How much of it lies left of the tracks, so its name stays in sight.
  final double inset;
  final Future<List<double>?> peaks;
  final bool selected;
  final bool named;

  String get _name => switch (placed.kind) {
    final kind? => "${kind.name}: ${placed.sound.name}",
    null => placed.sound.name,
  };

  @override
  Widget build(BuildContext context) {
    final sound = placed.sound;
    final length = max(1, sound.length.inMicroseconds);
    final from = placed.clip.fromIn(sound).inMicroseconds;
    final heard = (placed.end - placed.start).inMicroseconds * placed.speed;
    return Tooltip(
      message: _name,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(4),
        ),
        foregroundDecoration: selected
            ? BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: ChromeColors.text, width: 1.5),
              )
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: head,
              child: !named
                  ? null
                  : Padding(
                      padding: EdgeInsets.only(left: inset + 7, right: 4),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          placed.kind == null ? audioTitle(_name) : _name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: 12.0.chrome(
                            color: tint,
                            weight: 600,
                            height: 1.15,
                          ),
                        ),
                      ),
                    ),
            ),
            Expanded(
              child: FutureBuilder(
                future: peaks,
                builder: (context, snapshot) => CustomPaint(
                  painter: StudioWavePainter(
                    peaks: snapshot.data ?? const [],
                    color: ink,
                    strokeWidth: 1.3,
                    from: from / length,
                    to: (from + heard) / length,
                    fading: placed,
                  ),
                  foregroundPainter: _FadePainter(placed),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Draws the line of every fade of a clip over its wave, and darkens what
/// each takes away. A pick that starts before its moment gets a line where
/// it lands on it.
class _FadePainter extends CustomPainter {
  _FadePainter(PlacedClip placed)
    : fades = placed.fades,
      lead = placed.lead,
      plays = placed.end - placed.start;

  final List<ClipFade> fades;
  final Duration lead;
  final Duration plays;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / max(1, plays.inMicroseconds);
    final shade = Paint()..color = const Color(0x800A0C10);
    final line = Paint()
      ..color = ChromeColors.text
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..isAntiAlias = true;
    for (final fade in fades) {
      final points = [
        for (var step = 0; step <= 24; step++)
          Offset(
            (fade.after.inMicroseconds +
                    fade.length.inMicroseconds * step / 24) *
                scale,
            size.height *
                (1 -
                    StudioWavePainter.lifted(
                      fade.from + (fade.to - fade.from) * step / 24,
                    )),
          ),
      ];
      final curve = Path()..addPolygon(points, false);
      canvas
        ..drawPath(
          Path.from(curve)
            ..lineTo(points.last.dx, 0)
            ..lineTo(points.first.dx, 0)
            ..close(),
          shade,
        )
        ..drawPath(curve, line);
    }
    if (lead <= Duration.zero) return;
    final lands = lead.inMicroseconds * scale;
    canvas.drawLine(Offset(lands, 0), Offset(lands, size.height), line);
  }

  @override
  bool shouldRepaint(_FadePainter oldDelegate) =>
      oldDelegate.plays != plays ||
      oldDelegate.lead != lead ||
      !listEquals(oldDelegate.fades, fades);
}

/// Draws the dashed outline of a sound that has nothing to play.
class _DashPainter extends CustomPainter {
  const _DashPainter(this.color, {required this.faint});

  final Color color;
  final bool faint;

  @override
  void paint(Canvas canvas, Size size) {
    final outline = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(.75),
      const Radius.circular(4),
    );
    final line = Paint()
      ..color = faint ? ChromeColors.muted.withValues(alpha: .6) : color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawRRect(outline, Paint()..color = color.withValues(alpha: .07));
    for (final edge in (Path()..addRRect(outline)).computeMetrics()) {
      for (var at = 0.0; at < edge.length; at += 8) {
        canvas.drawPath(edge.extractPath(at, at + 4.5), line);
      }
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) =>
      old.color != color || old.faint != faint;
}
