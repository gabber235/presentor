import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/src/render/space_view.dart";
import "package:presentor_3d/src/shot.dart";
import "package:presentor_3d/src/space.dart";
import "package:vector_math/vector_math.dart" show Vector3;

/// How the picture of a space lies on the slide, for what Studio draws over
/// it.
class SpaceLook {
  /// Creates the look of [view], which [toSlide] puts on the slide.
  SpaceLook(this.view, this.toSlide) : sight = view.sight, size = view.size;

  /// What draws the space.
  final RenderSpace view;

  /// From where the space is seen.
  final Sight sight;

  /// The size of its picture.
  final Size size;

  /// From its picture to the slide.
  final Matrix4 toSlide;

  late final _fromSlide = Matrix4.tryInvert(toSlide);

  /// The picture on the slide.
  Rect get box => MatrixUtils.transformRect(toSlide, Offset.zero & size);

  /// Where [point], in the engine's axes, is on the slide, or null when it is
  /// not to be seen.
  Offset? at(Vector3 point) {
    final seen = sight.project(point, size);
    return seen == null ? null : MatrixUtils.transformPoint(toSlide, seen.$1);
  }

  /// The point seen at [at] on the slide, on the plane through [through] that
  /// faces along [facing], or null when the plane is not to be seen there.
  Vector3? meet(
    Offset at, {
    required Vector3 through,
    required Vector3 facing,
  }) {
    final back = _fromSlide;
    if (back == null) return null;
    return sight.meet(
      MatrixUtils.transformPoint(back, at),
      size,
      through: through,
      facing: facing,
    );
  }

  /// How long [length] on the slide is in the engine's units, in the middle of
  /// the picture.
  double reach(double length) =>
      length / toSlide.getMaxScaleOnAxis() * sight.height / size.height;
}

/// The handle of a knob of a space: what [builder] builds while the stage
/// shown ends with [signal] at the value of [knob], so that a slide with many
/// of them shows the one that counts now.
class SpaceHandle<T extends Object> extends StatefulWidget {
  /// Creates the handle of [knob].
  const SpaceHandle({
    required this.space,
    required this.signal,
    required this.knob,
    required this.builder,
    super.key,
  });

  /// The space it is in.
  final Space space;

  /// What the script gives the value of the knob to.
  final Signal<T> signal;

  /// The knob.
  final Knob<T> knob;

  /// Builds what there is to drag, and whether this handle was the last one
  /// pressed.
  final Widget Function(BuildContext context, SpaceLook look, bool isChosen)
  builder;

  @override
  State<SpaceHandle<T>> createState() => _SpaceHandleState<T>();
}

class _SpaceHandleState<T extends Object> extends State<SpaceHandle<T>> {
  RenderSpace? _view;
  SpaceLook? _look;
  bool _isChosen = false;

  @override
  void initState() {
    super.initState();
    _followNext();
  }

  void _followNext() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    _follow();
    _followNext();
  });

  /// Follows the space after every frame that is drawn anyway.
  void _follow() {
    final own = context.findRenderObject();
    if (own is! RenderBox || !own.attached || !own.hasSize) return;
    final view = _view = switch (_view) {
      final view? when view.attached => view,
      _ => _findIn(_slide),
    };
    if (view == null || !view.hasSize || view.size.isEmpty) {
      if (_look != null) setState(() => _look = null);
      return;
    }
    final toSlide = view.getTransformTo(own);
    final before = _look;
    if (before != null &&
        identical(before.view, view) &&
        identical(before.sight, view.sight) &&
        before.size == view.size &&
        before.toSlide == toSlide) {
      return;
    }
    setState(() => _look = SpaceLook(view, toSlide));
  }

  RenderObject? get _slide {
    RenderObject? found;
    context.visitAncestorElements((element) {
      if (element.widget is! PresentationData) return true;
      found = element.findRenderObject();
      return false;
    });
    return found;
  }

  RenderSpace? _findIn(RenderObject? object) {
    if (object == null) return null;
    if (object is RenderSpace) {
      return identical(object.space, widget.space) ? object : null;
    }
    RenderSpace? found;
    object.visitChildren((child) => found ??= _findIn(child));
    return found;
  }

  bool get _counts {
    Presentation.signalsOf(context);
    final presentor = Presentation.maybePresentorOf(context);
    if (presentor == null) return false;
    final at = presentor.position.value;
    final play = presentor.playthrough;
    final end = play.worldAtEndOf(at.slide, at.stage)[widget.signal]?.value;
    return end == widget.knob.valueIn(play.overrides);
  }

  void _choose({required bool chosen}) {
    if (chosen != _isChosen) setState(() => _isChosen = chosen);
  }

  @override
  Widget build(BuildContext context) {
    final look = _look;
    if (look == null || !_counts) return const SizedBox.expand();
    return TapRegion(
      onTapInside: (_) => _choose(chosen: true),
      onTapOutside: (_) => _choose(chosen: false),
      child: widget.builder(
        context,
        look,
        _isChosen || KnobHandle.of(context).isActive,
      ),
    );
  }
}
