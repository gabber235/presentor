import "dart:math";

import "package:flutter/gestures.dart";
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Measures the places and boxes of [knobs] from the top left of [child],
/// and in its units, instead of from those of the slide.
///
/// Put it around the part of a slide the values are used in when that part
/// does not fill the slide, or moves, turns or zooms with a camera, so what
/// Studio offers to drag lies where the value shows. It draws nothing and
/// costs nothing in a show.
///
/// ```dart
/// KnobSpace(
///   knobs: [_label],
///   child: Stack(children: [
///     Positioned(left: at.dx, top: at.dy, child: const Text("Engine")),
///   ]),
/// )
/// ```
class KnobSpace extends StatefulWidget {
  /// Creates the space of [knobs].
  const KnobSpace({required this.knobs, required this.child, super.key});

  /// The knobs that are measured in it.
  final List<Knob<Object>> knobs;

  /// The part of the slide.
  final Widget child;

  @override
  State<KnobSpace> createState() => _KnobSpaceState();
}

class _KnobSpaceState extends State<KnobSpace> {
  _Spaces? _spaces;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _spaces?.known.remove(this);
    _spaces = context.dependOnInheritedWidgetOfExactType<_SpacesScope>()?.spaces
      ?..known.add(this);
  }

  @override
  void dispose() {
    _spaces?.known.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The spaces on one slide, for what is drawn over it.
class _Spaces {
  final known = <_KnobSpaceState>{};

  RenderBox? of(StudioControl control) {
    for (final space in known.toList().reversed) {
      if (!space.mounted) continue;
      if (!control.knobs.any(space.widget.knobs.contains)) continue;
      final box = space.context.findRenderObject();
      if (box is RenderBox && box.attached && box.hasSize) return box;
    }
    return null;
  }
}

class _SpacesScope extends InheritedWidget {
  const _SpacesScope({required this.spaces, required super.child});

  final _Spaces spaces;

  @override
  bool updateShouldNotify(_SpacesScope oldWidget) => spaces != oldWidget.spaces;
}

/// Shows [overlay] over a slide, in [child], where it can find the
/// [KnobSpace]s of the slide.
class SlideOverlay extends StatefulWidget {
  /// Shows [overlay] over [child].
  const SlideOverlay({required this.overlay, required this.child, super.key});

  /// What is drawn over the slide.
  final Widget overlay;

  /// The slide.
  final Widget child;

  @override
  State<SlideOverlay> createState() => _SlideOverlayState();
}

class _SlideOverlayState extends State<SlideOverlay> {
  final _spaces = _Spaces();

  @override
  Widget build(BuildContext context) => _SpacesScope(
    spaces: _spaces,
    child: Stack(
      fit: StackFit.expand,
      children: [widget.child, widget.overlay],
    ),
  );
}

/// What there is to drag on a slide: the handle of each of [controls] that
/// has one ([StudioControl.buildHandle]). Studio gives it to
/// [Deck.buildSlide] as its overlay; a show, a film and a handout never do.
class KnobHandles extends StatefulWidget {
  /// Creates the handles of [controls].
  const KnobHandles({
    required this.controls,
    this.active,
    this.onActive,
    super.key,
  });

  /// The controls, each with the edit of its knobs.
  final Map<StudioControl, KnobEdit<KnobValues>> controls;

  /// The control whose handle stands out, or null.
  final StudioControl? active;

  /// Called with the control whose handle is pointed at or taken, and with
  /// null once the pointer leaves it.
  final void Function(StudioControl? control, {required bool taken})? onActive;

  /// Whether the handle around [context] stands out: it is pointed at or
  /// held, or its line in Studio is pointed at.
  static bool isActiveIn(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_HandleScope>()?.active ??
      false;

  /// How long one pixel of the screen is around [context], in the units of
  /// the slide, for a handle that keeps its size however small the slide is
  /// drawn.
  static double pixelIn(BuildContext context) =>
      1 /
      (context.dependOnInheritedWidgetOfExactType<_HandleScope>()?.scale ?? 1);

  @override
  State<KnobHandles> createState() => _KnobHandlesState();
}

/// Where the space of a knob lies on the slide, and how large one of its
/// units is on the screen.
typedef _Lie = ({Size size, Matrix4 transform, double scale});

class _KnobHandlesState extends State<KnobHandles> {
  Map<StudioControl, _Lie> _lies = const {};
  StudioControl? _held;
  bool _pointed = false;

  void _point(StudioControl control, {required bool on}) {
    _pointed = on;
    if (_held == null) widget.onActive?.call(on ? control : null, taken: false);
  }

  void _take(StudioControl control) {
    _held = control;
    widget.onActive?.call(control, taken: true);
  }

  void _letGo() {
    final held = _held;
    _held = null;
    if (held == null) return;
    widget.onActive?.call(_pointed ? held : null, taken: false);
  }

  @override
  void initState() {
    super.initState();
    _measureNext();
  }

  void _measureNext() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    _measure();
    _measureNext();
  });

  /// Follows the slide: after every frame that is drawn anyway, so a slide
  /// at rest costs none.
  void _measure() {
    final own = context.findRenderObject();
    if (own is! RenderBox || !own.attached || !own.hasSize) return;
    final spaces = context
        .getInheritedWidgetOfExactType<_SpacesScope>()
        ?.spaces;
    final lies = {
      for (final control in widget.controls.keys)
        control: _lieOf(spaces?.of(control) ?? own, own),
    };
    final same =
        lies.length == _lies.length &&
        lies.entries.every((entry) => _lies[entry.key] == entry.value);
    if (!same) setState(() => _lies = lies);
  }

  static _Lie _lieOf(RenderBox space, RenderBox own) => (
    size: space.size,
    transform: identical(space, own)
        ? Matrix4.identity()
        : space.getTransformTo(own),
    scale: max(_widthOn(space.getTransformTo(null)), 0.0001),
  );

  /// How wide [transform] draws one unit, also where it makes it smaller.
  static double _widthOn(Matrix4 transform) =>
      Offset(transform.entry(0, 0), transform.entry(1, 0)).distance;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      for (final MapEntry(key: control, value: edit) in widget.controls.entries)
        if (_lies[control] case final lie?)
          Positioned(
            key: ObjectKey(control),
            left: 0,
            top: 0,
            width: lie.size.width,
            height: lie.size.height,
            child: Transform(
              transform: lie.transform,
              child: _HandleScope(
                scale: lie.scale,
                active: control == widget.active,
                child: Listener(
                  onPointerDown: (_) => _take(control),
                  onPointerUp: (_) => _letGo(),
                  onPointerCancel: (_) => _letGo(),
                  child: MouseRegion(
                    hitTestBehavior: HitTestBehavior.deferToChild,
                    onEnter: (_) => _point(control, on: true),
                    onExit: (_) => _point(control, on: false),
                    child: ControlGuard(
                      label: control.label,
                      small: true,
                      builder: (context) => control.buildHandle(context, edit),
                    ),
                  ),
                ),
              ),
            ),
          ),
    ],
  );
}

class _HandleScope extends InheritedWidget {
  const _HandleScope({
    required this.scale,
    required this.active,
    required super.child,
  });

  final double scale;
  final bool active;

  @override
  bool updateShouldNotify(_HandleScope oldWidget) =>
      scale != oldWidget.scale || active != oldWidget.active;
}

/// Something to take hold of, on the slide in Studio or in a control: a dot
/// at a place, or a whole area. It keeps its size on the screen however small the slide is
/// drawn, says its name while it is pointed at, and moves with the arrow
/// keys once it was taken.
class KnobGrip<T extends Object> extends StatefulWidget {
  /// Creates a grip that changes [edit].
  const KnobGrip(
    this.edit, {
    required this.at,
    required this.move,
    this.area,
    this.shape = BoxShape.circle,
    this.cursor = SystemMouseCursors.move,
    super.key,
  });

  /// The value it changes.
  final KnobEdit<T> edit;

  /// Where it is for a value, in the units of the slide or of the
  /// [KnobSpace] of the knob.
  final Offset Function(T value) at;

  /// The value once the grip is dragged to a place, from the value it was
  /// taken at.
  final T Function(T value, Offset to) move;

  /// The area that can be taken hold of, outlined, or null for a dot.
  final Rect Function(T value)? area;

  /// Whether the dot is round or square.
  final BoxShape shape;

  /// The pointer over it.
  final MouseCursor cursor;

  @override
  State<KnobGrip<T>> createState() => _KnobGripState();
}

class _KnobGripState<T extends Object> extends State<KnobGrip<T>> {
  final _focus = FocusNode(debugLabel: "knob grip");
  bool _hovered = false;
  (T, Offset)? _taken;

  static const _reach = 26.0;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _take(DragStartDetails details) =>
      setState(() => _taken = (widget.edit.value, Offset.zero));

  void _drag(DragUpdateDetails details) {
    final (from, before) = _taken!;
    final moved = before + details.delta;
    _taken = (from, moved);
    final along = HardwareKeyboard.instance.isShiftPressed
        ? (moved.dx.abs() > moved.dy.abs()
              ? Offset(moved.dx, 0)
              : Offset(0, moved.dy))
        : moved;
    widget.edit.change(widget.move(from, _whole(widget.at(from) + along)));
  }

  static Offset _whole(Offset at) =>
      Offset(at.dx.roundToDouble(), at.dy.roundToDouble());

  void _drop() {
    if (_taken == null) return;
    setState(() => _taken = null);
    widget.edit.done();
  }

  @override
  Widget build(BuildContext context) {
    final unit = KnobHandles.pixelIn(context);
    final value = widget.edit.value;
    final at = widget.at(value);
    final area = widget.area?.call(value);
    final strong =
        _hovered || _taken != null || KnobHandles.isActiveIn(context);
    final reach =
        area ??
        Rect.fromCenter(
          center: at,
          width: _reach * unit,
          height: _reach * unit,
        );
    final named = widget.shape == BoxShape.circle && strong;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fromRect(
          rect: reach,
          child: KnobKeys(
            widget.edit,
            focusNode: _focus,
            ring: false,
            move: (value, by) => widget.move(value, widget.at(value) + by),
            child: MouseRegion(
              cursor: widget.cursor,
              onEnter: (_) => setState(() => _hovered = true),
              onExit: (_) => setState(() => _hovered = false),
              child: Semantics(
                label: "Move ${widget.edit.label}",
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  dragStartBehavior: DragStartBehavior.down,
                  onPanStart: _take,
                  onPanUpdate: _drag,
                  onPanEnd: (_) => _drop(),
                  onPanCancel: _drop,
                  child: CustomPaint(
                    painter: _GripPainter(
                      area: area != null,
                      shape: widget.shape,
                      strong: strong,
                      unit: unit,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (named)
          Positioned(
            left: at.dx,
            top: at.dy,
            child: IgnorePointer(
              child: FractionalTranslation(
                translation: const Offset(0, -1),
                child: Transform.scale(
                  scale: unit,
                  alignment: Alignment.bottomLeft,
                  child: _GripName(widget.edit.label, dot: area == null),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _GripName extends StatelessWidget {
  const _GripName(this.name, {required this.dot});

  final String name;
  final bool dot;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(left: dot ? 10 : 0, bottom: dot ? 8 : 6),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xF0191C23),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(name, style: 12.0.chrome(weight: 600)),
      ),
    ),
  );
}

class _GripPainter extends CustomPainter {
  const _GripPainter({
    required this.area,
    required this.shape,
    required this.strong,
    required this.unit,
  });

  final bool area;
  final BoxShape shape;
  final bool strong;
  final double unit;

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    if (area) {
      for (final (width, color) in [
        (strong ? 4.0 : 3.0, const Color(0x55191C23)),
        (strong ? 2.0 : 1.2, KnobLook.accent),
      ]) {
        canvas.drawRect(
          box,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = width * unit
            ..color = color,
        );
      }
      return;
    }
    final radius = (strong ? 7.0 : 5.5) * unit;
    for (final (grown, color) in [
      (2.5 * unit, const Color(0x99191C23)),
      (1.5 * unit, const Color(0xFFFFFFFF)),
      (0.0, strong ? const Color(0xFF7C6BE8) : const Color(0xFF9C8DF2)),
    ]) {
      final paint = Paint()..color = color;
      shape == BoxShape.circle
          ? canvas.drawCircle(box.center, radius + grown, paint)
          : canvas.drawRect(
              Rect.fromCircle(center: box.center, radius: radius * .8 + grown),
              paint,
            );
    }
  }

  @override
  bool shouldRepaint(_GripPainter old) =>
      old.area != area ||
      old.shape != shape ||
      old.strong != strong ||
      old.unit != unit;
}
