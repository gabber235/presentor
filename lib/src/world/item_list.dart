import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A list: a board at [place] whose [items] stand one after another along
/// [axis], each at the next spot in the list ([ListSpot]), shown and hidden
/// by their index: `list.visibility([0, 1], 600.ms)` shows the first two.
///
/// ```dart
/// final pillarsSlot = Slot("pillars");
/// final pillars = ItemList("pillars", pillarsSlot.onPage, axis: Axis.vertical, [
///   for (final pillar in pillarTexts) Text(pillar),
/// ]);
///
/// // build: SlotBox(pillarsSlot, depth: SlotDepth.inPage)
/// yield* ref(pillars.visibility([0], 600.ms));
/// ```
///
/// Every item is an actor that stands in the list. The list comes on stage
/// with its items the first time a script shows one, on the page of the
/// slide that plays it, and leaves with that page. An item takes room only
/// while it is shown: the state of the list is how much of its room every
/// item takes ([ListItem.room]) and how far it is there (its presence),
/// and the world works out where every item stands from the sizes the
/// items want in the same frame. Nothing measured is stored, so a list
/// reached by a jump, a step back, a resume or a headless still shows,
/// from its first frame, what playing to it shows.
///
/// Guarantees:
///
/// * An item only ever arrives where it rests: room opens first, and the
///   new items arrive once it looks there.
/// * With every share at 0 or 1 and every item arrived, the items that are
///   shown stand exactly where equal gaps put them, as if the others were
///   not there.
class ItemList extends BoxActor {
  /// A list called [name] at [place] of one item per view in [views], all
  /// hidden until a script shows them. Its items arrive on [entrance]:
  /// without one, a column holds items of a list ([Entrance.item]) and a
  /// row holds cards ([Entrance.card]); a list of panels that frame other
  /// content says [Entrance.frame].
  ItemList(
    String name,
    Place place,
    List<Widget> views, {
    required this.axis,
    Entrance? entrance,
    super.order,
  }) : entrance =
           entrance ??
           switch (axis) {
             Axis.vertical => Entrance.item,
             Axis.horizontal => Entrance.card,
           },
       super(name, place, (context) => const SizedBox()) {
    items = List.unmodifiable([
      for (final (index, view) in views.indexed) ListItem._(this, index, view),
    ]);
  }

  /// The items, in the order of their spots.
  late final List<ListItem> items;

  /// The direction the items follow each other in.
  final Axis axis;

  /// How an item arrives when it is shown, with the other items shown with
  /// it as its group.
  final Entrance entrance;

  /// The number of items.
  int get length => items.length;

  @override
  List<Actor> get members => items;

  /// The list draws nothing of its own: its items are the parts.
  @override
  String? get partName => null;

  /// The items that are shown at this moment of the script: those whose
  /// presence is above 0.
  List<int> shown(AnimationRef ref) => [
    for (final (index, item) in items.indexed)
      if (item.transition.isVisible(ref)) index,
  ];

  /// Shows exactly the items in [visible] and hides every other one.
  ///
  /// Items being hidden fade out and shrink over [duration], while room
  /// closes behind them and opens for the new items, and the items that
  /// stay move over. Once the room looks there ([Spring.there]), the new
  /// items arrive on the list's [entrance], as one group in the order of
  /// the items. When no shown item has to move (nothing was shown, or the
  /// new items already had their room), the room takes no time and the new
  /// items arrive straight away.
  ArrivingChoreographer visibility(List<int> visible, Duration duration) =>
      _ListShow(this, visible: visible, duration: duration);

  /// Shows exactly the items in [visible], as [visibility] does, and brings
  /// those in [spotlight] forward while the other shown items dim, or
  /// brings every shown item back to normal when [spotlight] is empty.
  /// Every item in [spotlight] must be in [visible].
  ArrivingChoreographer show({
    required List<int> visible,
    required List<int> spotlight,
    required Duration duration,
  }) => _ListShow(
    this,
    visible: visible,
    spotlight: spotlight,
    duration: duration,
  );

  /// Brings the shown items at [focus] forward and dims the other shown
  /// ones, or brings every item back to normal when [focus] is empty, as
  /// [SpotlightExtension.spotlight] does.
  Choreographer spotlight(List<int> focus, Duration duration) =>
      [for (final item in items) item.transition].spotlight(focus, duration);
}

/// One item of an [ItemList]: an actor that stands in the list at the spot
/// of [index] ([ListSpot]) and shows [view].
class ListItem extends Actor {
  ListItem._(this.list, this.index, this.view)
    : room = Room("${list.name} item $index", axes: {list.axis}),
      super("${list.name} item $index");

  /// The list this item stands in.
  final ItemList list;

  /// Where the item is in [list], counting from 0.
  final int index;

  /// What the item shows.
  final Widget view;

  /// The item's room in the list along its axis: its share goes from 0
  /// (gone: the other items stand as if it was not there) to 1 (it has its
  /// room). In between, the room opens or closes around the middle of the
  /// item.
  final Room room;

  @override
  Place box(DerivedSignals signals) => ListSpot(
    items: list.items,
    index: index,
    rooms: [for (final item in list.items) signals.read(item.room.share)],
    axis: list.axis,
    arrival: signals.read(transition.arrival),
  ).inside(list);

  @override
  Widget build(BuildContext context) => view;
}

/// See [ItemList.visibility] and [ItemList.show]. Without a [spotlight] it
/// only shows and hides; with one, the items in it end brought forward and
/// the others dimmed.
class _ListShow extends ArrivingChoreographer {
  const _ListShow(
    this.list, {
    required this.visible,
    required this.duration,
    this.spotlight,
  });

  final ItemList list;
  final List<int> visible;
  final List<int>? spotlight;
  final Duration duration;

  /// The change from the items shown now to [visible]: the items that
  /// arrive, in list order, and the rooms of every item going to their
  /// share while the new items arrive and the others go.
  ///
  /// With nothing shown, no item stands beside the rooms to move aside, so
  /// they take no time.
  ({List<int> adding, RoomChange rooms}) _change(AnimationRef ref) {
    final shown = list.shown(ref);
    final adding = [
      for (final index in visible.toSet().toList()..sort())
        if (!shown.contains(index)) index,
    ];
    return (
      adding: adding,
      rooms: RoomChange(
        {
          for (final (index, item) in list.items.indexed)
            item.room: visible.contains(index) ? 1.0 : 0.0,
        },
        duration: shown.isEmpty ? Duration.zero : duration,
        arriving: _arrivals(adding),
        leaving: [
          for (final index in shown)
            if (!visible.contains(index))
              list.items[index].transition.popOut(duration),
        ],
      ),
    );
  }

  /// The items at [indices] arriving on the list's entrance as one group,
  /// ending at [toScale], under a wash of [wash] from the start
  /// ([TransitionProperties.wash]).
  _Arriving _arrive(List<int> indices, {double toScale = 1, double wash = 0}) {
    final entrance = EntranceChoreographer(
      entrance: list.entrance,
      transitions: [for (final index in indices) list.items[index].transition],
      slots: indices,
      toScale: toScale,
    );
    return _Arriving(entrance, [
      entrance,
      for (final index in indices) list.items[index].transition.wash.set(wash),
    ]);
  }

  /// The new items in [adding] arriving as the groups that end alike: those
  /// in the spotlight, and the others.
  List<_Arriving> _arrivals(List<int> adding) {
    final spotlight = this.spotlight;
    if (spotlight == null) return [_arrive(adding)];
    return [
      _arrive([
        for (final index in adding)
          if (spotlight.contains(index)) index,
      ], toScale: 1.1),
      if (spotlight.isEmpty)
        _arrive([
          for (final index in adding)
            if (!spotlight.contains(index)) index,
        ])
      else
        _arrive(
          [
            for (final index in adding)
              if (!spotlight.contains(index)) index,
          ],
          toScale: 0.9,
          wash: dimmedWash,
        ),
    ];
  }

  @override
  Duration arrival(AnimationRef ref) {
    final change = _change(ref);
    if (change.adding.isEmpty) return duration;
    return change.rooms.arrival(ref);
  }

  @override
  Performer generate(AnimationRef ref) {
    assert(
      visible.every((index) => index >= 0 && index < list.length),
      "Every item to show must be an item of ${list.name}",
    );
    final spotlight = this.spotlight;
    assert(
      spotlight == null || spotlight.every(visible.contains),
      "Every item in the spotlight $spotlight must be shown, of $visible",
    );
    final change = _change(ref);
    return SimultaneousPerformerFactory(
      animatorTime: ref.animator.animatorTime,
      performers: [
        // The list and its items come on stage at their presence, so the
        // room of an item can open before it arrives.
        list.fadeIn(duration: Duration.zero).generate(ref),
        change.rooms.generate(ref),
        if (spotlight != null)
          ..._spotlightShown(ref, spotlight, change.adding),
      ],
    );
  }

  /// The items shown before that stay: those in [spotlight] come forward,
  /// one after another, the others dim, or every one comes back to normal
  /// when [spotlight] is empty.
  List<Performer> _spotlightShown(
    AnimationRef ref,
    List<int> spotlight,
    List<int> adding,
  ) {
    final staying = [
      for (final index in visible)
        if (!adding.contains(index)) list.items[index].transition,
    ];
    final focused = [
      for (final index in spotlight)
        if (!adding.contains(index)) list.items[index].transition,
    ];
    final dimmed = [
      for (final index in visible)
        if (!spotlight.contains(index) && !adding.contains(index))
          list.items[index].transition,
    ];
    final focusDuration = duration * 0.8;
    final dimDuration = duration * 0.7;
    return [
      if (focused.isNotEmpty)
        ref.stagger([
          for (final transition in focused)
            [
              transition.opacity(1.0, focusDuration),
              transition.wash(0.0, focusDuration),
              transition.transform.scale(
                1.1,
                focusDuration,
                curve: Entrance.bump,
              ),
            ].all().delayed(duration - focusDuration),
        ]),
      if (spotlight.isNotEmpty)
        for (final transition in dimmed)
          ref.all([
            transition.wash(dimmedWash, dimDuration),
            transition.transform.scale(
              0.9,
              dimDuration,
              curve: Curves.fastEaseInToSlowEaseOut,
            ),
          ]),
      if (spotlight.isEmpty)
        for (final transition in staying)
          ref.all([
            transition.opacity(1.0, duration),
            transition.wash(0.0, duration),
            transition.transform.scale(
              1.0,
              duration,
              curve: Curves.fastEaseInToSlowEaseOut,
            ),
          ]),
    ];
  }
}

/// Reveals the items of a list one stage at a time.
extension RevealEachExtension on AnimationRef {
  /// Reveals the items of [list] one stage at a time, in [order] or from
  /// the first item to the last.
  ///
  /// Each step shows every item revealed so far, spotlights the new one for
  /// [duration] and plays [then] for it when given, each in a stage block
  /// ([StageExtension.stage]) of its own, so the script gets one stage per
  /// item; [then] gets a ref in that stage's scope. Each stage is named [name] and the number of its item in [list]
  /// from 1, such as `item_2`. The first item follows the running
  /// heading once it reads, and the heading settles once that item and its
  /// [then] have played ([RunningHeading.introduce]); with a [heading] the
  /// running heading goes to that heading instead of the slide's own:
  ///
  /// ```dart
  /// yield* ref.revealEach(
  ///   pillars,
  ///   order: [0, 2, 1],
  ///   then: (ref, index) => ref.stagger([icons[index].popIn(400.ms)]),
  /// );
  /// ```
  Iterable<Performer> revealEach(
    ItemList list, {
    List<int>? order,
    Duration duration = const Duration(milliseconds: 600),
    Iterable<Performer> Function(AnimationRef ref, int index)? then,
    String? heading,
    String name = "item",
  }) sync* {
    final indices =
        order ?? [for (var index = 0; index < list.length; index++) index];
    Iterable<Performer> reveal(AnimationRef ref, int step, int index) sync* {
      yield* ref(
        list.show(
          visible: indices.sublist(0, step + 1),
          spotlight: [index],
          duration: duration,
        ),
      );
      if (then != null) yield* then(ref, index);
    }

    for (final (step, index) in indices.indexed) {
      yield* stage(
        "${name}_${index + 1}",
        (ref) => step == 0
            ? runningHeading.introduce(
                ref,
                reveal(ref, step, index),
                heading: heading,
              )
            : reveal(ref, step, index),
      );
    }
  }
}

/// A group of items arriving: their entrance, which says when they have
/// arrived, played with the wash they arrive under.
class _Arriving extends ArrivingChoreographer {
  const _Arriving(this.entrance, this.parts);

  final EntranceChoreographer entrance;
  final List<Choreographer> parts;

  @override
  Duration arrival(AnimationRef ref) => entrance.arrival(ref);

  @override
  Performer generate(AnimationRef ref) => parts.all().generate(ref);
}
