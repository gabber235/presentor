import "package:flutter/rendering.dart";
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";

/// How deep in the picture the actor of a [SlotBox] stands.
///
/// One rule says where an actor is drawn: an actor that stands in a slot
/// whose box is [inPage] is drawn by that box, as part of the page's
/// picture; every other actor is drawn by the world, over every page. An
/// actor stands in a slot while its place is the [Slot] itself. Beside the
/// slot ([Slot.shift]) or on its way to or from it ([BetweenPlaces]) it
/// does not stand in it.
enum SlotDepth {
  /// The actor is drawn over every page, among the other actors by
  /// [Actor.order], also while it stands in the slot. The page only says
  /// where: nothing the page draws can cover the actor, and the page's
  /// fade and clips do not touch it.
  overPages,

  /// While the actor stands in the slot, the box draws it where the box is
  /// in the page's own paint order, as part of the page's picture:
  ///
  /// * what the page paints after the box (a later child of a `Stack`, a
  ///   later sibling) is drawn over the actor, what it paints before the
  ///   box under it, and hits are tested in that same order;
  /// * the actor fades, moves and scales with the page and is cut by the
  ///   clips around the box, like any part of the page;
  /// * actors drawn over the pages are drawn over it, and of several
  ///   actors in one box [Actor.order] decides.
  ///
  /// The order changes exactly when a move starts and when it ends: a
  /// move lifts the actor over the pages in its first frame and the box
  /// takes it into the page in the frame it arrives. An actor on the move
  /// belongs to no page, so a page that fades in or out under it does not
  /// fade it. In both frames the actor is on the box, so the change shows
  /// only where a part of the page that covers the box is visible at that
  /// moment: show such a part after the actor arrived and hide it before
  /// the actor leaves.
  ///
  /// It holds for an actor that stands in the world itself. An actor with
  /// a parent ([Actor.standsIn]) is always drawn with its parent.
  inPage,
}

/// Keeps room in a layout for the actor that stands in [slot], and shows
/// the world where that room is.
///
/// It is laid out like any widget and draws nothing of its own. The actor
/// stands exactly on this box, and [depth] says who draws it: the [World],
/// over the page ([SlotDepth.overPages]), or this box, in the page's own
/// paint order ([SlotDepth.inPage]).
///
/// ```dart
/// // The table is a later child of the stack, so it covers Anne.
/// Stack(children: [
///   SlotBox(byServers, of: anne, depth: SlotDepth.inPage),
///   const LookupTable(),
/// ])
/// ```
///
/// One rule says how large the room is:
///
/// * With [of], it is as large as the view of that actor wants to be in the
///   constraints the layout gives this box, so the page flows around the
///   real thing and nobody states a size.
/// * Without [of], it fills the constraints the layout gives it, like a
///   `SizedBox.expand`, so the page decides: wrap it in an `Expanded` for
///   half a row, or in a `SizedBox` for a fixed room.
///
/// Either way the actor's view is laid out at exactly the size of this
/// box, in the same layout that gives the box its size, unless the view
/// has a size of its own ([BoxActor.fit]).
///
/// ```dart
/// // The page keeps Anne's room free left of the network.
/// Row(children: [SlotBox(byNetwork, of: anne), const Network()])
///
/// // The board fills what is left below the title.
/// SlideFrame.titled(child: SlotBox(belowTitle))
/// ```
///
/// To learn the size for [of], the actor's view is built and laid out a
/// second time inside this box, with the themes the world gives its actors
/// ([World.viewOf]), and never drawn. So that view must not hold a
/// [GlobalKey], and the room is kept whether or not the actor is on stage.
///
/// Show a slot once per page. It belongs in the view of an actor of a
/// [World], such as the page of a slide.
class SlotBox extends StatelessWidget {
  /// Creates the room of [slot].
  const SlotBox(
    this.slot, {
    this.of,
    this.depth = SlotDepth.overPages,
    super.key,
  });

  /// The slot this box is the room of.
  final Slot slot;

  /// The actor whose view sizes the room, or null for a room that fills
  /// what the layout gives it.
  final Actor? of;

  /// Who draws the actor that stands in [slot], and so what can cover it.
  final SlotDepth depth;

  @override
  Widget build(BuildContext context) => _SlotRoom(
    slot: slot,
    depth: depth,
    child: switch (of) {
      final actor? => World.viewOf(context, actor),
      null => null,
    },
  );
}

class _SlotRoom extends SingleChildRenderObjectWidget {
  const _SlotRoom({required this.slot, required this.depth, super.child});

  final Slot slot;
  final SlotDepth depth;

  @override
  RenderSlotBox createRenderObject(BuildContext context) =>
      RenderSlotBox(slot, slotDepth: depth);

  @override
  void updateRenderObject(BuildContext context, RenderSlotBox renderObject) {
    renderObject
      ..slot = slot
      ..slotDepth = depth;
  }
}

/// The render object of [SlotBox]: as large as its child, or filling its
/// constraints without one, and never drawing the child, which is only
/// there to be measured.
///
/// While it is in the render tree it tells every [RenderWorld] it is in
/// that it shows its [slot], which is how a world finds where a slot is.
/// Each time it is laid out it has those worlds lay out the actors whose
/// place names its slot ([RenderWorld.slotBoxLaidOut]), so a view is laid
/// out at the size of its room within the layout that gave the room that
/// size, whoever started it.
///
/// With [SlotDepth.inPage] it draws the actors that stand in its slot, by
/// asking their world to paint them here ([RenderWorld.paintStanding]). It
/// is then a repaint boundary, so an actor that fades or moves in the slot
/// repaints this box and not the page around it.
class RenderSlotBox extends RenderProxyBox {
  /// Creates the render object of the room of [slot].
  RenderSlotBox(this._slot, {SlotDepth slotDepth = SlotDepth.overPages})
    : _slotDepth = slotDepth;

  /// The slot this box shows.
  Slot get slot => _slot;
  Slot _slot;
  set slot(Slot value) {
    if (identical(_slot, value)) return;
    final before = _slot;
    _slot = value;
    for (final world in _worlds) {
      world
        ..removeSlotBox(before, this)
        ..addSlotBox(value, this);
    }
  }

  /// How large the room is, as of the last layout of this box, or null
  /// before the first.
  ///
  /// The size of this box, readable at any moment: while another render
  /// object is laid out too, which is when a [RenderWorld] sizes the actor
  /// that stands here.
  Size? get room => _room;
  Size? _room;

  /// Who draws the actor that stands in [slot].
  SlotDepth get slotDepth => _slotDepth;
  SlotDepth _slotDepth;
  set slotDepth(SlotDepth value) {
    if (_slotDepth == value) return;
    _slotDepth = value;
    markNeedsCompositingBitsUpdate();
    markNeedsPaint();
    for (final world in _worlds) {
      world.slotDepthChanged(this);
    }
  }

  /// The worlds this box is in, from the nearest outwards.
  final _worlds = <RenderWorld>[];

  @override
  bool get isRepaintBoundary => _slotDepth == SlotDepth.inPage;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    for (var above = parent; above != null; above = above.parent) {
      if (above is RenderWorld) {
        _worlds.add(above);
        above.addSlotBox(_slot, this);
      }
    }
  }

  @override
  void detach() {
    for (final world in _worlds) {
      world.removeSlotBox(_slot, this);
    }
    _worlds.clear();
    super.detach();
  }

  @override
  Size computeSizeForNoChild(BoxConstraints constraints) => Size(
    constraints.hasBoundedWidth ? constraints.maxWidth : constraints.minWidth,
    constraints.hasBoundedHeight
        ? constraints.maxHeight
        : constraints.minHeight,
  );

  @override
  void performLayout() {
    super.performLayout();
    _room = size;
    // A page lays itself out without its world, so the room is what lays
    // out whoever stands in it: the view gets the size of this very layout.
    for (final world in _worlds) {
      world.slotBoxLaidOut(this);
    }
  }

  @override
  bool paintsChild(RenderBox child) => false;

  @override
  void paint(PaintingContext context, Offset offset) {
    for (final world in _worlds.reversed) {
      world.paintStanding(context, offset, this);
    }
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    for (final world in _worlds) {
      if (world.hitStanding(result, position, this)) return true;
    }
    return false;
  }

  /// Calls [visit] for the view of every actor this box draws, in paint
  /// order, with how opaque the actor is painted in this box, as
  /// [RenderWorld.visitPainted] does for the actors a world draws itself.
  void visitPainted(void Function(RenderBox view, double opacity) visit) {
    for (final world in _worlds.reversed) {
      world.visitStanding(this, visit);
    }
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {}

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(DiagnosticsProperty<Slot>("slot", slot))
      ..add(EnumProperty<SlotDepth>("slotDepth", slotDepth));
  }
}
