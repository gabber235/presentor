import "package:flutter/rendering.dart";
import "package:flutter/scheduler.dart";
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
    final view = _SolidBox(solid: solid);
    final onTap = solid.onTap;
    if (onTap == null) return view;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      hitTestBehavior: HitTestBehavior.deferToChild,
      child: GestureDetector(onTap: () => onTap(ref), child: view),
    );
  }
}

/// The page of a [solid] that is not there yet, out of sight, so that its
/// picture is ready when it comes.
class SolidWing extends SingleChildRenderObjectWidget {
  /// Creates the page of [solid].
  SolidWing(this.solid, {super.key}) : super(child: _pageOf(solid));

  /// The solid that comes.
  final Solid solid;

  @override
  RenderSolidWing createRenderObject(BuildContext context) =>
      RenderSolidWing(solid);
}

/// Draws the page of a solid for a picture alone.
class RenderSolidWing extends _RenderPage {
  /// Creates it for [solid].
  RenderSolidWing(super.solid);

  @override
  RenderSpace? _findSpace() => RenderSpace.around(this);

  @override
  void paint(PaintingContext context, Offset offset) {
    final space = _find();
    final child = this.child;
    if (space == null || child == null) return;
    final layer = (_page.layer ??= PageLayer())..isOnSlide = false;
    context.pushLayer(
      layer,
      (context, offset) => context.paintChild(child, offset),
      Offset.zero,
    );
    final picture = space.pictureOf(solid)..show(layer, child.size);
    SchedulerBinding.instance.addPostFrameCallback((_) => picture.draw());
  }
}

Widget? _pageOf(Solid solid) => solid.page == null ? null : _Page(solid);

/// The page of [solid]. It stays the same widget for as long as the solid
/// does, so that a slide that is built again for something else, as Studio does
/// with every step of a drag, does not work out the page and the shape under it
/// anew.
class _Page extends StatefulWidget {
  const _Page(this.solid);

  final Solid solid;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  late Widget _page = _draw();

  Widget _draw() => RepaintBoundary(
    child: Builder(
      builder: (context) => ChangeSensor(
        changed: context
            .findAncestorRenderObjectOfType<_RenderPage>()!
            .pageChanged,
        child: _Printed(
          widget.solid,
          child: Builder(builder: widget.solid.page!),
        ),
      ),
    ),
  );

  @override
  void didUpdateWidget(_Page oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.solid, widget.solid)) _page = _draw();
  }

  @override
  Widget build(BuildContext context) => _page;
}

/// The page of [solid], which has to have a side for it to lie on.
class _Printed extends ConsumerWidget {
  const _Printed(this.solid, {required this.child});

  final Solid solid;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (solid.shape(ref.watch).hasFace) return child;
    throw FlutterError(
      'The solid "${solid.name}" has a page but no side for it to lie on.\n'
      "A model or a lamp cannot carry a page. Group it with a shape that can, "
      "such as a Shape.sheet, or give the page to a solid of its own.",
    );
  }
}

class _SolidBox extends SingleChildRenderObjectWidget {
  _SolidBox({required this.solid}) : super(child: _pageOf(solid));

  final Solid solid;

  @override
  RenderSolid createRenderObject(BuildContext context) => RenderSolid(solid);
}

/// Lays out the page of a solid at the size of its upper side.
abstract class _RenderPage extends RenderBox
    with RenderObjectWithChildMixin<RenderBox> {
  _RenderPage(this.solid);

  /// The solid whose page it is.
  final Solid solid;

  final _page = LayerHandle<PageLayer>();
  RenderSpace? _space;

  /// What its page shows has changed.
  void pageChanged() {
    _space
      ?..pictureOf(solid).markStale()
      ..pageChanged();
  }

  /// The size of its page.
  Size get pageSize => child?.size ?? Size.zero;

  RenderSpace? _findSpace();

  RenderSpace? _find() => _space ??= _findSpace();

  @override
  void detach() {
    _space = null;
    super.detach();
  }

  @override
  void dispose() {
    _page.layer = null;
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
}

/// Draws a solid while its space lies flat, and draws its page for its
/// surface otherwise. It takes the clicks on both.
class RenderSolid extends _RenderPage {
  /// Creates the view of [solid].
  RenderSolid(super.solid);

  final _place = LayerHandle<TransformLayer>();

  @override
  RenderSpace? _findSpace() => RenderSpace.beside(this, solid)?..join(this);

  @override
  void detach() {
    _space?.part(this);
    super.detach();
  }

  @override
  void dispose() {
    _place.layer = null;
    super.dispose();
  }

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
        final outline = space.shapeOf(solid).footprint.firstOrNull?.$1;
        if (outline == null) return;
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
    space.pictureOf(solid).show(layer, child.size);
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
    if (this.child == null && solid.onTap == null) return false;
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
