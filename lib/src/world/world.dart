import "dart:ui" as ui;

import "package:collection/collection.dart";
import "package:flutter/rendering.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Draws the actors on stage, seen through a camera.
///
/// By default it shows the cast of the signals around it ([Cast.onStage]):
/// every actor without a parent, with the actors that stand in them. Given
/// [actors], it shows exactly those as its roots whether or not they are in
/// the cast, each by its presence, with the actors of the cast that stand
/// in them. So an actor's view can be a world of its own, with its own
/// camera and its own actors. A world inside an actor has to name its
/// [actors]: the cast holds the actor it stands in, so it would draw itself.
///
/// One render object, [RenderWorld], reads the signals itself. A change of
/// a presence, a box, a move or the camera rebuilds no widget: it repaints,
/// and lays an actor out again only when the size of its box changed. This
/// widget rebuilds only when the cast changes. An actor that is gone
/// (presence 0), outside the camera or fully covered by an opaque actor is
/// not painted, and what an actor shows is redrawn only when it changes
/// itself, never as a bitmap, so text stays sharp at any zoom.
///
/// An actor's place is a name ([Place]); this world works out where it is.
/// A [Slot] is where a [SlotBox] inside one of this world's actors, such
/// as the page of a slide, shows it, see [RenderWorld]. An actor that
/// stands in a slot whose box is [SlotDepth.inPage] is drawn by that box,
/// as part of the page; every other actor is drawn here, over the pages.
///
/// Every actor is a named part for layout checks, as if its view were
/// wrapped in [Inspect] with its name. Text in an actor's view starts from
/// the theme's body style, as text on the page of a slide does.
class World extends ConsumerWidget {
  /// Creates a world seen through [camera], showing [actors] or the cast on stage.
  const World({this.camera, this.actors, super.key});

  /// The rect of world coordinates that fills this widget, or null to show
  /// the world from its origin at the size of this widget.
  final Signal<Rect>? camera;

  /// The actors this world shows as its roots instead of the roots of the
  /// cast, drawn in this order when their [Actor.order] is the same.
  final List<Actor>? actors;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (actors == null &&
        context.findAncestorWidgetOfExactType<World>() != null) {
      throw FlutterError(
        "A World inside an actor has to name its actors.\n"
        "Without them it draws the whole cast, which holds the actor it "
        "stands in, such as the page of a slide. The deck already draws "
        "the cast: let actors enter in animation(), or pass the actors "
        "this world shows.",
      );
    }
    final cast = ref.watch(Cast.onStage);
    final signals = Presentation.signalsOf(context);
    final shown = _shown(cast, signals);
    for (final signal in shown.read) {
      ref.watch(signal);
    }
    return ClipRect(
      child: DefaultTextStyle(
        style: Theme.of(context).textTheme.bodyMedium!,
        child: Builder(
          builder: (context) => _WorldScope(
            themes: InheritedTheme.capture(from: context, to: null),
            child: _WorldBox(
              signals: signals,
              camera: camera,
              roots: actors,
              children: [for (final actor in shown.actors) _ActorView(actor)],
            ),
          ),
        ),
      ),
    );
  }

  /// The view of [actor] as the world around [context] builds it for its
  /// actors, with the text style and the themes they get.
  ///
  /// For whoever lays the view out a second time to learn its size, such
  /// as a [SlotBox] that keeps room for the actor. The world itself shows
  /// the view of an actor on stage; this one is not shown by it.
  static Widget viewOf(BuildContext context, Actor actor) {
    final scope = context.dependOnInheritedWidgetOfExactType<_WorldScope>();
    if (scope == null) {
      throw FlutterError(
        "No World around this widget.\n"
        "The view of $actor was asked for outside a World, which gives "
        "the views of its actors their text style and themes. A SlotBox "
        "belongs in the view of an actor, such as the page of a slide.",
      );
    }
    return scope.themes.wrap(Builder(builder: actor.build));
  }

  /// The actors this world draws, in the order they were given or entered,
  /// and the signals that told who stands in whom.
  ///
  /// The world of the deck holds every actor of [cast]: its render object
  /// follows who stands in whom from frame to frame. A world that names its
  /// roots holds them and the actors of [cast] that stand in them now, and
  /// never the actor whose view it is in.
  ({List<Actor> actors, Set<Signal> read}) _shown(Cast cast, Signals signals) {
    final roots = actors;
    if (roots == null) return (actors: cast.actors, read: const {});
    final reader = DerivedSignals(signals: signals);
    bool standsInRoot(Actor actor) {
      final seen = <Actor>{};
      for (
        var above = actor.standsIn(reader);
        above != null;
        above = above.standsIn(reader)
      ) {
        if (roots.contains(above)) return true;
        if (!cast.contains(above) || !seen.add(above)) return false;
      }
      return false;
    }

    return (
      actors: {...roots, ...cast.actors.where(standsInRoot)}.toList(),
      read: reader.dependencies,
    );
  }
}

/// What a world gives the views of its actors besides its signals: the
/// themes around them, for [World.viewOf].
class _WorldScope extends InheritedWidget {
  const _WorldScope({required this.themes, required super.child});

  final CapturedThemes themes;

  @override
  bool updateShouldNotify(_WorldScope oldWidget) => themes != oldWidget.themes;
}

/// The view of one actor as a child of a [RenderWorld], which learns from
/// it which actor the child draws.
class _ActorView extends ParentDataWidget<WorldParentData> {
  _ActorView(this.actor)
    : super(
        key: ObjectKey(actor),
        child: _SizeReport(
          child: _named(
            actor.partName,
            RepaintBoundary(
              child: ClipRect(
                clipBehavior: actor.clip,
                child: Builder(builder: actor.build),
              ),
            ),
          ),
        ),
      );

  static Widget _named(String? name, Widget child) =>
      name == null ? child : Inspect(name: name, child: child);

  final Actor actor;

  @override
  void applyParentData(RenderObject renderObject) {
    final data = renderObject.parentData! as WorldParentData;
    if (identical(data.actor, actor)) return;
    data.actor = actor;
    renderObject.parent?.markNeedsLayout();
  }

  @override
  Type get debugTypicalAncestorWidgetClass => _WorldBox;
}

/// The child of a [RenderWorld] for one actor: it tells the world the size
/// its view took in its own layout ([WorldParentData._natural]).
///
/// A view that sizes itself ([SizedByView]) is laid out by the world also
/// while the page that shows a slot is laid out on its own, when the world
/// may not read the size of its child. The child says it instead, from the
/// one place that may always read it: its own layout.
class _SizeReport extends SingleChildRenderObjectWidget {
  const _SizeReport({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderSizeReport();
}

class _RenderSizeReport extends RenderProxyBox {
  @override
  void performLayout() {
    super.performLayout();
    // Only a loose layout asks the view what it wants; a tight one, at a
    // size on the way between two places, does not.
    final loose = constraints.minWidth == 0 && constraints.minHeight == 0;
    if (loose && parentData is WorldParentData) {
      (parentData! as WorldParentData)._natural = size;
    }
  }
}

class _WorldBox extends MultiChildRenderObjectWidget {
  const _WorldBox({
    required this.signals,
    this.camera,
    this.roots,
    super.children,
  });

  final Signals signals;
  final Signal<Rect>? camera;
  final List<Actor>? roots;

  @override
  RenderWorld createRenderObject(BuildContext context) => RenderWorld(
    signals: signals,
    camera: camera,
    roots: roots,
    washColor: Theme.of(context).colorScheme.surface,
  );

  @override
  void updateRenderObject(BuildContext context, RenderWorld renderObject) {
    renderObject
      ..signals = signals
      ..camera = camera
      ..roots = roots
      ..washColor = Theme.of(context).colorScheme.surface;
  }
}

/// What a [RenderWorld] knows about one child: the actor it draws and
/// where that actor stands now.
class WorldParentData extends ContainerBoxParentData<RenderBox> {
  /// The actor the child draws.
  Actor? actor;

  /// How far the actor is there, from 0 to 1.
  double presence = 0;

  /// How far the actor is covered with the colour of the page, from 0 to 1
  /// ([TransitionProperties.wash]).
  double wash = 0;

  /// How much of the actor shows: as much as it is there, less what its
  /// wash covers.
  double get _visibility =>
      presence.clamp(0.0, 1.0) * (1 - wash.clamp(0.0, 1.0));

  /// Where the actor is drawn in the box of its parent, or in the world.
  Rect rect = Rect.zero;

  /// The actor's extra move about the centre of its box, or null for none:
  /// its [Actor.transform] and the transform of its [Actor.transition].
  Matrix4? transform;

  /// Where the actor is on its way in, drawn for the size it is laid out
  /// at, or null when it is at rest.
  Arrival? _arrival;

  /// How far the actor is drawn off its box while it arrives with its
  /// group, as its place says ([ListSpot]).
  Offset _spread = Offset.zero;

  /// The place the actor's [Actor.box] named last, or null to fill its
  /// parent.
  Place? _place;

  /// Whether [_place] names a slot, so where it is can change without any
  /// signal changing.
  bool _live = false;

  /// Whether [_place] names a slot that nothing in the world shows.
  bool _missing = false;

  /// The size the child was laid out at.
  Size _size = Size.zero;

  /// The size the view wants to be in its parent's box, for a place that
  /// it sizes itself ([SizedByView]).
  Size _natural = Size.zero;

  /// The size the actor is drawn at: [_size], unless its slot is drawn at
  /// another size than it is laid out at, as on a page that scales in.
  Size _drawn = Size.zero;

  /// Whether a slot is being looked up for this child, which guards
  /// against a slot inside the view of the actor that stands in it.
  bool _resolving = false;

  /// Whether the child is in the middle of its layout, so a room inside
  /// its own view cannot lay it out again.
  bool _layingOut = false;

  /// The child of the actor's parent, or null when it stands in the world.
  RenderBox? _parent;

  /// The actor the actor stands in as its place said last, see
  /// [Actor.standsIn].
  Actor? _standsIn;

  /// Whether the actor stands in none of the world's roots, such as in a
  /// parent that is not on stage, so the world does not draw it.
  bool _apart = false;

  /// The children of the actors that stand in this one, in paint order.
  List<RenderBox> _children = const [];

  /// Where the child is among all children in paint order.
  int _paintIndex = 0;

  /// What the actor and the actors in it cover, in the coordinates of its
  /// parent, as of the last paint.
  Rect _reach = Rect.zero;

  /// The layer a child whose place names a slot is drawn in.
  final _liveLayer = LayerHandle<_LiveLayer>();

  /// The box of the slot the actor stands in that draws it, in its page's
  /// paint order ([SlotDepth.inPage]), or null when the world draws it.
  RenderSlotBox? _drawnBy;

  final _presenceWatch = _Watch();
  final _placeWatch = _Watch();
  final _moveWatch = _Watch();

  /// Whether the actor is drawn stretched from [_size] to [_drawn].
  bool get _stretched => _drawn != _size;

  /// Whether the actor is drawn moved about its box, by a transform or on
  /// its way in.
  bool get _moved =>
      transform != null || _arrival != null || _spread != Offset.zero;

  /// Whether there is a place to draw the actor at.
  bool get _drawable => !_missing && _fits(_drawn);

  /// From the coordinates of the actor's own box to those of its parent.
  Matrix4 get toParent => _toBox(rect.topLeft, _drawn);

  /// Whether the actor can be drawn in a box of [drawn]: a view laid out
  /// at no size cannot be stretched to one.
  bool _fits(Size drawn) => drawn == _size || !_size.isEmpty;

  /// From the coordinates of the actor's own box to those of whoever draws
  /// it with its corner at [corner], stretched to [drawn].
  Matrix4 _toBox(Offset corner, Size drawn) {
    final matrix = Matrix4.translationValues(corner.dx, corner.dy, 0);
    if (drawn != _size) {
      matrix.scaleByDouble(
        drawn.width / _size.width,
        drawn.height / _size.height,
        1,
        1,
      );
    }
    if (_spread != Offset.zero) {
      matrix.translateByDouble(_spread.dx, _spread.dy, 0, 1);
    }
    final move = transform;
    if (move != null) {
      final centre = _size.center(Offset.zero);
      matrix
        ..translateByDouble(centre.dx, centre.dy, 0, 1)
        ..multiply(move)
        ..translateByDouble(-centre.dx, -centre.dy, 0, 1);
    }
    final arrival = _arrival;
    if (arrival != null) matrix.multiply(arrival.transformFor(_size));
    return matrix;
  }

  /// Stands the actor where [standing] says, at the size it is laid out at
  /// now.
  void _stand(_Standing standing) {
    rect = standing.rect;
    offset = standing.rect.topLeft;
    _drawn = standing.drawn;
    _spread = standing.spread;
  }

  void _stopWatching() {
    _presenceWatch.cancel();
    _placeWatch.cancel();
    _moveWatch.cancel();
  }

  @override
  void detach() {
    _stopWatching();
    _liveLayer.layer = null;
    _drawnBy = null;
    super.detach();
  }
}

/// Where a [Place] is in a world now: the rect an actor is drawn in, in the
/// coordinates of its parent, and the size its view is laid out at.
@immutable
class _Standing {
  const _Standing(
    this.rect,
    this.size, {
    this.scaled = false,
    this.spread = Offset.zero,
  });

  /// Where the actor is drawn.
  final Rect rect;

  /// How far the actor is drawn off [rect] while it arrives with its
  /// group ([ListSpot]), without its box moving.
  final Offset spread;

  /// The size the view is laid out at.
  final Size size;

  /// Whether [rect] has another size than [size], as a slot has on a page
  /// that is drawn scaled.
  final bool scaled;

  /// The size the actor is drawn at.
  Size get drawn => scaled ? rect.size : size;

  _Standing shift(Offset offset) =>
      _Standing(rect.shift(offset), size, scaled: scaled, spread: spread);

  /// [t] of the way from this standing to [to], straight or with its
  /// middle along an [arc] ([MaterialPointArcTween]).
  _Standing towards(_Standing to, double t, {bool arc = false}) {
    final straight = Rect.lerp(rect, to.rect, t)!;
    return _Standing(
      arc
          ? Rect.fromCenter(
              center: MaterialPointArcTween(
                begin: rect.center,
                end: to.rect.center,
              ).transform(t),
              width: straight.width,
              height: straight.height,
            )
          : straight,
      Size.lerp(size, to.size, t)!,
      scaled: scaled || to.scaled,
      spread: Offset.lerp(spread, to.spread, t)!,
    );
  }
}

/// Draws what is in it where [resolve] says at the moment the frame is put
/// together, after every layout and every paint of that frame. So an actor
/// in a slot is drawn where the slot is in that same frame, whatever moved
/// the slot, without this world being painted again.
class _LiveLayer extends ContainerLayer {
  /// From this layer's coordinates to those of the layer it is in, or null
  /// when there is nowhere to draw.
  Matrix4? Function()? resolve;

  Matrix4? _transform;

  @override
  bool get alwaysNeedsAddToScene => true;

  @override
  void addToScene(ui.SceneBuilder builder) {
    final transform = _transform = resolve?.call();
    if (transform == null) {
      engineLayer = null;
      return;
    }
    engineLayer = builder.pushTransform(
      transform.storage,
      oldLayer: engineLayer as ui.TransformEngineLayer?,
    );
    addChildrenToScene(builder);
    builder.pop();
  }

  @override
  void applyTransform(Layer? child, Matrix4 transform) {
    switch (_transform) {
      case final own?:
        transform.multiply(own);
      case null:
        transform.setZero();
    }
  }

  @override
  bool findAnnotations<S extends Object>(
    AnnotationResult<S> result,
    Offset localPosition, {
    required bool onlyFirst,
  }) {
    final transform = _transform;
    if (transform == null) return false;
    final inverse = Matrix4.tryInvert(transform);
    if (inverse == null) return false;
    return super.findAnnotations(
      result,
      MatrixUtils.transformPoint(inverse, localPosition),
      onlyFirst: onlyFirst,
    );
  }
}

/// Draws what [paint] says at the moment the frame is put together, after
/// every layout and every paint of that frame.
class _CoverLayer extends Layer {
  _CoverLayer(this.paint);

  final void Function(Canvas canvas) paint;

  @override
  bool get alwaysNeedsAddToScene => true;

  @override
  void addToScene(ui.SceneBuilder builder) {
    final recorder = ui.PictureRecorder();
    paint(Canvas(recorder));
    final picture = recorder.endRecording();
    builder.addPicture(Offset.zero, picture);
    picture.dispose();
  }

  @override
  bool findAnnotations<S extends Object>(
    AnnotationResult<S> result,
    Offset localPosition, {
    required bool onlyFirst,
  }) => false;
}

/// The subscriptions to the signals one value was read from.
class _Watch {
  final _subscriptions = <Signal, SignalSubscription>{};

  /// Listens to exactly [read] in [signals], calling [changed] when one of
  /// them changes.
  void follow(Signals signals, Set<Signal> read, VoidCallback changed) {
    _subscriptions.removeWhere((signal, subscription) {
      if (read.contains(signal)) return false;
      subscription.cancel();
      return true;
    });
    for (final signal in read) {
      _subscriptions.putIfAbsent(
        signal,
        () => signals.listen<Object?>(signal, (_, _) => changed()),
      );
    }
  }

  void cancel() {
    for (final subscription in _subscriptions.values) {
      subscription.cancel();
    }
    _subscriptions.clear();
  }
}

/// Lays out and paints the actors of a [World], reading where they stand
/// from [signals] itself.
///
/// Every child draws one actor, named in its [WorldParentData]; the order
/// of the children is the order the actors entered. Each actor is laid out
/// at the size of its box, also while it is gone, so sizes measured from
/// its layout exist before it shows. Painting, hit testing and
/// [applyPaintTransform] all follow the camera, the box of every actor
/// above a child and their moves.
///
/// It listens to the presence of every actor, the camera, and the signals
/// [Actor.box] and [Actor.transform] read. A change marks it for paint,
/// or for layout when the size of a box changed.
///
/// A [Slot] is where a [RenderSlotBox] in the view of one of its actors
/// shows it. An actor whose place names a slot:
///
/// * is laid out at the size of the slot's room in the layout that gives
///   the room its size: the room lays the view out when it is laid out
///   itself ([slotBoxLaidOut]), also when its page lays itself out without
///   this world. So in every frame the view is as large as its room,
///   whichever of the two changed, and no frame is asked for;
/// * is drawn where the slot is at the moment the frame is put together,
///   so it follows a page that slides, scales or lays itself out again
///   without any signal of the actor changing and without a frame being
///   asked for;
/// * is drawn scaled onto the slot's box when the page is drawn scaled, as
///   one picture with the page;
/// * is not drawn, and takes no hits, while a slot it names is shown
///   nowhere in this world.
///
/// Who draws an actor follows from its place and the box that shows it,
/// never from anything measured: an actor that stands in the world itself,
/// whose place is a [Slot] itself and whose box is [SlotDepth.inPage], is
/// drawn by that box ([paintStanding]), in the picture and the paint order
/// of the view the box is in. This world leaves it out of its own
/// painting, hit testing and [visitPainted], and the box takes all three
/// over. Every other actor is drawn by this world, pages first and then by
/// [Actor.order]. A change of such an actor's presence or move paints the
/// box again, not this world and not the page.
class RenderWorld extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, WorldParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, WorldParentData> {
  /// Creates the render object of a world that reads where actors stand from [signals].
  RenderWorld({
    required Signals signals,
    Signal<Rect>? camera,
    List<Actor>? roots,
    Color washColor = const Color(0x00000000),
  }) : _signals = signals,
       _camera = camera,
       _namedRoots = roots,
       _washColor = washColor;

  /// The colour of the page, which covers a washed actor
  /// ([TransitionProperties.wash]).
  Color get washColor => _washColor;
  Color _washColor;
  set washColor(Color value) {
    if (value == _washColor) return;
    _washColor = value;
    markNeedsPaint();
  }

  /// The actors this world shows as its roots, or null for every actor
  /// that stands in the world itself. An actor that stands in none of them
  /// is not drawn.
  List<Actor>? get roots => _namedRoots;
  List<Actor>? _namedRoots;
  set roots(List<Actor>? value) {
    if (const ListEquality<Actor>().equals(_namedRoots, value)) return;
    _namedRoots = value;
    markNeedsLayout();
  }

  /// The signals the actors are read from.
  Signals get signals => _signals;
  Signals _signals;
  set signals(Signals value) {
    if (identical(_signals, value)) return;
    _stopWatching();
    _signals = value;
    _watchCamera();
    markNeedsLayout();
  }

  /// The rect of world coordinates that fills this box, or null for its
  /// own size from the origin.
  Signal<Rect>? get camera => _camera;
  Signal<Rect>? _camera;
  set camera(Signal<Rect>? value) {
    if (_camera == value) return;
    _camera = value;
    _watchCamera();
    markNeedsPaint();
  }

  final _cameraWatch = _Watch();

  /// The children of the actors that stand in the world itself, in paint
  /// order.
  List<RenderBox> _roots = const [];

  static WorldParentData _data(RenderBox child) =>
      child.parentData! as WorldParentData;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! WorldParentData) {
      child.parentData = WorldParentData();
    }
  }

  // An actor that fades is drawn in a layer of its own.
  @override
  bool get alwaysNeedsCompositing => firstChild != null;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _watchCamera();
    // Layout reads every actor again and listens to what it read.
    markNeedsLayout();
  }

  @override
  void detach() {
    _stopWatching();
    super.detach();
  }

  void _stopWatching() {
    _cameraWatch.cancel();
    for (var child = firstChild; child != null; child = childAfter(child)) {
      _data(child)._stopWatching();
    }
  }

  void _watchCamera() {
    if (!attached) return;
    _cameraWatch.follow(signals, {?camera}, markNeedsPaint);
  }

  /// The part of the world that fills this box.
  Rect get _view => switch (camera) {
    final camera? => signals.read(camera),
    null => Offset.zero & size,
  };

  /// From world coordinates to this box, or null when the camera shows
  /// nothing.
  Matrix4? get _fromWorld {
    final view = _view;
    if (view.isEmpty || !view.isFinite) return null;
    return Matrix4.diagonal3Values(
      size.width / view.width,
      size.height / view.height,
      1,
    )..translateByDouble(-view.left, -view.top, 0, 1);
  }

  /// Whether [child] is still one of this world's and stands in one of its
  /// roots, which a signal that changes just after the child left may ask.
  bool _draws(RenderBox child) => _holds(child) && !_data(child)._apart;

  /// Whether [child] is still one of this world's.
  bool _holds(RenderBox child) => attached && child.parent == this;

  /// A child that stands apart is not laid out or drawn, so it has no
  /// semantics either.
  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    for (final child in getChildrenAsList()) {
      if (!_data(child)._apart) visitor(child);
    }
  }

  /// The boxes that show each slot in the view of one of this world's
  /// actors.
  final _slotBoxes = <Slot, List<RenderSlotBox>>{};

  /// Tells this world that [box], in the view of one of its actors, shows
  /// [slot]. A [RenderSlotBox] calls it when it joins the render tree, or
  /// starts showing another slot.
  void addSlotBox(Slot slot, RenderSlotBox box) {
    _slotBoxes.putIfAbsent(slot, () => []).add(box);
    _roomsChanged(slot);
    _assignBoxes();
  }

  /// Tells this world that [box] no longer shows [slot].
  void removeSlotBox(Slot slot, RenderSlotBox box) {
    final boxes = _slotBoxes[slot];
    if (boxes == null) return;
    boxes.remove(box);
    if (boxes.isEmpty) _slotBoxes.remove(slot);
    _roomsChanged(slot);
    _assignBoxes();
  }

  /// Lays this world out when the boxes that show [slot] changed so that
  /// an actor is no longer as large as its room: another box counts now,
  /// and no box was laid out to say so ([slotBoxLaidOut]).
  ///
  /// A box that joins is laid out after this and one that leaves takes its
  /// room with it, so this finds something only when a box that was laid
  /// out starts showing another slot, or when the upper of two boxes that
  /// show one slot leaves.
  void _roomsChanged(Slot slot) {
    for (var child = firstChild; child != null; child = childAfter(child)) {
      final data = _data(child);
      if (!_draws(child) || !_names(data._place, slot)) continue;
      final room = _roomOf(data._place, data._parent, data._natural);
      if (room == null || room == data._size) continue;
      markNeedsLayout();
      return;
    }
  }

  /// Tells this world that [box] was laid out, so the room of its slot may
  /// be new or have another size. A [RenderSlotBox] calls it at the end of
  /// its layout.
  ///
  /// Every actor whose place names that slot is laid out here, at the size
  /// of its room as it is now, with the actors that stand in it. This is
  /// what keeps a view and its room the same size in every frame: a page
  /// is laid out without its world whenever only the page changed, and the
  /// box is laid out in every layout that can change its size. So the view
  /// is laid out again within the layout that changed the room, whether
  /// this world started it or the page did.
  void slotBoxLaidOut(RenderSlotBox box) {
    // The view the box is in is being laid out, as is every view between
    // it and whoever started this layout.
    final host = _hostOf(box);
    final hostData = host == null ? null : _data(host);
    final hostWasLaidOut = hostData?._layingOut ?? false;
    hostData?._layingOut = true;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      if (_names(_data(child)._place, box.slot)) _settle(child);
    }
    hostData?._layingOut = hostWasLaidOut;
    _assignBoxes();
  }

  /// Tells this world that [box] draws the actor in its slot at another
  /// [RenderSlotBox.slotDepth], so who draws that actor may have changed.
  /// A [RenderSlotBox] calls it.
  void slotDepthChanged(RenderSlotBox box) => _assignBoxes();

  /// The box that draws the actor of [child] in its page's paint order, or
  /// null when this world draws it: the box that shows the slot the actor
  /// stands in, when that box is [SlotDepth.inPage] and the actor stands in
  /// the world itself.
  RenderSlotBox? _boxDrawing(RenderBox child) {
    final data = _data(child);
    final place = data._place;
    if (place is! Slot || data._parent != null) return null;
    final box = _shownBox(place);
    if (box == null || box.slotDepth != SlotDepth.inPage) return null;
    // A box in the view of the actor itself, or of an actor that stands in
    // it, would draw the actor inside its own picture.
    // The parents are those of the last layout, so the walk ends at one
    // this world has dropped since.
    for (
      var host = _hostOf(box);
      host != null && _holds(host);
      host = _data(host)._parent
    ) {
      if (host == child) return null;
    }
    return box;
  }

  /// Works out again who draws every actor that stands in the world
  /// itself, and paints again whoever starts or stops drawing one.
  void _assignBoxes() => _roots.where(_draws).forEach(_assignBox);

  void _assignBox(RenderBox child) {
    final data = _data(child);
    final box = _boxDrawing(child);
    final before = data._drawnBy;
    if (identical(box, before)) return;
    data._drawnBy = box;
    if (before != null && before.attached) before.markNeedsPaint();
    box?.markNeedsPaint();
    markNeedsPaint();
  }

  /// The actors [box] draws, in paint order.
  Iterable<RenderBox> _standingIn(RenderSlotBox box) => _roots.where(
    (child) => _draws(child) && identical(_data(child)._drawnBy, box),
  );

  /// Paints again the picture the actor of [child] is in: that of the box
  /// that draws the actor it stands in, or this world's.
  void _markPainted(RenderBox child) {
    var root = child;
    while (true) {
      final parent = _data(root)._parent;
      if (parent == null || !_draws(parent)) break;
      root = parent;
    }
    final box = _data(root)._drawnBy;
    if (box != null && box.attached) {
      box.markNeedsPaint();
    } else {
      markNeedsPaint();
    }
  }

  /// The box that shows [slot], or null when none that is laid out does.
  /// Of several, the one in the actor drawn last counts.
  RenderSlotBox? _shownBox(Slot slot) {
    final boxes = _slotBoxes[slot];
    if (boxes == null) return null;
    RenderSlotBox? top;
    var topIndex = -1;
    for (final box in boxes) {
      if (box.room == null) continue;
      final host = _hostOf(box);
      if (host == null) continue;
      final index = _data(host)._paintIndex;
      if (index >= topIndex) {
        top = box;
        topIndex = index;
      }
    }
    return top;
  }

  /// The child of this world whose view [box] is in, or null for a box
  /// whose view has just left this world.
  RenderBox? _hostOf(RenderObject box) {
    RenderObject? view = box;
    while (view != null && view.parent != this) {
      view = view.parent;
    }
    return view as RenderBox?;
  }

  /// Whether where [place] is can change without any signal of its actor
  /// changing, because it names a slot or another actor. Such a place is
  /// looked up again when the frame is put together.
  static bool _isLive(Place? place) => switch (place) {
    null || FillPlace() || RectPlace() || LaidOutPlace() || ListSpot() => false,
    Slot() || BesidePlace() || ViewPlace() => true,
    ShiftedPlace(:final place) || InsidePlace(:final place) => _isLive(place),
    // A move from one parent to another heads from where one is to where
    // the other is, which can change without a signal of the actor.
    BetweenPlaces(:final from, :final to) =>
      _isLive(from) ||
          _isLive(to) ||
          !identical(Place.parentOf(from), Place.parentOf(to)),
  };

  /// Whether the view of an actor at [place] sizes itself, at either end of
  /// a move.
  static bool _sizedByView(Place? place) => switch (place) {
    SizedByView() => true,
    ShiftedPlace(:final place) ||
    InsidePlace(:final place) => _sizedByView(place),
    BetweenPlaces(:final from, :final to) =>
      _sizedByView(from) || _sizedByView(to),
    _ => false,
  };

  /// Whether where [place] is depends on where [slot] is.
  static bool _names(Place? place, Slot slot) => switch (place) {
    null || FillPlace() || RectPlace() || SizedByView() => false,
    Slot() => identical(place, slot),
    ShiftedPlace(:final place) ||
    InsidePlace(:final place) => _names(place, slot),
    BetweenPlaces(:final from, :final to) =>
      _names(from, slot) || _names(to, slot),
  };

  /// The size of the box of [parent], or of the world without one.
  Size _boxOf(RenderBox? parent) => parent == null ? size : _data(parent)._size;

  /// How large the view of an actor at [place] is laid out, for an actor
  /// that stands in [parent], or in the world without one, and whose view
  /// wants to be [natural] when it sizes itself: the size of the place,
  /// which for a slot is that of its room. Null when the place names a slot
  /// that is not shown.
  ///
  /// It reads no layout but what the rooms recorded, so it can be asked in
  /// the middle of any layout, and it is the size [_resolve] gives.
  Size? _roomOf(Place? place, RenderBox? parent, Size natural) =>
      switch (place) {
        null || FillPlace() => _boxOf(parent),
        RectPlace(:final rect) => rect.size,
        SizedByView() => natural,
        Slot() => _shownBox(place)?.room,
        ShiftedPlace(:final place) => _roomOf(place, parent, natural),
        InsidePlace(parent: final inside, :final place) => switch (_childFor(
          inside,
        )) {
          (final host, true) => _roomOf(place, host, natural),
          _ => null,
        },
        BetweenPlaces(:final from, :final to, :final t) => switch ((
          _roomOf(from, parent, natural),
          _roomOf(to, parent, natural),
        )) {
          (final start?, final end?) => Size.lerp(start, end, t),
          _ => null,
        },
      };

  /// Where [place] is now for an actor that stands in [parent], or in the
  /// world without one, and whose view is laid out at [own]. Null when it
  /// names a slot that is not shown or an anchor that is not drawn here.
  ///
  /// This is the one resolver of every place: a slot, a rect, a point, an
  /// alignment, a node of a graph and a place beside another actor, alone
  /// or on the way between two of them.
  _Standing? _resolve(Place? place, RenderBox? parent, Size own) {
    switch (place) {
      case null || FillPlace():
        final room = _boxOf(parent);
        return _Standing(Offset.zero & room, room);
      case RectPlace(:final rect):
        return _Standing(rect, rect.size);
      case LaidOutPlace():
        return _Standing(place.cornerIn(_boxOf(parent), own) & own, own);
      case ListSpot():
        return _resolveListSpot(place, parent, own);
      case BesidePlace():
        final box = _anchorBox(place.anchor, parent);
        if (box == null) return null;
        return _Standing(place.cornerFor(box, own) & own, own);
      case ViewPlace():
        final corner = parent == null ? null : place.cornerIn(parent, own);
        return corner == null ? null : _Standing(corner & own, own);
      case Slot():
        return _resolveSlot(place, parent);
      case ShiftedPlace(:final place, :final offset):
        return _resolve(place, parent, own)?.shift(offset);
      case InsidePlace(parent: final inside, :final place):
        final (host, drawn) = _childFor(inside);
        if (!drawn) return null;
        if (identical(host, parent)) return _resolve(place, parent, own);
        // One end of a move from one parent to another: where the place is
        // in its own parent, seen from where the actor stands on its way.
        final there = _resolve(place, host, own);
        final across = _across(host, parent);
        if (there == null || across == null) return null;
        final moved = MatrixUtils.getAsTranslation(across);
        if (moved != null) return there.shift(moved);
        return _Standing(
          MatrixUtils.transformRect(across, there.rect),
          there.size,
          scaled: true,
          spread: there.spread,
        );
      case BetweenPlaces(:final from, :final to, :final t, :final arc):
        final start = _resolve(from, parent, own);
        final end = _resolve(to, parent, own);
        if (start == null || end == null) return null;
        return start.towards(end, t, arc: arc);
    }
  }

  /// The child that draws [actor], and whether there is one: null and true
  /// for the world itself, which a null [actor] names.
  (RenderBox?, bool) _childFor(Actor? actor) {
    if (actor == null) return (null, true);
    final child = _childOf[actor];
    if (child == null || !_draws(child)) return (null, false);
    return (child, true);
  }

  /// From the coordinates of the box of [from] to those of the box of
  /// [to], where null is the world itself, as they were drawn last. Null
  /// when the world draws nowhere.
  Matrix4? _across(RenderBox? from, RenderBox? to) {
    final fromWorld = _fromWorld;
    if (fromWorld == null) return null;
    final toWorld = Matrix4.tryInvert(fromWorld);
    if (toWorld == null) return null;
    Matrix4 inWorld(RenderBox? box) =>
        box == null ? Matrix4.identity() : toWorld * box.getTransformTo(this);
    final back = Matrix4.tryInvert(inWorld(to));
    if (back == null) return null;
    return back..multiply(inWorld(from));
  }

  /// Where [anchor] stands now in the box of [parent], or null when it is
  /// not drawn in that box.
  /// Where item [ListSpot.index] of [spot]'s list stands for a view laid
  /// out at [own], from the sizes the other items of the list want in the
  /// same parent in this layout. See [ListSpot].
  _Standing _resolveListSpot(ListSpot spot, RenderBox? parent, Size own) {
    final box = _boxOf(parent);
    final axis = spot.axis;
    double along(Size size) => switch (axis) {
      Axis.horizontal => size.width,
      Axis.vertical => size.height,
    };
    double across(Size size) => switch (axis) {
      Axis.horizontal => size.height,
      Axis.vertical => size.width,
    };
    final sizes = [
      for (final (index, item) in spot.items.indexed)
        if (index == spot.index) own else _naturalOf(item, parent),
    ];

    var shares = 0.0;
    var taken = 0.0;
    for (final (index, size) in sizes.indexed) {
      if (size == null) continue;
      shares += spot.rooms[index];
      taken += spot.rooms[index] * along(size);
    }
    final gap = (along(box) - taken) / (shares + 1);

    final centres = <double>[];
    var start = gap;
    var corner = Offset.zero;
    for (final (index, size) in sizes.indexed) {
      final share = size == null ? 0.0 : spot.rooms[index];
      final extent = size == null ? 0.0 : along(size);
      final at = start + (share - 1) * extent / 2;
      if (index == spot.index) {
        final side = (across(box) - across(own)) / 2;
        corner = switch (axis) {
          Axis.horizontal => Offset(at, side),
          Axis.vertical => Offset(side, at),
        };
      }
      centres.add(at + extent / 2);
      start += share * (extent + gap);
    }

    final arrival = spot.arrival;
    final entrance = arrival.entrance;
    final first = centres[arrival.first];
    final anchor = first + (centres[arrival.last] - first) * entrance.anchor;
    final spread =
        entrance.spread * arrival.away(own) * (centres[spot.index] - anchor);
    return _Standing(
      corner & own,
      own,
      spread: switch (axis) {
        Axis.horizontal => Offset(spread, 0),
        Axis.vertical => Offset(0, spread),
      },
    );
  }

  /// The size the view of [actor] wants in the box of [parent], as it was
  /// last laid out ([_layOutList]), or null when the actor is not drawn
  /// there.
  Size? _naturalOf(Actor actor, RenderBox? parent) {
    final child = _childOf[actor];
    if (child == null || !_draws(child)) return null;
    final data = _data(child);
    if (data._parent != parent) return null;
    return data._natural;
  }

  /// The spot in a list that [place] names, or null for a place of any
  /// other kind.
  static ListSpot? _spotIn(Place? place) => switch (place) {
    ListSpot() => place,
    ShiftedPlace(:final place) || InsidePlace(:final place) => _spotIn(place),
    _ => null,
  };

  /// Lays out the views of the other items of [spot]'s list in the box of
  /// [parent] at the size they want, so the spot is worked out from the
  /// sizes of this layout.
  void _layOutList(ListSpot spot, RenderBox? parent) {
    for (final (index, item) in spot.items.indexed) {
      if (index == spot.index) continue;
      final child = _childOf[item];
      if (child == null || !_draws(child)) continue;
      final data = _data(child);
      if (data._parent != parent || data._layingOut) continue;
      child.layout(BoxConstraints.loose(_boxOf(parent)), parentUsesSize: true);
    }
  }

  Rect? _anchorBox(Actor anchor, RenderBox? parent) {
    final child = _childOf[anchor];
    if (child == null || !_draws(child)) return null;
    final data = _data(child);
    if (data._parent != parent) return null;
    if (data._resolving) {
      throw FlutterError(
        "The places of ${anchor.name} and the actors beside it name each "
        "other in a circle.",
      );
    }
    data._resolving = true;
    try {
      return _resolve(data._place, parent, data._size)?.rect;
    } finally {
      data._resolving = false;
    }
  }

  /// The child that draws every actor of this world, as of the last layout.
  Map<Actor, RenderBox> _childOf = const {};

  /// Where [actor] stands now, in the coordinates of [asker], a render
  /// object inside the view of one of this world's actors: the box it is
  /// laid out in, without its transition or its own move. Null when the
  /// actor is not drawn here.
  ///
  /// For what paints from where actors stand, such as the cables between
  /// computers: call it while painting and [follow] this world, so it paints
  /// again whenever an actor moved.
  Rect? rectOf(Actor actor, RenderObject asker) {
    final child = _childOf[actor];
    if (child == null || !_draws(child)) return null;
    final data = _data(child);
    _follow(child);
    if (!data._drawable) return null;
    final parent = data._parent;
    final Matrix4? toHere;
    if (parent == null) {
      toHere = _fromWorld;
    } else {
      toHere = parent.getTransformTo(this);
    }
    if (toHere == null) return null;
    final fromHere = Matrix4.tryInvert(asker.getTransformTo(this));
    if (fromHere == null) return null;
    return MatrixUtils.transformRect(fromHere..multiply(toHere), data.rect);
  }

  final _followers = <RenderObject>{};

  /// Paints [follower] again whenever an actor of this world moved, until
  /// [unfollow].
  void follow(RenderObject follower) => _followers.add(follower);

  /// Stops painting [follower] again when actors move.
  void unfollow(RenderObject follower) => _followers.remove(follower);

  void _actorsMoved() {
    for (final follower in _followers) {
      if (follower.attached) follower.markNeedsPaint();
    }
  }

  /// The world that draws the view [object] is in, or null outside one.
  static RenderWorld? around(RenderObject object) {
    for (var parent = object.parent; parent != null; parent = parent.parent) {
      if (parent is RenderWorld) return parent;
    }
    return null;
  }

  _Standing? _resolveSlot(Slot slot, RenderBox? parent) {
    final box = _shownBox(slot);
    if (box == null) return null;
    final Matrix4 fromSlot;
    if (parent != null) {
      fromSlot = box.getTransformTo(parent);
    } else {
      final fromWorld = _fromWorld;
      if (fromWorld == null) return null;
      final toHere = slot.steady
          ? _steadyTransform(box)
          : box.getTransformTo(this);
      fromSlot = fromWorld.isIdentity()
          ? toHere
          : (Matrix4.inverted(fromWorld)..multiply(toHere));
    }
    // A slot that is only moved keeps its exact size: working it out from
    // the corners of a moved rect would lose a fraction of it.
    final room = box.room!;
    final moved = MatrixUtils.getAsTranslation(fromSlot);
    if (moved != null) return _Standing(moved & room, room);
    return _Standing(
      MatrixUtils.transformRect(fromSlot, Offset.zero & room),
      room,
      scaled: true,
    );
  }

  /// From [box] to this world as if the actor whose view it is in, such as
  /// a page, stood at rest: where that actor stands, without its own move
  /// or its transition, such as the turn a page enters with.
  Matrix4 _steadyTransform(RenderSlotBox box) {
    final host = _hostOf(box)!;
    final data = _data(host);
    final parent = data._parent;
    final toParent = parent == null ? _fromWorld! : parent.getTransformTo(this);
    return toParent.clone()
      ..translateByDouble(data.rect.left, data.rect.top, 0, 1)
      ..multiply(box.getTransformTo(host));
  }

  /// Reads the place of the actor of [child] from the signals and listens
  /// to the signals it read.
  void _readPlace(RenderBox child) {
    final data = _data(child);
    final reader = DerivedSignals(signals: signals);
    final named = _namedRoots?.contains(data.actor) ?? false;
    final read = data.actor!.box(reader);
    // A root this world names stands in this world, whatever parent its
    // place names.
    final place = named ? _inThisWorld(read) : read;
    data
      .._place = place
      .._standsIn = data.actor!.standsIn(reader)
      .._live = _isLive(place)
      .._placeWatch.follow(
        signals,
        reader.dependencies,
        () => _placeChanged(child),
      );
  }

  /// [place] with every parent it names left out, so it stands in this
  /// world.
  static Place _inThisWorld(Place place) => switch (place) {
    InsidePlace(:final place) => _inThisWorld(place),
    ShiftedPlace(:final place, :final offset) => ShiftedPlace(
      _inThisWorld(place),
      offset,
    ),
    BetweenPlaces(:final from, :final to, :final t, :final arc) =>
      BetweenPlaces(_inThisWorld(from), _inThisWorld(to), t, arc: arc),
    _ => place,
  };

  void _placeChanged(RenderBox child) {
    if (!_holds(child)) return;
    final data = _data(child);
    final wasLive = data._live;
    final wasSizedByView = _sizedByView(data._place);
    final parent = data._standsIn;
    _readPlace(child);
    if (!identical(parent, data._standsIn) || _spotIn(data._place) != null) {
      // It stands in another actor now: layout links it there. A spot in a
      // list is worked out from the sizes of the other items, which only
      // layout has.
      markNeedsLayout();
      return;
    }
    if (data._apart) return;
    final room = _roomOf(data._place, data._parent, data._natural);
    if ((room != null && room != data._size) ||
        wasSizedByView != _sizedByView(data._place)) {
      markNeedsLayout();
      return;
    }
    final standing = _resolve(data._place, data._parent, data._size);
    final changed =
        wasLive != data._live ||
        data._missing != (standing == null) ||
        (standing != null && standing.rect != data.rect);
    data._missing = standing == null;
    if (standing != null) data._stand(standing);
    _assignBox(child);
    if (changed) {
      _markPainted(child);
      _actorsMoved();
    }
  }

  /// Looks up again where the slot is that the place of [child] names,
  /// without laying [child] out: its view already is the size of its room,
  /// see [slotBoxLaidOut].
  void _follow(RenderBox child) {
    final data = _data(child);
    if (!data._live || data._resolving) return;
    data._resolving = true;
    final standing = _resolve(data._place, data._parent, data._size);
    data
      .._resolving = false
      .._missing = standing == null;
    if (standing != null) data._stand(standing);
  }

  void _readMove(RenderBox child) {
    final data = _data(child);
    final reader = DerivedSignals(signals: signals);
    final actor = data.actor!;
    final own = actor.transform(reader);
    final transition = reader.read(actor.transition.transform);
    final move = switch ((own, transition.isIdentity())) {
      (null, true) => null,
      (null, false) => transition,
      (final own?, true) => own,
      (final own?, false) => own.multiplied(transition),
    };
    final arrival = reader.read(actor.transition.arrival);
    data
      ..transform = move == null || move.isIdentity() ? null : move
      .._arrival = arrival.progress >= 1 ? null : arrival
      .._moveWatch.follow(signals, reader.dependencies, () {
        if (!_draws(child)) return;
        _readMove(child);
        _markPainted(child);
      });
  }

  void _readPresence(RenderBox child) {
    final data = _data(child);
    final presence = data.actor!.presence;
    final wash = data.actor!.transition.wash;
    data
      ..presence = signals.read(presence)
      ..wash = signals.read(wash)
      .._presenceWatch.follow(signals, {presence, wash}, () {
        if (!_draws(child)) return;
        data
          ..presence = signals.read(presence)
          ..wash = signals.read(wash);
        _markPainted(child);
      });
  }

  @override
  void performLayout() {
    size = Size(
      constraints.hasBoundedWidth ? constraints.maxWidth : constraints.minWidth,
      constraints.hasBoundedHeight
          ? constraints.maxHeight
          : constraints.minHeight,
    );
    // An actor that is laid out here before the view that shows its slot
    // is laid out again by the room, once that has its size of this pass
    // (slotBoxLaidOut), so the order of the actors does not matter.
    _roots = _arrange();
    _roots.forEach(_layoutActor);
    _assignBoxes();
    _actorsMoved();
  }

  /// Lays [child] and the actors in it out again at the sizes their places
  /// have now, without reading their signals again.
  void _settle(RenderBox child) {
    _standAndLayOut(child);
    _data(child)._children.forEach(_settle);
  }

  /// Lays [child] out at the size of its place. A child whose place names
  /// a slot that is not shown keeps the size it had.
  ///
  /// Where a place that names a slot is, is looked up when the actor is
  /// drawn ([_follow]): the page that shows the slot may still move it in
  /// this layout.
  void _standAndLayOut(RenderBox child) {
    final data = _data(child);
    if (data._layingOut || !_draws(child)) return;
    final place = data._place;
    final sizedByView = _sizedByView(place);
    data._layingOut = true;
    if (sizedByView) {
      // The view says how large it wants to be in its parent's box, as a
      // child of a stack does; a move to or from a room of another size
      // lays it out again at the size on the way.
      // The child reports the size it took in [_natural].
      child.layout(
        BoxConstraints.loose(_boxOf(data._parent)),
        parentUsesSize: true,
      );
    }
    if (_spotIn(place) case final spot?) _layOutList(spot, data._parent);
    final room = _roomOf(place, data._parent, data._natural);
    final before = (data.rect, data._size);
    if (room != null) data._size = room;
    if (data._live) {
      data._missing = room == null;
    } else {
      // A place that names what this world does not draw, such as a parent
      // or an anchor elsewhere, leaves the actor out, as an unshown slot
      // does.
      final standing = _resolve(place, data._parent, data._size);
      data._missing = standing == null;
      if (standing != null) data._stand(standing);
    }
    // A view that sizes itself moves when it is laid out at another size,
    // without any signal changing; whoever draws it, the world or the box
    // of a slot in a page, paints it again.
    if (before != (data.rect, data._size)) _markPainted(child);
    if (!sizedByView || data._size != data._natural) {
      child.layout(BoxConstraints.tight(data._size));
    }
    data._layingOut = false;
  }

  /// Reads the place of every child, links it to the child of the actor it
  /// stands in, and returns the children that stand in the world itself.
  /// A child that stands in none of the world's roots, such as in a parent
  /// that is not on stage, is left apart. Siblings are in paint order: by
  /// [Actor.order], and in the order of the children when that is the same.
  List<RenderBox> _arrange() {
    final children = getChildrenAsList();
    final boxes = _childOf = {
      for (final child in children) _data(child).actor!: child,
    };
    final named = _namedRoots?.toSet();
    final roots = <RenderBox>[];
    for (final child in children) {
      _data(child)._children = [];
      _readPlace(child);
    }
    bool apart(RenderBox child) {
      final seen = <RenderBox>{};
      for (RenderBox? at = child; at != null; at = _data(at)._parent) {
        if (!seen.add(at)) return true;
        final data = _data(at);
        if (data._standsIn == null) {
          return named != null && !named.contains(data.actor);
        }
        if (named != null && named.contains(data.actor)) return false;
        if (boxes[data._standsIn] == null) return true;
      }
      return true;
    }

    for (final child in children) {
      final data = _data(child);
      final root = named?.contains(data.actor) ?? false;
      data._parent = root ? null : boxes[data._standsIn];
    }
    for (final child in children) {
      final data = _data(child).._apart = apart(child);
      if (data._apart) continue;
      final parent = data._parent;
      (parent == null ? roots : _data(parent)._children).add(child);
    }
    int byOrder(RenderBox a, RenderBox b) =>
        _data(a).actor!.order.compareTo(_data(b).actor!.order);
    // A merge sort keeps actors with the same order as they entered.
    mergeSort(roots, compare: byOrder);
    for (final child in children) {
      mergeSort(_data(child)._children, compare: byOrder);
    }
    var painted = 0;
    void number(RenderBox child) {
      _data(child)._paintIndex = painted++;
      _data(child)._children.forEach(number);
    }

    roots.forEach(number);
    return roots;
  }

  void _layoutActor(RenderBox child) {
    _standAndLayOut(child);
    _readMove(child);
    _readPresence(child);
    _data(child)._children.forEach(_layoutActor);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final fromWorld = _fromWorld;
    if (fromWorld == null) return;
    _roots.forEach(_measureReach);
    final view = _view;
    if (fromWorld.isIdentity()) {
      _paintSiblings(context, offset, _roots, view);
    } else {
      context.pushTransform(
        needsCompositing,
        offset,
        fromWorld,
        (context, offset) => _paintSiblings(context, offset, _roots, view),
      );
    }
  }

  /// Works out what [child] and the actors in it cover, in the coordinates
  /// of its parent. Actors that are gone cover nothing.
  ///
  /// An actor whose place names a slot may be anywhere by the time the
  /// frame is put together, so it counts as reaching everywhere: it is
  /// never left out for being outside the camera.
  void _measureReach(RenderBox child) {
    final data = _data(child);
    _follow(child);
    var reach = Offset.zero & data._size;
    for (final inner in data._children) {
      _measureReach(inner);
      final innerData = _data(inner);
      if (innerData.presence > 0) {
        reach = reach.expandToInclude(innerData._reach);
      }
    }
    data._reach = data._live
        ? Rect.largest
        : MatrixUtils.transformRect(data.toParent, reach);
  }

  /// The [siblings] that this world paints, in paint order: all but those
  /// that are gone, outside [visible], fully covered by an opaque sibling
  /// drawn after them, or drawn by the box of the slot they stand in.
  /// [visible] is in the siblings' coordinates.
  List<RenderBox> _painted(List<RenderBox> siblings, Rect visible) {
    final covers = <Rect>[];
    final drawn = <RenderBox>[];
    for (final child in siblings.reversed) {
      final data = _data(child);
      if (data._drawnBy != null) continue;
      if (data.presence <= 0 || !data._reach.overlaps(visible)) continue;
      final seen = data._reach.intersect(visible);
      if (covers.any((cover) => cover.covers(seen))) continue;
      drawn.add(child);
      final hidesWhatIsBehind =
          data.actor!.opaque &&
          data.presence >= 1 &&
          !data._moved &&
          !data._live;
      if (hidesWhatIsBehind) covers.add(data.rect);
    }
    return drawn.reversed.toList();
  }

  /// What [visible], in the coordinates of the parent of [child], is in
  /// the coordinates of [child], or null when a move flattens the child to
  /// nothing, which leaves nothing to draw.
  Rect? _visibleIn(RenderBox child, Rect visible) {
    final data = _data(child);
    if (!data._moved && !data._stretched) {
      return visible.shift(-data.rect.topLeft);
    }
    final fromParent = Matrix4.tryInvert(data.toParent);
    return fromParent == null
        ? null
        : MatrixUtils.transformRect(fromParent, visible);
  }

  /// Calls [visit] for the view of every actor this world paints, in paint
  /// order, with how visible it is: its presence, less its wash
  /// ([TransitionProperties.wash]), times that of every actor it stands
  /// in. Actors that are gone, outside the camera
  /// or covered are left out, exactly as when painting, and so is an actor
  /// in a slot that is not shown.
  ///
  /// An actor that the box of its slot draws ([SlotDepth.inPage]) is left
  /// out too: it is part of the picture of the view that box is in, and
  /// [RenderSlotBox.visitPainted] visits it there.
  ///
  /// For whoever describes what the world shows without painting it, such
  /// as a layout check. An actor in a slot is where the slot is at the
  /// moment of the call, see [applyPaintTransform].
  void visitPainted(void Function(RenderBox view, double opacity) visit) {
    if (_fromWorld == null) return;
    _roots.forEach(_measureReach);
    _visitSiblings(_roots, _view, 1, visit);
  }

  void _visitSiblings(
    List<RenderBox> siblings,
    Rect visible,
    double opacity,
    void Function(RenderBox view, double opacity) visit,
  ) {
    for (final child in _painted(siblings, visible)) {
      final data = _data(child);
      if (!data._drawable) continue;
      final inside = _visibleIn(child, visible);
      if (inside == null) continue;
      final shown = opacity * data._visibility;
      visit(child, shown);
      _visitSiblings(data._children, inside, shown, visit);
    }
  }

  /// Calls [visit] for the view of every actor [box] draws and of the
  /// actors that stand in those, in paint order, with how visible each is
  /// in the box, as [visitPainted] counts it. A [RenderSlotBox] calls it.
  void visitStanding(
    RenderSlotBox box,
    void Function(RenderBox view, double opacity) visit,
  ) {
    for (final child in _standingIn(box)) {
      final data = _data(child);
      if (data.presence <= 0 || !data._fits(box.size)) continue;
      _measureReach(child);
      final shown = data._visibility;
      visit(child, shown);
      _visitSiblings(data._children, Rect.largest, shown, visit);
    }
  }

  /// Paints the [siblings] that show in [visible], which stand at [origin]
  /// on the canvas. [visible] is in the siblings' coordinates.
  void _paintSiblings(
    PaintingContext context,
    Offset origin,
    List<RenderBox> siblings,
    Rect visible,
  ) {
    for (final child in _painted(siblings, visible)) {
      _paintActor(context, origin, child, visible);
    }
  }

  /// Paints the view of [child] with its corner at [origin], the actors
  /// that stand in it over it, and the wash of the actor over all of them
  /// ([TransitionProperties.wash]): a washed actor is drawn whole, so it
  /// still covers what lies behind it.
  void _paintView(
    PaintingContext context,
    Offset origin,
    RenderBox child,
    Rect visible,
  ) {
    final data = _data(child);
    context.paintChild(child, origin);
    _paintSiblings(context, origin, data._children, visible);
    paintWash(context.canvas, origin & child.size, washColor, data.wash);
  }

  /// Paints [child] and the actors in it as one picture, so they fade
  /// together.
  void _paintActor(
    PaintingContext context,
    Offset origin,
    RenderBox child,
    Rect visible,
  ) {
    final data = _data(child);

    void paintPicture(PaintingContext context, Offset origin) {
      if (data._live) {
        _paintLive(context, origin, child);
        return;
      }
      if (!data._moved && !data._stretched) {
        _paintView(
          context,
          origin + data.rect.topLeft,
          child,
          visible.shift(-data.rect.topLeft),
        );
        return;
      }
      final inside = _visibleIn(child, visible);
      if (inside == null) return;
      context.pushTransform(needsCompositing, origin, data.toParent, (
        context,
        origin,
      ) {
        _paintView(context, origin, child, inside);
      });
    }

    if (data.presence >= 1) {
      paintPicture(context, origin);
    } else {
      context.pushOpacity(origin, (data.presence * 255).round(), paintPicture);
    }
  }

  /// Paints [child], whose place names a slot, and the actors in it in a
  /// layer that looks the slot up when the frame is put together. So the
  /// child is drawn where the slot is in this frame, also when what moved
  /// the slot did not paint this world again.
  void _paintLive(PaintingContext context, Offset origin, RenderBox child) {
    final data = _data(child);
    final layer = (data._liveLayer.layer ??= _LiveLayer())
      ..resolve = () {
        if (!_draws(child)) return null;
        _follow(child);
        if (!data._drawable) return null;
        return Matrix4.translationValues(origin.dx, origin.dy, 0)
          ..multiply(data.toParent);
      };
    context.pushLayer(
      layer,
      (context, offset) {
        _paintView(context, offset, child, Rect.largest);
        if (!_mayBeCovered(data._place)) return;
        context.addLayer(_CoverLayer((canvas) => _paintBefore(canvas, child)));
      },
      Offset.zero,
      childPaintBounds: Rect.largest,
    );
  }

  /// Whether the picture of a view can stand before an actor at [place].
  static bool _mayBeCovered(Place? place) => switch (place) {
    ViewPlace() => true,
    ShiftedPlace(:final place) ||
    InsidePlace(:final place) => _mayBeCovered(place),
    BetweenPlaces(:final from, :final to) =>
      _mayBeCovered(from) || _mayBeCovered(to),
    _ => false,
  };

  /// Draws on [canvas], in the coordinates of [child], what stands before
  /// its actor in the picture it is in ([ViewPlace.paintBefore]). On the way
  /// into such a picture or out of it, it shows as far as the actor is there.
  /// It reaches a little over the edge of the actor, whose soft outermost dots
  /// would stay in sight otherwise.
  void _paintBefore(Canvas canvas, RenderBox child) {
    if (!_draws(child)) return;
    final own = Offset.zero & child.size;

    void paint(Place? place, RenderBox? parent, double share) {
      if (share <= 0) return;
      switch (place) {
        case ViewPlace() when parent != null:
          final toView = child.getTransformTo(parent);
          final fromView = Matrix4.tryInvert(toView);
          if (fromView == null) return;
          canvas
            ..save()
            ..clipRect(own.inflate(2));
          if (share < 1) {
            canvas.saveLayer(
              own,
              Paint()..color = Color.fromRGBO(0, 0, 0, share),
            );
          }
          canvas.transform(fromView.storage);
          place.paintBefore(
            canvas,
            parent,
            MatrixUtils.transformRect(toView, own),
          );
          if (share < 1) canvas.restore();
          canvas.restore();
        case ShiftedPlace(:final place):
          paint(place, parent, share);
        case InsidePlace(parent: final inside, :final place):
          final (host, drawn) = _childFor(inside);
          if (drawn) paint(place, host, share);
        case BetweenPlaces(:final from, :final to, :final t):
          paint(from, parent, share * (1 - t));
          paint(to, parent, share * t);
        case _:
      }
    }

    paint(_data(child)._place, _data(child)._parent, 1);
  }

  /// Paints the actors that [box] draws, each with the actors that stand
  /// in it, on [box], whose corner is at [offset] on the canvas of
  /// [context]. A [RenderSlotBox] calls it from its own paint, so the
  /// actors are part of the picture the box is in.
  ///
  /// An actor fills the box: its view was laid out at the size of the box
  /// when the box was ([slotBoxLaidOut]).
  void paintStanding(
    PaintingContext context,
    Offset offset,
    RenderSlotBox box,
  ) {
    for (final child in _standingIn(box)) {
      final data = _data(child);
      if (data.presence <= 0) continue;
      if (!data._fits(box.size)) continue;
      _measureReach(child);
      final toBox = data._toBox(Offset.zero, box.size);

      void paintView(PaintingContext context, Offset origin) =>
          _paintView(context, origin, child, Rect.largest);

      void paintPicture(PaintingContext context, Offset origin) {
        if (toBox.isIdentity()) {
          paintView(context, origin);
        } else {
          context.pushTransform(needsCompositing, origin, toBox, paintView);
        }
      }

      if (data.presence >= 1) {
        paintPicture(context, offset);
      } else {
        context.pushOpacity(
          offset,
          (data.presence * 255).round(),
          paintPicture,
        );
      }
    }
  }

  /// Tests the actors that [box] draws for a hit at [position] in the
  /// coordinates of [box], from the last drawn to the first, as
  /// [paintStanding] draws them. A [RenderSlotBox] calls it from its own
  /// hit test, so hits follow the paint order of the picture the box is in.
  bool hitStanding(
    BoxHitTestResult result,
    Offset position,
    RenderSlotBox box,
  ) {
    for (final child in _standingIn(box).toList().reversed) {
      final data = _data(child);
      if (data.presence <= 0 || !data._fits(box.size)) continue;
      final hit = result.addWithPaintTransform(
        transform: data._toBox(Offset.zero, box.size),
        position: position,
        hitTest: (result, position) =>
            _hitSiblings(result, position, data._children) ||
            child.hitTest(result, position: position),
      );
      if (hit) return true;
    }
    return false;
  }

  /// From the coordinates of [child] to those of this world's box. An
  /// actor in a slot is where the slot is at the moment of the call, so
  /// whoever asks where it is on the canvas, such as a layout check, gets
  /// where it is drawn. An actor in a slot that is not shown is nowhere:
  /// the transform is zero.
  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final fromWorld = _fromWorld;
    if (fromWorld == null) {
      transform.setZero();
      return;
    }
    transform.multiply(fromWorld);
    final lineage = <RenderBox>[];
    for (RenderBox? box = child; box != null; box = _data(box)._parent) {
      lineage.add(box);
    }
    for (final box in lineage.reversed) {
      _follow(box);
      final data = _data(box);
      if (!data._drawable) {
        transform.setZero();
        return;
      }
      transform.multiply(data.toParent);
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final fromWorld = _fromWorld;
    if (fromWorld == null) return false;
    return result.addWithPaintTransform(
      transform: fromWorld,
      position: position,
      hitTest: (result, position) => _hitSiblings(result, position, _roots),
    );
  }

  /// Tests [siblings] from the last drawn to the first, and in each the
  /// actors in it before its own view. An actor that is gone takes no hit,
  /// and one that the box of its slot draws takes its hits through that
  /// box ([hitStanding]).
  bool _hitSiblings(
    BoxHitTestResult result,
    Offset position,
    List<RenderBox> siblings,
  ) {
    for (final child in siblings.reversed) {
      final data = _data(child);
      if (data._drawnBy != null) continue;
      _follow(child);
      if (data.presence <= 0 || !data._drawable) continue;
      final hit = result.addWithPaintTransform(
        transform: data.toParent,
        position: position,
        hitTest: (result, position) =>
            _hitSiblings(result, position, data._children) ||
            child.hitTest(result, position: position),
      );
      if (hit) return true;
    }
    return false;
  }
}

extension on Rect {
  /// Whether all of [other] is inside this rect.
  bool covers(Rect other) =>
      left <= other.left &&
      top <= other.top &&
      right >= other.right &&
      bottom >= other.bottom;
}
