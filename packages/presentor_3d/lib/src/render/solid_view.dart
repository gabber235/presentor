import "package:flutter/rendering.dart";
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/src/render/page_picture.dart";
import "package:presentor_3d/src/render/space_view.dart";
import "package:presentor_3d/src/solid.dart";

/// The view of one solid in the world: its drawing while its space lies
/// flat, and otherwise the page on its surface and the clicks it takes. The
/// solid itself is drawn by its space.
class SolidView extends ConsumerWidget {
  /// Creates the view of [solid].
  const SolidView(this.solid, {super.key});

  /// The solid it shows.
  final Solid solid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = _SolidBox(solid: solid, page: solid.page);
    final onTap = solid.onTap;
    if (onTap == null) return view;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      hitTestBehavior: HitTestBehavior.deferToChild,
      child: GestureDetector(onTap: () => onTap(ref), child: view),
    );
  }
}

class _SolidBox extends SingleChildRenderObjectWidget {
  _SolidBox({required this.solid, required WidgetBuilder? page})
    : super(
        child: page == null
            ? null
            : RepaintBoundary(
                child: Builder(
                  builder: (context) => ChangeSensor(
                    changed: context
                        .findAncestorRenderObjectOfType<RenderSolid>()!
                        .pageChanged,
                    child: Builder(builder: page),
                  ),
                ),
              ),
      );

  final Solid solid;

  @override
  RenderSolid createRenderObject(BuildContext context) => RenderSolid(solid);
}

/// Draws a solid while its space lies flat, and draws its page for its
/// surface otherwise. It takes the clicks on both.
class RenderSolid extends RenderBox with RenderObjectWithChildMixin<RenderBox> {
  /// Creates the view of [solid].
  RenderSolid(this.solid);

  /// The solid it is the view of.
  final Solid solid;

  /// Its page as a picture on its surface.
  late final PagePicture picture = PagePicture(() => _space?.pageChanged());

  final _page = LayerHandle<PageLayer>();
  final _place = LayerHandle<TransformLayer>();
  RenderSpace? _space;

  /// What its page shows has changed.
  void pageChanged() {
    picture.markStale();
    _space?.pageChanged();
  }

  /// The size of its page.
  Size get pageSize => child?.size ?? Size.zero;

  RenderSpace? _find() =>
      _space ??= RenderSpace.beside(this, solid)?..join(this);

  @override
  void detach() {
    _space?.part(this);
    _space = null;
    super.detach();
  }

  @override
  void dispose() {
    picture.dispose();
    _page.layer = null;
    _place.layer = null;
    super.dispose();
  }

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void performLayout() {
    final space = _find();
    child?.layout(
      BoxConstraints.tight(space?.pageSizeOf(solid) ?? Size.zero),
      parentUsesSize: true,
    );
  }

  @override
  bool get alwaysNeedsCompositing => child != null;

  @override
  void paint(PaintingContext context, Offset offset) {
    final space = _find();
    if (space == null) return;
    final flat = space.isFlat;
    final place = space.onPage(solid);
    final child = this.child;
    if (child == null) {
      if (!flat || place == null) return;
      context.pushTransform(
        needsCompositing,
        offset,
        place,
        (context, offset) => _drawOutline(context.canvas, offset, space),
      );
      return;
    }
    if (flat && place == null) return;
    final corner = child.size.center(Offset.zero);
    final layer = (_page.layer ??= PageLayer())..isOnSlide = flat;
    _place.layer = context.pushTransform(
      true,
      offset,
      place ?? Matrix4.identity(),
      (context, offset) {
        void paintPage(PaintingContext context, Offset _) => context.pushLayer(
          layer,
          (context, offset) => context.paintChild(child, offset),
          Offset.zero,
        );
        if (!flat) return paintPage(context, offset);
        final outline = space.shapeOf(solid).footprint.first.$1;
        context.pushClipPath(
          true,
          offset,
          outline.getBounds(),
          outline,
          paintPage,
        );
      },
      oldLayer: _place.layer,
    );
    layer.offset = flat ? offset - corner : Offset.zero;
    picture.show(layer, child.size);
  }

  void _drawOutline(Canvas canvas, Offset offset, RenderSpace space) {
    canvas
      ..save()
      ..translate(offset.dx, offset.dy);
    for (final (path, surface) in space.shapeOf(solid).footprint) {
      canvas.drawPath(path, Paint()..color = surface.color);
    }
    canvas.restore();
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final hit = _find()?.hit(position);
    if (hit == null || !_holds(hit.solid)) return false;
    final child = this.child;
    if (child != null && identical(hit.solid, solid)) {
      final toPage = hit.toPage;
      if (toPage != null &&
          result.addWithRawTransform(
            transform: toPage,
            position: position,
            hitTest: (result, position) =>
                child.hitTest(result, position: position),
          )) {
        return true;
      }
    }
    if (solid.onTap == null) return false;
    result.add(BoxHitTestEntry(this, position));
    return true;
  }

  /// Whether [other] is this solid, or a part of it that takes no clicks.
  bool _holds(Solid other) {
    for (Solid? at = other; at != null; at = at.whole) {
      if (identical(at, solid)) return true;
      if (at.onTap != null) return false;
    }
    return false;
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final place = _find()?.onPage(solid);
    if (place == null) return;
    transform
      ..multiply(place)
      ..translateByDouble(-child.size.width / 2, -child.size.height / 2, 0, 1);
  }

  @override
  void handleEvent(PointerEvent event, BoxHitTestEntry entry) {}
}
