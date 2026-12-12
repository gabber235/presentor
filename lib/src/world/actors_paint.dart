import "package:flutter/rendering.dart";
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";

/// Paints on [canvas], which spans [size], from where [rectOf] says the
/// world stands each actor in the frame being painted: the actor's box in
/// the coordinates of the painting, or null when the actor is not drawn.
typedef ActorsPainter =
    void Function(Canvas canvas, Size size, Rect? Function(Actor actor) rectOf);

/// Paints between actors of the world it is in, from where the world stands
/// them in each frame, such as lines or bridges that join them.
///
/// It fills the box it is given, so give it as the view of an actor that
/// stands in the same parent as the actors it paints between (or of that
/// parent), the way [ActorEdges] is given.
///
/// Guarantees:
///
/// * [painter] is called in every frame the world lays its actors out in,
///   after they are laid out, so what it paints follows an actor that moves
///   without a frame behind.
/// * The tools that check a slide's layout see what [painter] draws.
class ActorsPaint extends LeafRenderObjectWidget {
  /// Creates a layer that paints with [painter].
  const ActorsPaint(this.painter, {super.key});

  /// Paints between the actors, from where they stand in the frame.
  final ActorsPainter painter;

  @override
  RenderBox createRenderObject(BuildContext context) =>
      _RenderActorsPaint(painter);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderActorsPaint).painter = painter;
  }
}

class _RenderActorsPaint extends RenderBox implements ShapePainting {
  _RenderActorsPaint(this._painter);

  ActorsPainter _painter;
  ActorsPainter get painter => _painter;
  set painter(ActorsPainter value) {
    if (identical(_painter, value)) return;
    _painter = value;
    markNeedsPaint();
  }

  RenderWorld? _world;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _world = RenderWorld.around(this)?..follow(this);
  }

  @override
  void detach() {
    _world?.unfollow(this);
    _world = null;
    super.detach();
  }

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void paint(PaintingContext context, Offset offset) {
    final canvas = context.canvas
      ..save()
      ..translate(offset.dx, offset.dy);
    paintShapes(canvas);
    canvas.restore();
  }

  @override
  void paintShapes(Canvas canvas) {
    final world = _world;
    if (world == null) return;
    _painter(canvas, size, (actor) => world.rectOf(actor, this));
  }
}
