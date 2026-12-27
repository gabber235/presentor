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
    this.together,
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
    this.trims = const [ClipField.cutIn, ClipField.cutOut],
    this.fade,
    this.onOpen,
    this.gripColor,
    this.tells,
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

  /// The sides [trim] moves.
  final List<ClipField> trims;

  /// The colour of the grips of [trim] while the block is selected.
  final Color? gripColor;

  /// What a drag of a side makes of a block that is no clip, to say beside
  /// the pointer.
  final String? tells;

  /// What a double tap opens, at the share of the block it was made.
  final ValueChanged<double>? onOpen;

  /// The edit of a fade ([ClipField.fadeIn] or [ClipField.fadeOut]) whose
  /// handle moved so far, for a block that fades.
  final RowEdit Function(ClipField, double)? fade;
  final StudioItem item;
  final VoidCallback? onTap;
  final ValueChanged<Offset>? onMenu;
  final StudioController studio;

  /// The edit of the body dragged so far, for a block that moves.
  final RowEdit Function(double dx)? move;

  /// Gives the edits of the body dragged so far for all that is selected with
  /// this block, as a drag starts, or null where it moves on its own.
  final List<RowEdit> Function(double dx)? Function()? together;

  /// The edit of the right edge dragged so far, for a block whose end moves.
  final List<RowEdit> Function(double dx)? stretch;

  /// Everything [builder] draws besides the width, compared by value.
  final List<Object?> shows;
  final Widget Function(double width) builder;

  @override
  State<_TimedBlock> createState() => _TimedBlockState();
}

/// Whether a click or a drag adds to what is selected.
bool get _addsToSelection =>
    HardwareKeyboard.instance.isShiftPressed ||
    HardwareKeyboard.instance.isMetaPressed ||
    HardwareKeyboard.instance.isControlPressed;

class _TimedBlockState extends State<_TimedBlock> {
  double _drag = 0;
  List<RowEdit> Function(double)? _edit;
  bool Function(Offset?, double, bool)? _crossAtStart;

  Duration? _lastTap;
  late Offset _tapPosition;
  Duration _down = Duration.zero;
  Offset? _startAt;
  Offset _pointerAt = Offset.zero;
  double _scrollAt = 0;
  bool _linking = false;
  bool _trimming = false;

  /// Whether the drag moves the clips selected with this one too, which stay
  /// on their tracks and keep what they follow.
  bool _together = false;

  /// The side or fade being dragged, which says beside the pointer what it
  /// makes.
  ClipField? _edge;
  bool _hovered = false;
  final _told = OverlayPortalController();

  /// Starts a drag of the body with the edit of the block as it is now, since
  /// the content outlives changes it does not draw, such as a wait.
  void _startMove(DragStartDetails details) {
    final move = widget.move!;
    final edit = widget.together?.call() ?? (double dx) => [move(dx)];
    _begin(details, edit, trims: false);
  }

  void _startStretch(DragStartDetails details) =>
      _begin(details, widget.stretch!, trims: false);

  void _startEdge(DragStartDetails details, ClipField edge) {
    final (trim, fade) = (widget.trim, widget.fade);
    _edge = edge;
    _told.show();
    _begin(details, switch (edge) {
      ClipField.fadeIn || ClipField.fadeOut => (dx) => [fade!(edge, dx)],
      _ => (dx) => [trim!(edge, dx)],
    }, trims: true);
  }

  void _begin(
    DragStartDetails details,
    List<RowEdit> Function(double) edit, {
    required bool trims,
  }) {
    widget.studio.cancelGesture = _cancel;
    HardwareKeyboard.instance
      ..removeHandler(_shifted)
      ..addHandler(_shifted);
    _lastTap = null;
    _startAt = details.globalPosition;
    _pointerAt = details.globalPosition;
    _scrollAt = widget.scroll?.call() ?? 0;
    _trimming = trims;
    _together =
        !trims &&
        widget.studio.selected is SelectedClips &&
        widget.studio.isSelected(widget.item);
    _crossAtStart = _together ? null : widget.onCross;
    _edit = edit;
    _drag = 0;
    if (_together) return;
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
        !_together &&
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

  /// Shows what a drag of an edge makes with Shift held or let go, without
  /// waiting for the pointer to move.
  bool _shifted(KeyEvent event) {
    final shift =
        event.logicalKey == LogicalKeyboardKey.shiftLeft ||
        event.logicalKey == LogicalKeyboardKey.shiftRight;
    if (shift && _edit != null && widget.stretch != null && !_linking) {
      _unschedule();
      _preview();
    }
    return false;
  }

  void _preview() =>
      widget.studio.previewAll(_drag == 0 ? const [] : _edit!(_drag));

  void _untell() {
    if (_edge == null) return;
    _told.hide();
    if (mounted) setState(() => _edge = null);
  }

  void _end(DragEndDetails details) {
    HardwareKeyboard.instance.removeHandler(_shifted);
    widget.onEdge?.call(null);
    _untell();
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
    HardwareKeyboard.instance.removeHandler(_shifted);
    _startAt = null;
    _untell();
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
    HardwareKeyboard.instance.removeHandler(_shifted);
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
      widget.studio.isSelected(widget.item),
      widget.placed?.clip.muted,
      _hovered,
      _edge,
      if (_edge != null) _pointerAt,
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
    if (widget.trim == null) return _body();
    final selected = widget.studio.selected == widget.item;
    final shows = selected || _hovered || _edge != null;
    return _OpenStack(
      children: [
        Positioned.fill(child: _hovering(_body())),
        if (shows) ?_beatSpan(),
        if (shows)
          for (final edge in widget.trims)
            Positioned(
              key: ValueKey("grip:${edge.columnName}"),
              left: edge == ClipField.cutIn ? -_Grip.width : null,
              right: edge == ClipField.cutOut ? -_Grip.width : null,
              top: 0,
              bottom: 0,
              width: _Grip.width,
              child: _hovering(
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  dragStartBehavior: DragStartBehavior.down,
                  supportedDevices: _dragDevices,
                  onHorizontalDragStart: (d) => _startEdge(d, edge),
                  onHorizontalDragUpdate: _update,
                  onHorizontalDragEnd: _end,
                  onHorizontalDragCancel: _cancel,
                  child: _Grip(
                    start: edge == ClipField.cutIn,
                    strong: selected,
                    stretches: widget.placed?.fit == ClipFit.stretch,
                    color: widget.gripColor ?? ChromeColors.text,
                  ),
                ),
                cursor: SystemMouseCursors.resizeLeftRight,
              ),
            ),
        if (_telling case final told?)
          OverlayPortal(
            controller: _told,
            overlayChildBuilder: (context) => _DragNote(
              at: _pointerAt,
              text: told,
              fits:
                  widget.placed != null &&
                  widget.placed!.beatEnd == widget.placed!.end,
            ),
          ),
      ],
    );
  }

  /// The line below a sound from the moment it is for until the movement it
  /// plays with ends, to see whether the two last as long.
  Widget? _beatSpan() {
    final placed = widget.placed;
    final ends = placed?.beatEnd;
    if (placed == null || placed.kind == null || ends == null) return null;
    final scale =
        widget.width / max(1, (placed.end - placed.start).inMicroseconds);
    final wide = (ends - placed.lands).inMicroseconds * scale;
    if (wide < 2) return null;
    return Positioned(
      key: const ValueKey("beat_span"),
      left: placed.lead.inMicroseconds * scale,
      width: wide,
      bottom: -4,
      height: 3,
      child: const IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Color(0xFFB9AFFF),
            borderRadius: BorderRadius.all(Radius.circular(2)),
          ),
        ),
      ),
    );
  }

  Widget _hovering(Widget child, {MouseCursor cursor = MouseCursor.defer}) =>
      MouseRegion(
        cursor: cursor,
        onEnter: (_) => _hover(true),
        onExit: (_) => _hover(false),
        child: child,
      );

  void _hover(bool over) {
    if (mounted && _hovered != over) setState(() => _hovered = over);
  }

  /// What the side being dragged makes of the block, or null for nothing.
  String? get _telling => switch ((widget.placed, _edge)) {
    (_, null) => null,
    (final placed?, final edge?) => _noteOf(placed, edge),
    _ => widget.tells,
  };

  static String _noteOf(PlacedClip placed, ClipField edge) {
    String seconds(Duration time) =>
        "${(time.inMilliseconds / 1000).toStringAsFixed(2)} s";
    final long = seconds(placed.end - placed.start);
    return switch (edge) {
      ClipField.fadeIn => "Fade in ${seconds(placed.fadeIn)}",
      ClipField.fadeOut => "Fade out ${seconds(placed.fadeOut)}",
      _ when placed.beatEnd == placed.end => "$long, with the beat",
      _ when placed.fit == ClipFit.stretch => "Stretched to $long",
      _ => long,
    };
  }

  Widget _body() {
    return Listener(
      onPointerDown: (event) => _down = event.timeStamp,
      onPointerCancel: (_) => _cancel(),
      child: GestureDetector(
        supportedDevices: _dragDevices,
        dragStartBehavior: DragStartBehavior.down,
        onTapUp: (details) {
          if (widget.placed case final p?) {
            if (_addsToSelection) {
              _lastTap = null;
              return widget.studio.togglePlacement(p);
            }
            widget.studio.selectPlacement(p);
            final now = _down;
            if (widget.onOpen != null &&
                _lastTap != null &&
                now - _lastTap! <= kDoubleTapTimeout &&
                (details.globalPosition - _tapPosition).distance <
                    kDoubleTapSlop) {
              _lastTap = null;
              final fraction = (details.localPosition.dx / widget.width).clamp(
                0.0,
                1.0,
              );
              widget.onOpen!(fraction);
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
        onPanStart: widget.move == null ? null : _startMove,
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
            if (widget.placed case final placed?
                when widget.fade != null && widget.width >= 30) ...[
              _fadeHandle(placed, ClipField.fadeIn),
              if (placed.fadeAt == null) _fadeHandle(placed, ClipField.fadeOut),
            ],
            if (widget.stretch != null)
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
                    onHorizontalDragStart: _startStretch,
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

/// The knob on the line of a fade that drags it, inside the clip. The sides
/// of the clip are its [_Grip]s, outside it, so the two never share a spot.
extension on _TimedBlockState {
  static const _reach = 22.0;

  Widget _fadeHandle(PlacedClip placed, ClipField edge) {
    final rises = edge == ClipField.fadeIn;
    final fade = rises ? placed.fadeIn : placed.fadeOut;
    final selected = widget.studio.selected == widget.item;
    if (!selected && !_hovered && fade == Duration.zero) {
      return const SizedBox.shrink();
    }
    final wide =
        fade.inMicroseconds /
        max(1, placed.played.inMicroseconds) *
        widget.width;
    final x = (rises ? wide : widget.width - wide).clamp(
      _Knob.size / 2 + 2,
      widget.width - _Knob.size / 2 - 2,
    );
    return Positioned(
      key: ValueKey(edge.columnName),
      left: x - _reach / 2,
      top: _ClipBody.head + 5 - _reach / 2,
      width: _reach,
      height: _reach,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Tooltip(
          message: rises ? "Drag to fade in" : "Drag to fade out",
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            dragStartBehavior: DragStartBehavior.down,
            supportedDevices: _dragDevices,
            onHorizontalDragStart: (details) => _startEdge(details, edge),
            onHorizontalDragUpdate: _update,
            onHorizontalDragEnd: _end,
            onHorizontalDragCancel: _cancel,
            child: Center(
              child: _Knob(set: fade > Duration.zero, strong: selected),
            ),
          ),
        ),
      ),
    );
  }
}

/// The round knob of a fade: hollow while there is none.
class _Knob extends StatelessWidget {
  const _Knob({required this.set, required this.strong});

  static const size = 10.0;

  final bool set;
  final bool strong;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: strong ? size : size - 2,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: set ? Colors.white : const Color(0xE614161D),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 1.6),
        boxShadow: const [BoxShadow(blurRadius: 3, color: Color(0xAA000000))],
      ),
    ),
  );
}

/// The bracket outside a side of a clip that makes it shorter or longer.
class _Grip extends StatelessWidget {
  const _Grip({
    required this.start,
    required this.strong,
    required this.stretches,
    required this.color,
  });

  static const width = 10.0;

  /// Whether it is the side the clip starts at.
  final bool start;

  /// Whether the clip is selected, rather than under the mouse.
  final bool strong;

  /// Its colour when [strong].
  final Color color;

  /// Whether it plays the sound slower or faster instead of cutting it.
  final bool stretches;

  @override
  Widget build(BuildContext context) {
    const round = Radius.circular(5);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: strong ? color : const Color(0xFF9BA2B2),
        borderRadius: start
            ? const BorderRadius.horizontal(left: round)
            : const BorderRadius.horizontal(right: round),
      ),
      child: Center(
        child: stretches
            ? Icon(
                start
                    ? Icons.chevron_left_rounded
                    : Icons.chevron_right_rounded,
                size: 12,
                color: const Color(0xFF14161D),
              )
            : const SizedBox(
                width: 2,
                height: 12,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Color(0xFF14161D),
                    borderRadius: BorderRadius.all(Radius.circular(1)),
                  ),
                ),
              ),
      ),
    );
  }
}

/// What a drag makes of a clip, beside the pointer.
class _DragNote extends StatelessWidget {
  const _DragNote({required this.at, required this.text, required this.fits});

  final Offset at;
  final String text;

  /// Whether the clip ends with its beat.
  final bool fits;

  @override
  Widget build(BuildContext context) => Positioned(
    left: at.dx + 14,
    top: at.dy - 38,
    child: IgnorePointer(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: fits ? const Color(0xFF4A4376) : const Color(0xFF2B2F39),
          borderRadius: BorderRadius.circular(6),
          boxShadow: const [BoxShadow(blurRadius: 8, color: Color(0x80000000))],
        ),
        child: Text(
          text,
          style: 12.0
              .chrome(weight: 600)
              .copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
        ),
      ),
    ),
  );
}

/// A stack whose children take the pointer outside it too, such as the
/// grips beside a clip.
class _OpenStack extends Stack {
  const _OpenStack({super.children}) : super(clipBehavior: Clip.none);

  @override
  RenderStack createRenderObject(BuildContext context) => _RenderOpenStack(
    alignment: alignment,
    textDirection: textDirection ?? Directionality.maybeOf(context),
    fit: fit,
    clipBehavior: clipBehavior,
  );
}

class _RenderOpenStack extends RenderStack {
  _RenderOpenStack({
    super.alignment,
    super.textDirection,
    super.fit,
    super.clipBehavior,
  });

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!hitTestChildren(result, position: position)) return false;
    result.add(BoxHitTestEntry(this, position));
    return true;
  }
}

class _StageBody extends StatelessWidget {
  const _StageBody({
    required this.name,
    required this.solid,
    required this.fromStudio,
    required this.selected,
    required this.speed,
  });

  final String name;

  /// How fast its motion plays, shown beside the name where it is not as
  /// written.
  final double speed;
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
                speed == 1 ? name : "$name  ${speedText(speed)}",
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
/// A note on the timeline: a bar as long as what it is about, with its
/// number and as much of its words as fit.
class _NoteFlag extends StatelessWidget {
  const _NoteFlag({
    required this.id,
    required this.text,
    required this.words,
    required this.part,
    required this.color,
    required this.inset,
    required this.selected,
  });

  final String id;
  final String text;

  /// All the note says, for the card shown while the mouse is on it.
  final String words;

  /// Whether it covers a part of the talk. Else it is on one moment and runs
  /// out behind its words.
  final bool part;
  final Color color;

  /// How much of it lies left of the tracks, so its number stays in sight.
  final double inset;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final fill = Color.alphaBlend(
      color.withValues(alpha: selected ? .42 : .2),
      const Color(0xFF14171D),
    );
    return Tooltip(
      richMessage: WidgetSpan(child: _NoteCard(id, words, color)),
      waitDuration: 250.ms,
      preferBelow: false,
      verticalOffset: 16,
      padding: EdgeInsets.zero,
      decoration: const BoxDecoration(),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Container(
          clipBehavior: Clip.antiAlias,
          alignment: Alignment.centerLeft,
          padding: EdgeInsets.only(left: inset + 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(5),
            gradient: LinearGradient(
              colors: [
                fill,
                fill.withValues(alpha: part ? 1 : 0),
              ],
              stops: const [.25, 1],
            ),
          ),
          foregroundDecoration: selected && part
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: color, width: 1.5),
                )
              : null,
          child: _FadedEnd(
            child: (wordy) => Text.rich(
              TextSpan(
                text: id,
                style: 12.0.chrome(color: color, weight: 700),
                children: [
                  if (wordy)
                    TextSpan(
                      text: "  $text",
                      style: 12.0.chrome(
                        weight: 450,
                        color: selected
                            ? ChromeColors.text
                            : const Color(0xFFD3D7DF),
                      ),
                    ),
                ],
              ),
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.clip,
            ),
          ),
        ),
      ),
    );
  }
}

/// Lets what runs past the end of its room fade away. Where there is no room
/// for words, [child] is told so and nothing fades.
class _FadedEnd extends StatelessWidget {
  const _FadedEnd({required this.child});

  static const _length = 36.0;

  final Widget Function(bool wordy) child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, room) {
      final width = room.maxWidth;
      if (width < 2 * _length) return child(false);
      return ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (_) => LinearGradient(
          colors: const [Color(0xFFFFFFFF), Color(0x00FFFFFF)],
          stops: [1 - _length / width, 1],
        ).createShader(Offset.zero & Size(width, 1)),
        child: child(true),
      );
    },
  );
}

/// A whole note on a card, on as many lines as it takes.
class _NoteCard extends StatelessWidget {
  const _NoteCard(this.id, this.words, this.color);

  final String id;
  final String words;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(maxWidth: 340),
    padding: const EdgeInsets.fromLTRB(12, 10, 14, 11),
    decoration: BoxDecoration(
      color: const Color(0xFF262A34),
      borderRadius: BorderRadius.circular(9),
      border: Border.all(color: const Color(0xFF414754)),
      boxShadow: const [
        BoxShadow(
          color: Color(0x66000000),
          blurRadius: 18,
          offset: Offset(0, 6),
        ),
      ],
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(id, style: 13.0.chrome(color: color, weight: 700, height: 1.45)),
        const SizedBox(width: 9),
        Flexible(
          child: Text(words, style: 13.0.chrome(weight: 450, height: 1.45)),
        ),
      ],
    ),
  );
}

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
    this.outline,
  });

  /// The colour of the selected note that is about it, or null.
  final Color? outline;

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
        foregroundDecoration: selected || outline != null
            ? BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                  color: outline ?? ChromeColors.text,
                  width: 1.5,
                ),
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
                    round: placed.loops
                        ? placed.clip.toIn(sound).inMicroseconds / length
                        : null,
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
/// A sound the talk's code plays: a strip with its name, drawn hatched since
/// it is not changed here, and dashed when nothing of it can play.
class _CodeSoundBody extends StatelessWidget {
  const _CodeSoundBody({
    required this.sound,
    required this.track,
    required this.inset,
    required this.selected,
  });

  final CodeSound sound;
  final _Track track;

  /// How much of it lies left of what the timeline shows.
  final double inset;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final gain = sound.tracks.length == 1 ? sound.tracks.single.track.gain : 0;
    final name = Padding(
      padding: EdgeInsets.only(left: inset + 6, right: 6),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.code_rounded, size: 14, color: track.tint),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                [
                  sound.name,
                  if (sound.isSilent) "not found",
                  if (gain != 0) StudioValue.decibels.show(gain.toDouble()),
                ].join("  "),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: 12.0.chrome(weight: 550),
              ),
            ),
          ],
        ),
      ),
    );
    if (sound.isSilent) {
      return CustomPaint(
        painter: _DashPainter(track.tint, faint: !selected),
        child: name,
      );
    }
    return Container(
      margin: const EdgeInsets.only(right: 1),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: selected ? ChromeColors.text : track.ink,
          width: selected ? 2 : 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: CustomPaint(
          painter: _HatchPainter(solid: 0, color: track.ink),
          child: name,
        ),
      ),
    );
  }
}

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
