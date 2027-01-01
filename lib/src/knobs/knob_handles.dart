import "dart:math";

import "package:flutter/gestures.dart";
import "package:flutter/rendering.dart";
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/knobs/knob_edit.dart";
import "package:presentor/src/knobs/studio_control.dart";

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

  @override
  State<KnobHandles> createState() => _KnobHandlesState();
}

/// How the handle around a widget lies on the slide, for one the talk draws
/// itself.
///
/// ```dart
/// final handle = KnobHandle.of(context);
/// paint.strokeWidth = (handle.isActive ? 3 : 1.5) * handle.pixel;
/// ```
class KnobHandle extends InheritedWidget {
  /// Says how [child] lies on a slide.
  const KnobHandle({
    required super.child,
    this.pixel = 1,
    this.isActive = false,
    this.slide,
    super.key,
  });

  /// How long one pixel of the screen is in the units the handle is measured
  /// in, for one that keeps its size however small the slide is drawn.
  final double pixel;

  /// Whether the handle stands out: it is pointed at or held, or its line in
  /// Studio is pointed at.
  final bool isActive;

  /// The slide in the units the handle is measured in, so it can stay in
  /// sight, or null outside a slide, such as in a control.
  final Rect? slide;

  /// How the handle around [context] lies, and outside one that a pixel is a
  /// pixel.
  static KnobHandle of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<KnobHandle>() ?? _none;

  static const _none = KnobHandle(child: SizedBox.shrink());

  @override
  bool updateShouldNotify(KnobHandle oldWidget) =>
      pixel != oldWidget.pixel ||
      isActive != oldWidget.isActive ||
      slide != oldWidget.slide;
}

/// Where the space of a knob lies on the slide, and how large one of its
/// units is on the screen.
typedef _Lie = ({Size size, Matrix4 transform, double scale, Rect slide});

class _KnobHandlesState extends State<KnobHandles> {
  Map<(StudioControl, StudioControl), _Lie> _lies = const {};
  StudioControl? _held;
  bool _pointed = false;

  /// Every control with what has its handles, each in a space of its own.
  Iterable<(StudioControl, StudioControl, KnobEdit<KnobValues>)> get _parts =>
      widget.controls.entries.expand(
        (entry) => [
          for (final part in entry.key.handled) (entry.key, part, entry.value),
        ],
      );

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
      for (final (control, part, _) in _parts)
        (control, part): _lieOf(spaces?.of(part) ?? own, own),
    };
    final same =
        lies.length == _lies.length &&
        lies.entries.every((entry) => _lies[entry.key] == entry.value);
    if (!same) setState(() => _lies = lies);
  }

  static _Lie _lieOf(RenderBox space, RenderBox own) {
    final transform = identical(space, own)
        ? Matrix4.identity()
        : space.getTransformTo(own);
    return (
      size: space.size,
      transform: transform,
      scale: max(_widthOn(space.getTransformTo(null)), 0.0001),
      slide: transform.determinant() == 0
          ? Offset.zero & space.size
          : MatrixUtils.inverseTransformRect(transform, Offset.zero & own.size),
    );
  }

  /// How wide [transform] draws one unit, also where it makes it smaller.
  static double _widthOn(Matrix4 transform) =>
      Offset(transform.entry(0, 0), transform.entry(1, 0)).distance;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      for (final (control, part, edit) in _parts)
        if (_lies[(control, part)] case final lie?)
          Positioned.fill(
            key: ValueKey((control, part)),
            child: Listener(
              onPointerDown: (_) => _take(control),
              onPointerUp: (_) => _letGo(),
              onPointerCancel: (_) => _letGo(),
              child: MouseRegion(
                hitTestBehavior: HitTestBehavior.deferToChild,
                onEnter: (_) => _point(control, on: true),
                onExit: (_) => _point(control, on: false),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: 0,
                      top: 0,
                      width: lie.size.width,
                      height: lie.size.height,
                      child: Transform(
                        transform: lie.transform,
                        child: KnobHandle(
                          pixel: 1 / lie.scale,
                          slide: lie.slide,
                          isActive: control == widget.active,
                          child: ControlGuard(
                            label: control.label,
                            scale: 1 / lie.scale,
                            onGone: edit.done,
                            builder: (context) =>
                                part.buildHandle(context, edit),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
    ],
  );
}

/// The [KnobGrip]s of a handle that has several, such as the corners of a
/// box. Each can be taken also where it lies outside the [KnobSpace] it is
/// measured in.
class KnobGrips extends Stack {
  /// Holds [children], each as large as the slide or the space.
  const KnobGrips({required super.children, super.key})
    : super(fit: StackFit.expand, clipBehavior: Clip.none);

  @override
  RenderStack createRenderObject(BuildContext context) => _RenderGrips(
    textDirection: textDirection ?? Directionality.maybeOf(context),
    fit: fit,
    clipBehavior: clipBehavior,
  );
}

class _RenderGrips extends RenderStack {
  _RenderGrips({super.textDirection, super.fit, super.clipBehavior});

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!hitTestChildren(result, position: position)) return false;
    result.add(BoxHitTestEntry(this, position));
    return true;
  }
}

/// Something to take hold of, on the slide in Studio or in a control: a dot
/// beside a place, or a whole area. A dot points at its place and leaves in
/// sight what lies there ([anchor]). It keeps its size on the screen however
/// small the slide is drawn, stays on the slide when its place does not,
/// says its name while it is pointed at, and moves with the arrow keys once
/// it was taken.
class KnobGrip<T extends Object> extends StatefulWidget {
  /// Creates a grip that changes [edit].
  const KnobGrip(
    this.edit, {
    required this.at,
    required this.move,
    this.action,
    this.area,
    this.anchor = Alignment.topLeft,
    this.shape = BoxShape.circle,
    this.icon,
    this.cursor = SystemMouseCursors.move,
    this.step = 1,
    super.key,
  });

  /// The value it changes.
  final KnobEdit<T> edit;

  /// Where it is for a value, in the units of the slide or of the
  /// [KnobSpace] of the knob.
  final Offset Function(T value) at;

  /// The value once the grip is dragged to a place, from the value it was
  /// taken at. The place is as exact as the pointer.
  final T Function(T value, Offset to) move;

  /// What dragging it does, such as `Turn camera`, for a value with several
  /// grips. Null for the one grip that moves what the value is called after.
  final String? action;

  /// The area that can be taken hold of, outlined, or null for a dot.
  final Rect Function(T value)? area;

  /// Which point of what is moved lies at the place, so the dot can stay
  /// outside it: above and to the left of something placed by its top left
  /// corner. With [Alignment.center] the dot is a ring around the place that
  /// shows what is under it.
  final Alignment anchor;

  /// Whether the dot is round, with a tip at its place, or square.
  final BoxShape shape;

  /// What a dot shows, for one that stands for something that is not to be
  /// seen at its place, such as a sun or a camera. It is larger then, and
  /// covers its place.
  final IconData? icon;

  /// The pointer over it.
  final MouseCursor cursor;

  /// How far an arrow key moves it, such as 0.01 in a [KnobSpace] from 0
  /// to 1.
  final double step;

  @override
  State<KnobGrip<T>> createState() => _KnobGripState();
}

class _KnobGripState<T extends Object> extends State<KnobGrip<T>>
    with HoldsEdit {
  final _focus = FocusNode(debugLabel: "knob grip");
  bool _hovered = false;
  (T, Offset)? _taken;

  double get _reach => widget.icon == null ? 26 : 34;

  double get _radius =>
      widget.icon == null ? _GripPainter.radius : _GripPainter.iconRadius;

  @override
  KnobEdit<T> get edit => widget.edit;

  /// What a screen reader calls it: what it does, and of what where that does
  /// not say so.
  String get _spoken => switch (widget.action) {
    null => "Move ${edit.spoken}",
    final action
        when action.toLowerCase().contains(edit.spoken.toLowerCase()) =>
      action,
    final action => "$action, ${edit.spoken}",
  };

  /// How far the middle of a dot is from its place, on the screen.
  double get _away => switch (widget.shape) {
    BoxShape.circle => 2 + 8 * sqrt2,
    BoxShape.rectangle => 7 * sqrt2,
  };

  /// Where the middle of the dot of [place] is, beside it and on [slide].
  Offset _dotAt(Offset place, double unit, Rect? slide) {
    final side = Offset(widget.anchor.x, widget.anchor.y);
    final beside = side == Offset.zero || widget.icon != null
        ? place
        : place + side / side.distance * _away * unit;
    final inside = slide?.deflate(min(_radius * unit, slide.shortestSide / 2));
    if (inside == null) return beside;
    return Offset(
      beside.dx.clamp(inside.left, inside.right),
      beside.dy.clamp(inside.top, inside.bottom),
    );
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _take(DragStartDetails details) {
    hold();
    setState(() => _taken = (edit.value, Offset.zero));
  }

  void _drag(DragUpdateDetails details) {
    final (from, before) = _taken!;
    final moved = before + details.delta;
    _taken = (from, moved);
    final along = switch (moved) {
      _ when !HardwareKeyboard.instance.isShiftPressed => moved,
      Offset(:final dx, :final dy) when dx.abs() > dy.abs() => Offset(dx, 0),
      Offset(:final dy) => Offset(0, dy),
    };
    edit.change(widget.move(from, widget.at(from) + along));
  }

  void _drop() {
    if (_taken == null) return;
    setState(() => _taken = null);
    letGo();
  }

  @override
  Widget build(BuildContext context) {
    final KnobHandle(pixel: unit, :isActive, :slide) = KnobHandle.of(context);
    final value = edit.value;
    final at = widget.at(value);
    final area = widget.area?.call(value);
    final strong = _hovered || _taken != null || isActive;
    final dot = _dotAt(at, unit, slide);
    final reach =
        area ?? Rect.fromCircle(center: dot, radius: _reach / 2 * unit);
    final named =
        widget.shape == BoxShape.circle &&
        (_hovered || _taken != null || isActive && widget.icon == null);
    final below = area == null && widget.anchor.y > 0;
    return KnobGrips(
      children: [
        Positioned.fromRect(
          rect: reach,
          child: KnobKeys(
            edit,
            focusNode: _focus,
            ring: false,
            move: (value, by) =>
                widget.move(value, widget.at(value) + by * widget.step),
            child: MouseRegion(
              cursor: widget.cursor,
              onEnter: (_) => setState(() => _hovered = true),
              onExit: (_) => setState(() => _hovered = false),
              child: Semantics(
                label: _spoken,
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
                      place: at - dot,
                      isRing: widget.anchor == Alignment.center,
                      isBadge: widget.icon != null,
                      strong: strong,
                      unit: unit,
                    ),
                    child: switch (widget.icon) {
                      null => null,
                      final icon => Icon(
                        icon,
                        size: 17 * unit,
                        color: const Color(0xFFFFFFFF),
                      ),
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
        if (named)
          Positioned(
            left: switch (area) {
              _? => at.dx,
              null when widget.icon != null => dot.dx - _radius * unit,
              null => dot.dx,
            },
            top: widget.icon == null ? at.dy : dot.dy - (_radius + 2) * unit,
            child: IgnorePointer(
              child: FractionalTranslation(
                translation: Offset(0, below ? 0 : -1),
                child: Transform.scale(
                  scale: unit,
                  alignment: below ? Alignment.topLeft : Alignment.bottomLeft,
                  child: _GripName(
                    widget.action ?? edit.label,
                    left: area == null && widget.icon == null
                        ? _radius + 3.5
                        : 0,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _GripName extends StatelessWidget {
  const _GripName(this.name, {required this.left});

  final String name;
  final double left;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(left: left, top: 6, bottom: 6),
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
    required this.place,
    required this.isRing,
    required this.isBadge,
    required this.strong,
    required this.unit,
  });

  /// How far the largest dot reaches from its middle, on the screen.
  static const radius = 9.5;

  /// How far one with an icon reaches.
  static const iconRadius = 16.0;

  final bool area;
  final BoxShape shape;

  /// The place, from the middle of the dot.
  final Offset place;
  final bool isRing;

  /// Whether an icon stands in the dot.
  final bool isBadge;
  final bool strong;
  final double unit;

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    if (area) {
      for (final (width, color) in [
        (strong ? 4.0 : 3.0, const Color(0x55191C23)),
        (strong ? 2.0 : 1.2, StudioColors.accent),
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
    const dark = Color(0x99191C23);
    const light = Color(0xFFFFFFFF);
    final ink = strong ? const Color(0xFF7C6BE8) : const Color(0xFF9C8DF2);
    if (isBadge) {
      final inner = strong ? 13.5 : 12.5;
      for (final (grown, color) in [(2.5, dark), (1.5, light), (0.0, ink)]) {
        canvas.drawCircle(
          box.center,
          (inner + grown) * unit,
          Paint()..color = color,
        );
      }
      return;
    }
    if (isRing) {
      for (final (width, color) in [(5.0, dark), (3.5, light), (2.0, ink)]) {
        canvas.drawCircle(
          box.center,
          (radius - 2.5) * unit,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = (strong ? width : width * .8) * unit
            ..color = color,
        );
      }
      return;
    }
    final inner = strong ? 7.0 : 5.5;
    for (final (grown, color) in [(2.5, dark), (1.5, light), (0.0, ink)]) {
      final paint = Paint()..color = color;
      shape == BoxShape.circle
          ? canvas.drawPath(_drop(box.center, (inner + grown) * unit), paint)
          : canvas.drawRect(
              Rect.fromCircle(
                center: box.center,
                radius: (inner * .8 + grown) * unit,
              ),
              paint,
            );
    }
  }

  /// A round dot of [radius] whose tip points at the place.
  Path _drop(Offset center, double radius) {
    final circle = Rect.fromCircle(center: center, radius: radius);
    final far = min(radius * sqrt2, place.distance);
    if (far <= radius * 1.05) return Path()..addOval(circle);
    final half = acos(radius / far);
    final tip = center + Offset.fromDirection(place.direction, far);
    return Path()
      ..moveTo(tip.dx, tip.dy)
      ..arcTo(circle, place.direction + half, 2 * (pi - half), false)
      ..close();
  }

  @override
  bool shouldRepaint(_GripPainter old) =>
      old.area != area ||
      old.shape != shape ||
      old.place != place ||
      old.isRing != isRing ||
      old.isBadge != isBadge ||
      old.strong != strong ||
      old.unit != unit;
}
