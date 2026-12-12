import "package:collection/collection.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Something that can be seen in the one world of a deck: its state in
/// signals, a view that draws that state, and the moves that bring it on
/// stage and take it off.
///
/// An actor is declared once, like a signal, as a plain object in a top
/// level `final`, and the object is its identity. Scripts move it and a
/// [World] draws it while it is on stage, which [Cast.onStage] holds.
///
/// ```dart
/// final card = BoxActor(
///   "card",
///   Place.rect(const Rect.fromLTWH(200, 100, 600, 400)),
///   (context) => const SlideCard(),
/// );
///
/// // animation()
/// yield* ref(card.enter());
/// yield* ref(card.to(byChart, 800.ms));
/// yield* ref.leaveOthers([card]);
/// ```
///
/// Where an actor stands is typed per kind of actor: a subclass keeps the
/// signals that fit it (a box has a [Place], a rail a head and a pitch) and
/// turns them into a place in [box] and [transform]. The world listens to
/// exactly the signals those two read.
abstract class Actor {
  /// An actor called [name] that starts off stage.
  Actor(this.name, {this.order = 0, this.clip = Clip.none})
    : transition = TransitionProperties.hidden(debugLabel: name);

  /// What this actor is called, in its signals' labels and by default in
  /// layout checks.
  final String name;

  /// What layout checks call the part of the canvas this actor draws, or
  /// null for an actor that is the canvas itself, such as a page.
  String? get partName => name;

  /// The actor this one stands in now, or null for the world: the parent
  /// its [box] names ([Place.inside]). It is placed in the parent's box,
  /// moves and fades with it, and is drawn over it among the parent's other
  /// children. An actor shows only while its parent is shown.
  ///
  /// Read every signal through [signals], as in [box].
  Actor? standsIn(DerivedSignals signals) => Place.parentOf(box(signals));

  /// Where it draws among the actors with the same parent: a higher order
  /// draws later, and actors with the same order draw in the order they
  /// entered.
  final int order;

  /// How this actor's own picture is cut to its box. Its children are not
  /// cut.
  final Clip clip;

  /// How it is there: its opacity ([presence]), an extra move about the
  /// centre of its box, and where it is on its way in ([enter] with an
  /// [Entrance]). The world draws all three for the actor and its children,
  /// for the size its box has in each frame, as [Transition] draws them for
  /// a part of a page. Every [TransitionProperties] move works on it, such
  /// as `card.transition.popOut(300.ms)`.
  final TransitionProperties transition;

  /// How far it is there: 0 gone, 1 fully there, fading in between together
  /// with its children. The opacity of its [transition].
  Signal<double> get presence => transition.opacity;

  /// Where it stands, and in which parent ([Place.inside]): in the
  /// coordinates of that parent's box, or of the world without one. By
  /// default it fills the world ([Place.fill]). Its view is laid out at
  /// exactly the size of this place, unless it has a size of its own
  /// ([BoxActor.fit]).
  ///
  /// The place is a name, not a measurement: the world works out where it
  /// is, see [Place]. An actor whose place names a [Slot] that nothing in
  /// the world shows is not drawn.
  ///
  /// Read every signal through [signals]: the world redraws when one of
  /// them changes.
  Place box(DerivedSignals signals) => Place.fill;

  /// An extra move, such as a scale or a slide, applied about the centre of
  /// its [box] to this actor and its children, or null for none.
  ///
  /// Read every signal through [signals], as in [box].
  Matrix4? transform(DerivedSignals signals) => null;

  /// Whether, when it is fully there, it hides everything behind its box.
  /// The world does not draw what an opaque actor covers.
  bool get opaque => false;

  /// What it shows: an ordinary widget that reads signals, laid out at the
  /// size of its [box].
  Widget build(BuildContext context);

  /// What it does by itself for as long as it is on stage, such as a queue
  /// that keeps pouring packets, or null for nothing.
  ///
  /// It is a script like a slide's, played next to the script of every
  /// slide the actor is on stage in, so no slide has to keep it going. What
  /// it does is steered by the actor's signals: a slide changes a signal
  /// and the behaviour follows.
  ///
  /// It starts again from the signals whenever a slide starts and when the
  /// presenter goes back or jumps, so it has to pick up from them alone:
  /// keep its time in a [ClockSignal] and wait with `ref.waitUntil` for the
  /// clock to reach a moment, instead of counting in local variables.
  ///
  /// ```dart
  /// @override
  /// Iterable<Performer> behaviour(AnimationRef ref) sync* {
  ///   while (true) {
  ///     yield* ref.waitUntil(() => ref.read(clock) >= ref.read(sent) + 1);
  ///     ref.update(sent, (sent) => sent + 1);
  ///   }
  /// }
  /// ```
  Iterable<Performer>? behaviour(AnimationRef ref) => null;

  /// What this actor does while [page] turns in under it as [turn] says,
  /// beside the page's entrance, or null when it stays as it is. On a cut
  /// ([Turn.isCut]) the move plays at once, before the slide's script.
  Choreographer? onPageTurn(AnimationRef ref, SlidePage page, Turn turn) =>
      null;

  /// Whether this actor belongs to the pages rather than to a scene while
  /// [page] is the page of the slide that plays, so a scene that clears the
  /// stage (`leaveOthers`) keeps it, as it keeps that page.
  bool keptWith(SlidePage page) => false;

  /// The clocks that are this actor's own, such as the time a chart
  /// scrolls to: each stands still from the moment the actor has left the
  /// stage ([leave], `leaveOthers`), so the scene that makes it leave does
  /// not have to know them. A script starts a clock by setting its speed.
  ///
  /// ```dart
  /// final time = ClockSignal(debugLabel: "chart time");
  /// final chart = BoxActor("chart", slot, (context) => const Chart(),
  ///     clocks: [time]);
  ///
  /// ref.set(time.speed, 1.0);
  /// yield* ref(chart.enter());
  /// // any later slide: the clock stops with the chart
  /// yield* ref.leaveOthers([]);
  /// ```
  List<ClockSignal> get clocks => const [];

  /// Puts this actor on stage the moment the move starts and lets it
  /// arrive as [entrance] says, for the size its box has in each frame:
  /// `card.enter(Entrance.pop)`. Without one it fades in over 600 ms; see
  /// [fadeIn] for another fade.
  ///
  /// A group arrives in turn with `[a, b, c].enter(Entrance.pop)`.
  ArrivingChoreographer enter([Entrance? entrance]) => entrance == null
      ? fadeIn().arrivesAfter(const Duration(milliseconds: 600))
      : [this].enter(entrance);

  /// Puts this actor on stage the moment the move starts, then raises its
  /// [presence] to 1 over [duration].
  Choreographer fadeIn({
    Duration duration = const Duration(milliseconds: 600),
    Curve curve = Curves.easeInOutCubic,
  }) => [
    _CastChange(_entered),
    ?arrival,
    presence(1, duration, curve: curve),
  ].sequence();

  /// What else happens, without taking time, the moment this actor comes
  /// on stage, such as a box taking the page of the slide that enters it
  /// ([Place.onPage]).
  @protected
  Choreographer? get arrival => null;

  /// The actors that come on stage and leave with this one, at the
  /// presence they have: such as the items of an [ItemList], which stand
  /// in it and which a script shows and hides on their own.
  @protected
  List<Actor> get members => const [];

  Cast _entered(Cast cast) =>
      members.fold(cast.entered(this), (cast, member) => cast.entered(member));

  Cast _left(Cast cast) =>
      members.fold(cast.left(this), (cast, member) => cast.left(member));

  /// The clocks that stop when this actor leaves: its own and those of its
  /// [members].
  List<ClockSignal> get _stopping => [
    ...clocks,
    for (final member in members) ...member.clocks,
  ];

  /// Lowers its [presence] to 0, then takes this actor off stage and stops
  /// its [clocks].
  Choreographer leave({
    Duration duration = const Duration(milliseconds: 600),
    Curve curve = Curves.easeInOutCubic,
  }) => [
    presence(0, duration, curve: curve),
    _CastChange(_left, stops: _stopping),
  ].sequence();

  /// Shrinks it a little while it fades out over [duration], as
  /// [TransitionProperties.popOut] does, then takes it off stage.
  Choreographer popOut(Duration duration) => [
    transition.popOut(duration),
    _CastChange(_left, stops: _stopping),
  ].sequence();

  /// Whether this actor is [other] or stands in it now, directly or
  /// through other actors, as [signals] hold the world.
  bool isWithin(Actor other, DerivedSignals signals) {
    for (Actor? actor = this; actor != null; actor = actor.standsIn(signals)) {
      if (identical(actor, other)) return true;
    }
    return false;
  }

  @override
  String toString() => 'Actor "$name"';
}

/// An actor whose place is one value of type [P] in one signal: a [Place]
/// for a box, a head and a pitch for a rail.
///
/// A subclass turns the place into a box and a move in [Actor.box] and
/// [Actor.transform]. Because the place is one value, a [Pose] can name
/// where the actor stands and one move takes it there.
abstract class PlacedActor<P> extends Actor {
  /// An actor called [name] that starts at [place]. Pass [tween] for a
  /// place that is not a number or one of the types [defaultTween] knows.
  PlacedActor(super.name, P place, {this.tween, super.order, super.clip})
    : place = Signal.constant(place, debugLabel: "$name place");

  /// Where it stands, in the coordinates of its parent's box.
  final Signal<P> place;

  /// How to get from one place to another, or null for [defaultTween].
  final TweenBuilder<P>? tween;

  /// This actor standing at [place], for a [Pose].
  Standing<P> at(P place) => Standing(this, place);

  /// Moves it to [place] in [duration], from where it stands when the move
  /// starts.
  SignalTweenChoreographer<P> to(
    P place,
    Duration duration, {
    Curve curve = Curves.easeInOutCubic,
  }) => SignalTweenChoreographer.constant(
    signal: this.place,
    end: place,
    duration: duration,
    builder: tween,
    curve: curve,
  );
}

/// A move of a box to [place], in the parent it stands in when the move
/// starts unless [place] names one ([Place.inside]).
class _MoveKeepingParent extends SignalTweenChoreographer<Place> {
  _MoveKeepingParent({
    required super.signal,
    required this.place,
    required super.duration,
    required TweenBuilder<Place> super.builder,
    super.curve,
  }) : super(end: (_) => place);

  final Place place;

  /// The place it ends at, in the parent of [now] unless [place] names
  /// one; a null parent names the world.
  Place _endFrom(Place now) => switch (place) {
    InsidePlace(parent: null, :final place) => place,
    InsidePlace() => place,
    _ => switch (Place.parentOf(now)) {
      final parent? => place.inside(parent),
      null => place,
    },
  };

  // The parent is read once, when the move starts: reading it as the end
  // would follow the place this move itself changes.
  @override
  Performer generate(AnimationRef ref) => LazyPerformerFactory(() {
    final end = _endFrom(ref.read(signal));
    final page = ref.animator.page;
    return SignalTweenChoreographer.constant(
      signal: signal,
      end: page == null ? end : end.withPage(page),
      duration: duration,
      builder: builder,
      curve: curve,
    ).generate(ref);
  });
}

/// Puts a box whose place names a page on the page of the slide that
/// plays this, the moment it plays ([Place.withPage]). Outside a slide
/// its place stays as it is.
class _OnPlayingPage extends Choreographer {
  const _OnPlayingPage(this.signal);

  final Signal<Place> signal;

  @override
  Performer generate(AnimationRef ref) => LazyPerformerFactory(() {
    final page = ref.animator.page;
    final now = ref.read(signal);
    return SignalTweenChoreographer.constant(
      signal: signal,
      end: page == null ? now : now.withPage(page),
      duration: Duration.zero,
      builder: Place.tween,
    ).generate(ref);
  });
}

/// One actor at one place: a line of a [Pose].
@immutable
class Standing<P> {
  /// Creates the line that puts [actor] at [place].
  const Standing(this.actor, this.place);

  /// The actor that stands.
  final PlacedActor<P> actor;

  /// Where it stands.
  final P place;

  /// Moves the actor to the place.
  Choreographer move(Duration duration, Curve curve) =>
      actor.to(place, duration, curve: curve);
}

/// Where a set of actors stand, by name: the picture a scene is in.
///
/// Declare the poses of a stage once and move between them with one line,
/// so the places, the timing and the easing of a move are in one spot and
/// no scene keeps progress signals of its own between two places.
///
/// ```dart
/// final resting = Pose([card.at(byQueue), chart.at(belowQueue)]);
/// final zoomed = Pose([
///   card.at(Place.rect(const Rect.fromLTWH(440, 330, 1410, 520))),
/// ]);
///
/// // animation()
/// yield* ref(zoomed(1400.ms));
/// yield* ref(resting(900.ms, curve: Curves.easeOut));
/// ```
///
/// An actor a pose does not name stays where it is. Every actor moves from
/// where it stands when the move starts, so a pose can be struck from any
/// picture, also after a jump.
@immutable
class Pose {
  /// The pose in which every actor of [standings] stands at its place.
  const Pose(this.standings);

  /// The actors of the pose and where each stands.
  final List<Standing<Object?>> standings;

  /// Moves every actor of this pose to its place, all at once, in
  /// [duration]. With a zero duration they stand there at once.
  Choreographer call(
    Duration duration, {
    Curve curve = Curves.easeInOutCubic,
  }) =>
      [for (final standing in standings) standing.move(duration, curve)].all();

  /// This pose with [other] on top: actors of [other] stand where it says,
  /// the others where this pose says.
  Pose and(Pose other) => Pose([
    for (final standing in standings)
      if (!other.standings.any((over) => over.actor == standing.actor))
        standing,
    ...other.standings,
  ]);
}

/// An actor that stands in a box: a card, a chart, a portrait.
///
/// Its place is a [Place]: a [Slot] that a page lays out room for with a
/// [SlotBox], or a rect ([Place.rect]) for an actor that no page lays out.
/// A move between two places of either kind is one [to], and a [Pose] can
/// name both.
///
/// Its parent is part of its place ([Place.inside]), so a move can take it
/// from one actor into another: a computer that leaves the network for a
/// card on the next slide.
class BoxActor extends PlacedActor<Place> {
  /// A box called [name] that starts at [place] and shows what [builder]
  /// builds, laid out at the size of the place, or as [fit] says. With a
  /// [parent] it starts at [place] inside that actor.
  BoxActor(
    String name,
    Place place,
    this.builder, {
    Actor? parent,
    super.order,
    super.clip,
    this.fit,
    this.opaque = false,
    this.clocks = const [],
    AnimationGenerator? behaviour,
  }) : _behaviour = behaviour,
       super(
         name,
         parent == null ? place : place.inside(parent),
         tween: Place.tween,
       );

  @override
  final List<ClockSignal> clocks;

  final AnimationGenerator? _behaviour;

  @override
  Iterable<Performer>? behaviour(AnimationRef ref) => _behaviour?.call(ref);

  /// Moves it to [place] in [duration], from where it stands when the move
  /// starts. A place that names no parent ([Place.inside]) is in the
  /// parent the actor stands in when the move starts. With [arc] its
  /// middle swings along a quarter circle instead of going straight
  /// ([Place.lerp]).
  @override
  SignalTweenChoreographer<Place> to(
    Place place,
    Duration duration, {
    Curve curve = Curves.easeInOutCubic,
    bool arc = false,
  }) => _MoveKeepingParent(
    signal: this.place,
    place: place,
    duration: duration,
    builder: arc ? (begin, end) => Place.tween(begin, end, arc: true) : tween!,
    curve: curve,
  );

  /// A box called [name] that stands in this one at [place] and shows
  /// [view], drawn over the parts of a lower [order]: a part of a picture
  /// this box holds.
  ///
  /// ```dart
  /// final bar = board.part("bar", const Place.at(Offset(0, 40)), const Bar());
  /// ```
  BoxActor part(String name, Place place, Widget view, {int order = 0}) =>
      BoxActor(name, place, (context) => view, parent: this, order: order);

  /// A box enters on the page of the slide that enters it, when its place
  /// names a page ([Place.onPage]).
  @override
  Choreographer get arrival => _OnPlayingPage(place);

  /// Builds what the box shows.
  final WidgetBuilder builder;

  /// How what [builder] builds meets a box that is not the size it wants
  /// to be, or null to lay it out at exactly the size of the box.
  ///
  /// One rule holds for every box, at rest in a slot and part of the way
  /// between two places of different sizes alike:
  ///
  /// * Without a fit, the view is laid out at the size of its box, so it
  ///   flows into a box of any size: a card that grows into a side.
  /// * With a fit, the view has a size of its own: it is laid out at the
  ///   size it wants to be, without constraints, and drawn as one picture
  ///   in its box as [fit] says, as a [FittedBox] does. So a number that
  ///   walks from a small room to a large one while it unfolds is drawn
  ///   scaled down where the box is smaller than the number, and never
  ///   overflows it. Such a view must not fill whatever it is given, which
  ///   is no size without constraints.
  ///
  /// A room that this actor sizes (`SlotBox(slot, of: actor)`) measures
  /// the view with its fit, so at rest in such a room the view is at its
  /// own size and nothing is scaled.
  final BoxFit? fit;

  @override
  final bool opaque;

  @override
  Place box(DerivedSignals signals) => signals.read(place);

  @override
  Widget build(BuildContext context) => switch (fit) {
    final fit? => FittedBox(
      fit: fit,
      child: Builder(builder: builder),
    ),
    null => builder(context),
  };

  /// Brings this actor on stage at [place]: it fades in while it slides
  /// there from [offset] away, as [Place.shift] counts it.
  ///
  /// ```dart
  /// yield* ref(anne.slideIn(byNetwork, 280.ms, offset: Edge.left.offset(18)));
  /// ```
  Choreographer slideIn(
    Place place,
    Duration duration, {
    required Offset offset,
    Curve curve = Curves.easeInOutCubic,
  }) => [
    to(place.shift(offset), Duration.zero),
    [
      fadeIn(duration: duration, curve: curve),
      to(place, duration, curve: curve),
    ].all(),
  ].sequence();

  /// Takes this actor off stage, the mirror of [slideIn]: it fades out
  /// while it slides [offset] away from where it stands when the move
  /// starts, as [Place.shift] counts it. Off stage it stands where it was
  /// again, so a later [enter] brings it back there.
  ///
  /// ```dart
  /// yield* ref(anne.slideOut(280.ms, offset: Edge.left.offset(18)));
  /// ```
  Choreographer slideOut(
    Duration duration, {
    required Offset offset,
    Curve curve = Curves.easeInOutCubic,
  }) => _SlideOut(this, duration, offset, curve);
}

/// [BoxActor.slideOut]: the place it slides away from is read when the
/// move starts, so it slides from wherever the actor stands.
class _SlideOut extends Choreographer {
  const _SlideOut(this.actor, this.duration, this.offset, this.curve);

  final BoxActor actor;
  final Duration duration;
  final Offset offset;
  final Curve curve;

  @override
  Performer generate(AnimationRef ref) => LazyPerformerFactory(() {
    final from = ref.read(actor.place);
    return [
      [
        actor.to(from.shift(offset), duration, curve: curve),
        actor.leave(duration: duration, curve: curve),
      ].all(),
      actor.to(from, Duration.zero),
    ].sequence().generate(ref);
  });
}

/// An actor without a place of its own: it fills the slide, or the actor it
/// stands in, with what [builder] builds. For a backdrop, such as a sky
/// behind every other actor, and for a picture drawn in the coordinates of
/// its [parent], such as marks over a card.
///
/// ```dart
/// final sky = LayerActor("sky", (context) => const Sky(), order: -1);
/// final marks = LayerActor("marks", (context) => const Marks(), parent: card);
///
/// // animation()
/// yield* ref(sky.enter());
/// ```
///
/// Guarantees:
///
/// * Its view is laid out at exactly the size of the slide, or of its
///   parent's box, and follows that box as the parent moves.
/// * Layout checks do not count it as a part of the canvas ([partName] is
///   null): a layer is the canvas, so nothing can stick out of it. Name the
///   parts it draws with `Inspect` or `canvas.inspectAs`.
/// * Like any actor it fades with its presence and with its parent, plays
///   its [behaviour] while it is on stage, and its [clocks] stop when it
///   has left.
class LayerActor extends Actor {
  /// A layer called [name] that shows what [builder] builds, filling the
  /// box of [parent], or the world without one.
  LayerActor(
    super.name,
    this.builder, {
    Actor? parent,
    super.order,
    super.clip,
    this.clocks = const [],
    AnimationGenerator? behaviour,
  }) : _place = Place.fill.inside(parent),
       _behaviour = behaviour;

  final Place _place;

  @override
  Place box(DerivedSignals signals) => _place;

  /// Builds the layer, laid out at the size of what it fills.
  final WidgetBuilder builder;

  @override
  final List<ClockSignal> clocks;

  final AnimationGenerator? _behaviour;

  @override
  Iterable<Performer>? behaviour(AnimationRef ref) => _behaviour?.call(ref);

  @override
  String? get partName => null;

  @override
  Widget build(BuildContext context) => builder(context);
}

/// The actors on stage, in the order they entered.
///
/// A cast is a value: two casts with the same actors in the same order are
/// equal, and entering or leaving gives a new cast. Who is on stage is part
/// of the world at a position, so [onStage] is restored like any other
/// signal when the presenter goes back or jumps.
@immutable
class Cast {
  /// The cast of [actors], in the order they entered.
  const Cast([this.actors = const []]);

  /// The cast on stage in the world of a deck, which a [World] draws.
  /// [Actor.enter], [Actor.leave] and `leaveOthers` change it.
  static final Signal<Cast> onStage = Signal.constant(
    const Cast(),
    debugLabel: "cast",
  );

  /// The actors on stage, in the order they entered.
  final List<Actor> actors;

  /// Whether [actor] is on stage.
  bool contains(Actor actor) => actors.contains(actor);

  /// This cast with [actor] on stage, after everyone who is there already.
  Cast entered(Actor actor) =>
      contains(actor) ? this : Cast(List.unmodifiable([...actors, actor]));

  /// This cast without [actor].
  Cast left(Actor actor) => contains(actor)
      ? Cast(List.unmodifiable(actors.where((other) => other != actor)))
      : this;

  /// The actors that leave when only [keep] should stay: everyone on stage
  /// that is not in [keep] and that no actor in [keep] stands in.
  /// Who stands in whom is read through [signals].
  List<Actor> others(Iterable<Actor> keep, DerivedSignals signals) => [
    for (final actor in actors)
      if (!keep.any((keeper) => keeper.isWithin(actor, signals))) actor,
  ];

  static const _equality = ListEquality<Actor>();

  @override
  bool operator ==(Object other) =>
      other is Cast && _equality.equals(actors, other.actors);

  @override
  int get hashCode => _equality.hash(actors);

  @override
  String toString() => "Cast(${actors.map((actor) => actor.name).join(", ")})";
}

/// Makes every actor leave that a scene does not name, so a scene can clear
/// what earlier scenes left on stage without knowing them.
class LeaveOthersChoreographer extends Choreographer {
  /// Creates a move that makes every actor leave but those in [keep].
  const LeaveOthersChoreographer({
    required this.keep,
    this.duration = const Duration(milliseconds: 600),
    this.curve = Curves.easeInOutCubic,
  });

  /// The actors that stay, together with the actors they stand in. What
  /// the page of the slide that plays the move keeps ([Actor.keptWith])
  /// stays too, such as that page.
  final List<Actor> keep;

  /// How long each leaving actor takes.
  final Duration duration;

  /// The easing of each actor's leave.
  final Curve curve;

  /// Who leaves is read from the cast when the move starts, not when it is
  /// generated, so it sees actors that entered in between.
  @override
  Performer generate(AnimationRef ref) => LazyPerformerFactory(() {
    final cast = ref.read(Cast.onStage);
    final page = ref.animator.page;
    return [
      for (final actor in cast.others([
        ...keep,
        if (page != null) ...cast.actors.where((it) => it.keptWith(page)),
      ], DerivedSignals(signals: ref.signals)))
        actor.leave(duration: duration, curve: curve),
    ].all().generate(ref);
  });
}

/// Lets a group of actors enter together.
extension ActorsEnterExtension on List<Actor> {
  /// Puts these actors on stage the moment the move starts and lets them
  /// arrive as [entrance] says, in this order, [Entrance.apart] after each
  /// other. Each moves for the size its box has in each frame, so a chip
  /// pops and a large card settles calmly.
  ///
  /// ```dart
  /// yield* ref([switches.enter(Entrance.pop), cables.draw(...)].inTurn());
  /// ```
  EntranceChoreographer enter(Entrance entrance) => _CastEntrance(
    this,
    entrance: entrance,
    transitions: [for (final actor in this) actor.transition],
    slots: [for (var slot = 0; slot < length; slot++) slot],
  );
}

/// An entrance that first puts its actors on stage.
class _CastEntrance extends EntranceChoreographer {
  const _CastEntrance(
    this.actors, {
    required super.entrance,
    required super.transitions,
    required super.slots,
  });

  final List<Actor> actors;

  @override
  Performer generate(AnimationRef ref) => [
    _CastChange((cast) => actors.fold(cast, (cast, a) => a._entered(cast))),
    for (final actor in actors) ?actor.arrival,
    _Generated(super.generate),
  ].sequence().generate(ref);
}

/// A choreographer made of a generate function.
class _Generated extends Choreographer {
  const _Generated(this.generator);

  final Performer Function(AnimationRef ref) generator;

  @override
  Performer generate(AnimationRef ref) => generator(ref);
}

/// Clears the stage of every actor but these.
extension LeaveOthersExtension on Iterable<Actor> {
  /// Makes every actor on stage leave that is not one of these and that
  /// none of these stands in. Children of these actors that are not named
  /// leave too.
  ///
  /// Who is on stage is read when the move starts. In an animation script,
  /// use `ref.leaveOthers` instead.
  LeaveOthersChoreographer leaveOthers({
    Duration duration = const Duration(milliseconds: 600),
    Curve curve = Curves.easeInOutCubic,
  }) => LeaveOthersChoreographer(
    keep: toList(),
    duration: duration,
    curve: curve,
  );
}

/// Clears the stage from an animation script.
extension LeaveOthersPerformerExtension on AnimationRef {
  /// Makes every actor on stage leave, each its own way, that is not in
  /// [keep] and that no actor in [keep] stands in. Children of a kept actor
  /// that are not named leave too.
  ///
  /// ```dart
  /// yield* ref.leaveOthers([card, queue]);
  /// ```
  PerformerFactory leaveOthers(
    Iterable<Actor> keep, {
    Duration duration = const Duration(milliseconds: 600),
    Curve curve = Curves.easeInOutCubic,
  }) => this(keep.leaveOthers(duration: duration, curve: curve));
}

/// Changes who is on stage the moment it plays, without taking time.
class _CastChange extends Choreographer {
  const _CastChange(this.change, {this.stops = const []});

  final Cast Function(Cast cast) change;

  /// The clocks that stand still from this change on.
  final List<ClockSignal> stops;

  @override
  Performer generate(AnimationRef ref) =>
      _CastChangeFactory(ref.animator.animatorTime, change, stops);
}

class _CastChangeFactory extends PerformerFactory {
  const _CastChangeFactory(this.animatorTime, this.change, this.stops);

  final AnimatorTime animatorTime;
  final Cast Function(Cast cast) change;
  final List<ClockSignal> stops;

  @override
  Iterator<Performer> get iterator =>
      _CastChangePerformer(animatorTime, change, stops);
}

/// Plays one [_CastFrame] and ends at the moment it started, so the step
/// after it starts without losing a frame.
class _CastChangePerformer implements TimedPerformer {
  _CastChangePerformer(this.animatorTime, this.change, this.stops);

  final AnimatorTime animatorTime;
  final Cast Function(Cast cast) change;
  final List<ClockSignal> stops;

  Duration? _start;
  Duration? _finishedAt;

  @override
  Duration? get finishedAt => _finishedAt;

  @override
  void startAt(Duration start) => _start ??= start;

  @override
  Performer get current => _CastFrame(change, stops, _finishedAt);

  @override
  bool moveNext() {
    if (_finishedAt != null) return false;
    final start = _start ??= animatorTime.nextStart;
    _finishedAt = animatorTime.endedAt(start);
    return true;
  }
}

/// Applies a change to the cast as it is when the frame is applied, so
/// several actors that enter or leave in the same frame all count.
class _CastFrame extends FramePerformer {
  const _CastFrame(this.change, this.stops, this.at);

  final Cast Function(Cast cast) change;
  final List<ClockSignal> stops;

  /// The moment of the change, from which the behaviour of an actor that
  /// comes on stage plays.
  @override
  final Duration? at;

  @override
  void apply(AnimationRef ref) {
    final cast = ref.read(Cast.onStage);
    final changed = change(cast);
    if (changed != cast) ref.set(Cast.onStage, changed);
    for (final clock in stops) {
      ref.set(clock.speed, 0.0);
    }
  }
}
