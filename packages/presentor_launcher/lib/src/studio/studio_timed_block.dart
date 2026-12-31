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
  late SeenTalk _seen;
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
    _seen = widget.studio.seen;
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

  void _preview() => _seen.edit(
    () => widget.studio.previewAll(_drag == 0 ? const [] : _edit!(_drag)),
  );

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
      _seen.edit(() => widget.onDrop!(null, true));
      return;
    }
    if (!_trimming &&
        _seen.edit(() => _crossAtStart?.call(null, 0, true) ?? false)) {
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
