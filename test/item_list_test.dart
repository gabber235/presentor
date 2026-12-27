import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

/// A list of [count] items at no place, each a box of 100 by 50.
ItemList _list(int count, {Axis axis = Axis.horizontal}) => ItemList(
  "list",
  const Place.rect(Rect.zero),
  axis: axis,
  [for (var index = 0; index < count; index++) const SizedBox()],
);

extension on WidgetTester {
  /// Lays a list of [size] out in the top left corner of a world, with an
  /// item of each of the sizes in [children] taking the share in [rooms],
  /// and returns the top left corner of every item. Every item is shown.
  Future<List<Offset>> layOut({
    required Size size,
    required List<double> rooms,
    required List<Size> children,
    Axis axis = Axis.horizontal,
    Signals? signals,
    List<Signal<Size>>? sizes,
    List<Arrival>? arrivals,
  }) async {
    final into = signals ?? Signals();
    final list = ItemList("list", Place.rect(Offset.zero & size), axis: axis, [
      for (final (index, child) in children.indexed)
        switch (sizes) {
          final sizes? => ConsumerBuilder(
            builder: (context, ref) => SizedBox.fromSize(
              key: ValueKey(index),
              size: ref.watch(sizes[index]),
            ),
          ),
          null => SizedBox.fromSize(key: ValueKey(index), size: child),
        },
    ]);
    into
      ..set(Cast.onStage, Cast([list, ...list.items]))
      ..set(list.presence, 1.0);
    for (final (index, item) in list.items.indexed) {
      into
        ..set(item.presence, 1.0)
        ..set(item.room.share, rooms[index]);
      if (arrivals != null) into.set(item.transition.arrival, arrivals[index]);
    }
    await pumpWidget(presentationHarness(into, const World()));
    return [
      for (var index = 0; index < children.length; index++)
        getTopLeft(find.byKey(ValueKey(index))),
    ];
  }
}

extension on AnimationHarness {
  List<double> rooms(ItemList list) => [
    for (final item in list.items) read(item.room.share),
  ];

  List<double> opacities(ItemList list) => [
    for (final item in list.items) read(item.presence),
  ];

  List<double> washes(ItemList list) => [
    for (final item in list.items) read(item.transition.wash),
  ];

  List<double> scales(ItemList list) => [
    for (final item in list.items)
      read(item.transition.transform).getMaxScaleOnAxis(),
  ];

  void next() => animator.nextStage(ref);
}

void main() {
  group("the spots of a list", () {
    testWidgets("centre a single item along and across a row", (tester) async {
      final offsets = await tester.layOut(
        size: const Size(400, 100),
        rooms: [1],
        children: [const Size(100, 50)],
      );

      expect(offsets, [
        const Offset(150, 25),
      ], reason: "One item should have an equal gap on both sides");
    });

    testWidgets("centre a single item along and across a column", (
      tester,
    ) async {
      final offsets = await tester.layOut(
        size: const Size(100, 400),
        rooms: [1],
        children: [const Size(50, 100)],
        axis: Axis.vertical,
      );

      expect(offsets, [
        const Offset(25, 150),
      ], reason: "A column should run its gaps from top to bottom");
    });

    testWidgets("put equal gaps before, between and after the items", (
      tester,
    ) async {
      final offsets = await tester.layOut(
        size: const Size(400, 100),
        rooms: [1, 1, 1],
        children: List.filled(3, const Size(50, 50)),
      );

      expect(offsets, [
        const Offset(62.5, 25),
        const Offset(175, 25),
        const Offset(287.5, 25),
      ], reason: "250 pixels of space should be shared by four gaps of 62.5");
    });

    testWidgets("share what items of different sizes leave", (tester) async {
      final offsets = await tester.layOut(
        size: const Size(500, 100),
        rooms: [1, 1, 1],
        children: const [Size(50, 30), Size(100, 60), Size(150, 90)],
      );

      expect(
        offsets,
        [const Offset(50, 35), const Offset(150, 20), const Offset(300, 5)],
        reason:
            "200 pixels of space should give four gaps of 50, and every "
            "item should be centred across the row by its own height",
      );
    });

    testWidgets("lay the others out as if an item without room was not "
        "there", (tester) async {
      final offsets = await tester.layOut(
        size: const Size(400, 100),
        rooms: [1, 0, 1],
        children: List.filled(3, const Size(100, 50)),
      );

      expect(
        [offsets[0], offsets[2]],
        [
          offsetMoreOrLessEquals(const Offset(200 / 3, 25)),
          offsetMoreOrLessEquals(const Offset(700 / 3, 25)),
        ],
        reason: "Two items with room should share three gaps of 200 / 3",
      );
    });

    testWidgets("open the room of an item around the middle of the item", (
      tester,
    ) async {
      final offsets = await tester.layOut(
        size: const Size(400, 100),
        rooms: [1, 0.5],
        children: List.filled(2, const Size(100, 50)),
      );

      // 400 = 2.5 gaps + 100 + half of 100, so a gap is 100. The second
      // item has the room from 300 to 350 and stands centred on 325.
      expect(
        offsets,
        [const Offset(100, 25), const Offset(275, 25)],
        reason:
            "Half a share should take half the item's extent and half a "
            "gap, with the item centred on that room",
      );
    });

    testWidgets("move the neighbours in the frame an item changes size", (
      tester,
    ) async {
      final signals = Signals();
      final sizes = [
        Signal<Size>(() => const Size(100, 50), debugLabel: "first size"),
        Signal<Size>(() => const Size(100, 50), debugLabel: "second size"),
      ];
      await tester.layOut(
        size: const Size(400, 100),
        rooms: [1, 1],
        children: List.filled(2, Size.zero),
        signals: signals,
        sizes: sizes,
      );
      signals.set(sizes[0], const Size(160, 50));
      await tester.pump();

      expect(
        [
          tester.getTopLeft(find.byKey(const ValueKey(0))),
          tester.getTopLeft(find.byKey(const ValueKey(1))),
        ],
        [
          offsetMoreOrLessEquals(const Offset(140 / 3, 25)),
          offsetMoreOrLessEquals(const Offset(140 / 3 * 2 + 160, 25)),
        ],
        reason:
            "The gaps should come from the sizes of this frame, not from "
            "sizes measured in an earlier one",
      );
    });
  });

  group("a list spreads items that arrive", () {
    /// Lays out three items of 50 by 50 in a row of 400 by 100 on
    /// [arrivals], and returns the centre every item is drawn at.
    Future<List<Offset>> centres(
      WidgetTester tester,
      List<Arrival> arrivals,
    ) async {
      await tester.layOut(
        size: const Size(400, 100),
        rooms: [1, 1, 1],
        children: List.filled(3, const Size(50, 50)),
        arrivals: arrivals,
      );
      return [
        for (var index = 0; index < 3; index++)
          tester.getCenter(find.byKey(ValueKey(index))),
      ];
    }

    testWidgets("fanning cards out from the middle of their group", (
      tester,
    ) async {
      final drawn = await centres(tester, [
        for (var index = 0; index < 3; index++)
          Arrival(Entrance.card, progress: 0, index: index, last: 2),
      ]);

      expect(
        drawn,
        everyElement(offsetMoreOrLessEquals(const Offset(200, 50))),
        reason: "At the start every card should be drawn at the middle card",
      );
    });

    testWidgets("spreading list items out from the first one", (tester) async {
      final drawn = await centres(tester, [
        for (var index = 0; index < 3; index++)
          Arrival(Entrance.item, progress: 0, index: index, last: 2),
      ]);

      expect(
        drawn,
        const [Offset(87.5, 82), Offset(245, 82), Offset(402.5, 82)],
        reason:
            "Every item should start 32 pixels low and 40% further from "
            "the first than its place: 112.5 and 225 pixels become 157.5 "
            "and 315",
      );
    });

    testWidgets("keeping the boxes of the items where they rest", (
      tester,
    ) async {
      await centres(tester, [
        for (var index = 0; index < 3; index++)
          Arrival(Entrance.card, progress: 0, index: index, last: 2),
      ]);
      final element = find.byKey(const ValueKey(0));
      RenderObject? world = tester.renderObject(element);
      while (world is! RenderWorld) {
        world = world!.parent;
      }
      final list =
          tester
                  .widget<PresentationData>(find.byType(PresentationData))
                  .signals
                  .read(Cast.onStage)
                  .actors
                  .first
              as ItemList;

      expect(
        [for (final item in list.items) world.rectOf(item, world)?.topLeft],
        const [Offset(62.5, 25), Offset(175, 25), Offset(287.5, 25)],
        reason: "The spread is drawn, so the boxes stay at rest",
      );
    });

    testWidgets("drawing arrived items at their place", (tester) async {
      final drawn = await centres(tester, [
        for (var index = 0; index < 3; index++)
          Arrival(Entrance.card, progress: 1, index: index, last: 2),
      ]);

      expect(drawn, const [
        Offset(87.5, 50),
        Offset(200, 50),
        Offset(312.5, 50),
      ], reason: "The spread should be gone once the cards have arrived");
    });
  });

  group("the entrance of a list", () {
    test("is that of list items in a column and of cards in a row", () {
      expect(_list(2, axis: Axis.vertical).entrance, Entrance.item);
      expect(_list(2).entrance, Entrance.card);
      expect(
        ItemList(
          "panels",
          Place.fill,
          axis: Axis.horizontal,
          entrance: Entrance.frame,
          const [],
        ).entrance,
        Entrance.frame,
        reason: "A list of panels should say it frames its content",
      );
    });

    test("brings the new items in as one group in list order", () {
      final row = _list(4);
      final harness = AnimationHarness((ref) sync* {
        yield row.visibility([3, 1, 2], 500.ms);
      })..run(10.ms);

      expect(
        [
          for (final item in row.items.skip(1))
            switch (harness.read(item.transition.arrival)) {
              final a => (a.index, a.first, a.last),
            },
        ],
        [(0, 1, 3), (1, 1, 3), (2, 1, 3)],
        reason: "The new items should be one group, from item 1 to item 3",
      );
    });
  });

  group("a list", () {
    test("starts hidden, every item without room", () {
      final list = _list(2);
      final harness = AnimationHarness((_) => []);

      expect(
        [harness.rooms(list), harness.opacities(list), list.shown(harness.ref)],
        [
          [0, 0],
          [0, 0],
          <int>[],
        ],
      );
    });

    test("names as shown the items with a presence above zero", () {
      final list = _list(3);
      final harness = AnimationHarness((_) => []);
      harness.signals
        ..set(list.items[0].presence, 1.0)
        ..set(list.items[2].presence, 0.5);

      expect(list.shown(harness.ref), [0, 2]);
    });

    test("comes on stage with its items the first time it shows one", () {
      final list = _list(2);
      final harness = AnimationHarness((ref) sync* {
        yield list.visibility([0], 600.ms);
      })..run(1.seconds);

      expect(harness.read(Cast.onStage).actors, [list, ...list.items]);
      expect(harness.read(list.presence), 1);
    });

    test("leaves with its items", () {
      final list = _list(2);
      final harness = AnimationHarness((ref) sync* {
        yield list.visibility([0], 600.ms);
        yield list.leave(duration: Duration.zero);
      })..run(2.seconds);

      expect(harness.read(Cast.onStage).actors, isEmpty);
    });
  });

  group("visibility", () {
    test("gives the first items their room at once, so they appear in "
        "place", () {
      final list = _list(3);
      final harness = AnimationHarness((ref) sync* {
        yield list.visibility([0, 2], 1.seconds);
      })..tick();

      expect(
        harness.rooms(list),
        [1, 0, 1],
        reason:
            "With nothing shown to move over, room should not open "
            "gradually under items that pop in",
      );
    });

    test("opens the room of an added item over the duration, before the "
        "item shows", () {
      final list = _list(2);
      final harness =
          AnimationHarness((ref) sync* {
              yield ref.stage("one", (ref) sync* {
                yield list.visibility([0], 1.seconds);
              });
              yield list.visibility([0, 1], 1.seconds);
            })
            ..run(2.seconds)
            ..next()
            ..run(500.ms);
      expect(
        harness.rooms(list)[1],
        allOf(greaterThan(0), lessThan(1)),
        reason: "Room should open gradually while another item moves over",
      );
      expect(
        harness.opacities(list)[1],
        0,
        reason:
            "The new item should not show before its room is open, so it "
            "never shows beside where it rests",
      );

      harness.run(500.ms);
      expect(harness.rooms(list), [
        1,
        1,
      ], reason: "Room should be fully open after the duration");

      harness.run(list.entrance.duration);
      expect(harness.opacities(list), [
        1,
        1,
      ], reason: "The new item should have arrived after its entrance");
    });

    test("starts the entrance of a first item at once", () {
      final list = _list(2);
      final harness = AnimationHarness((ref) sync* {
        yield list.visibility([0], 1.seconds);
      })..run(20.ms);

      expect(
        harness.opacities(list)[0],
        greaterThan(0),
        reason: "With nothing shown nothing moves aside, so nothing waits",
      );
    });

    test("starts the entrance of an item whose room is open at once", () {
      final list = _list(2);
      final harness =
          AnimationHarness((ref) sync* {
              yield ref.stage("one", (ref) sync* {
                yield list.visibility([0], 1.seconds);
                ref.set(list.items[1].room.share, 1.0);
              });
              yield list.visibility([0, 1], 1.seconds);
            })
            ..run(2.seconds)
            ..next()
            ..run(20.ms);

      expect(
        harness.opacities(list)[1],
        greaterThan(0),
        reason:
            "The item already had its room, so no shown item moves and "
            "the new one should not wait",
      );
    });

    test("starts the entrance of a second item once the room looks "
        "there", () {
      final list = _list(2);
      final there = 1.seconds * Spring.there;
      final harness =
          AnimationHarness((ref) sync* {
              yield ref.stage("one", (ref) sync* {
                yield list.visibility([0], 1.seconds);
              });
              yield list.visibility([0, 1], 1.seconds);
            })
            ..run(2.seconds)
            ..next()
            ..run(there - 20.ms);

      expect(
        harness.opacities(list)[1],
        0,
        reason: "The new item should wait while the first one moves aside",
      );

      harness.run(40.ms);
      expect(
        harness.opacities(list)[1],
        greaterThan(0),
        reason: "The new item should start once the room looks there",
      );
    });

    test("closes the room of a removed item", () {
      final list = _list(3);
      final harness = AnimationHarness((ref) sync* {
        yield list.visibility([0, 1, 2], Duration.zero);
        yield wait(1.seconds);
        yield list.visibility([0], 1.seconds);
      })..run(3.seconds);

      expect(
        [harness.rooms(list), harness.opacities(list)],
        [
          [1, 0, 0],
          [1, 0, 0],
        ],
        reason: "Hidden items should give their room back to the others",
      );
    });

    test("show opens and closes room like visibility", () {
      final list = _list(3);
      final harness = AnimationHarness((ref) sync* {
        yield ref.stage("one", (ref) sync* {
          yield list.show(visible: [0, 1], spotlight: [1], duration: 600.ms);
        });
        yield list.show(visible: [1, 2], spotlight: [2], duration: 600.ms);
      })..run(2.seconds);
      final first = harness.rooms(list);
      harness
        ..next()
        ..run(2.seconds);

      expect(
        [first, harness.rooms(list)],
        [
          [1, 1, 0],
          [0, 1, 1],
        ],
        reason: "Each step should end with room for exactly what it shows",
      );
    });
  });

  group("revealEach", () {
    test("reveals one item per stage in the given order", () {
      final row = _list(3);
      final played = <int>[];
      final harness = AnimationHarness(
        (ref) => ref.revealEach(
          row,
          order: [0, 2, 1],
          then: (ref, index) sync* {
            played.add(index);
          },
        ),
      )..run(2.seconds);

      expect(
        harness.opacities(row),
        [1, 0, 0],
        reason: "The first stage should show only the first item of the order",
      );

      harness
        ..next()
        ..run(2.seconds);
      expect(
        [harness.opacities(row), harness.washes(row)],
        [
          [1, 0, 1],
          [dimmedWash, 0, 0],
        ],
        reason:
            "The second stage should add item 2 in the spotlight and wash "
            "item 0 with the page",
      );

      harness
        ..next()
        ..run(2.seconds);
      expect(played, [
        0,
        2,
        1,
      ], reason: "then should run once for every item, in order");
      expect(
        harness.animator.skipToLastStage(harness.ref),
        3,
        reason: "Three items should make three stages",
      );
    });
  });

  group("spotlight", () {
    /// Plays [focus] on [list] to its end, with its items as visible as in
    /// [shown] and washed as far as in [washed] before it.
    AnimationHarness light(
      ItemList list,
      List<int> focus, {
      required List<double> shown,
      List<double> washed = const [0, 0, 0],
    }) {
      final harness = AnimationHarness((ref) sync* {
        yield list.spotlight(focus, 1.seconds);
      });
      for (final (index, item) in list.items.indexed) {
        harness.signals
          ..set(item.presence, shown[index])
          ..set(item.transition.wash, washed[index]);
      }
      return harness..run(1100.ms);
    }

    test("brings the focus forward and dims the others", () {
      final list = _list(3);
      final harness = light(list, [1], shown: [1, 1, 1]);

      expect(harness.washes(list), [
        dimmedWash,
        0,
        dimmedWash,
      ], reason: "Two items should be dimmed beside the one in the spotlight");
      expect(harness.scales(list), [
        closeTo(0.9, 1e-6),
        closeTo(1.1, 1e-6),
        closeTo(0.9, 1e-6),
      ], reason: "The item in the spotlight should grow and the others shrink");
    });

    test("restores every item when the spotlight is empty", () {
      final list = _list(3);
      final harness = light(
        list,
        [],
        shown: [1, 0.5, 1],
        washed: [dimmedWash, 0, dimmedWash],
      );

      expect(
        [harness.opacities(list), harness.washes(list)],
        [
          [1, 1, 1],
          [0, 0, 0],
        ],
        reason: "All three items should be back to normal",
      );
      expect(
        harness.scales(list),
        everyElement(closeTo(1, 1e-6)),
        reason: "All three items should be back at their own size",
      );
    });

    test("only dims items that are shown", () {
      final list = _list(3);
      final harness = light(list, [0], shown: [1, 1, 0]);

      expect(harness.washes(list), [
        0,
        dimmedWash,
        0,
      ], reason: "Only the shown item outside the spotlight should be dimmed");
      expect(harness.scales(list), [
        closeTo(1.1, 1e-6),
        closeTo(0.9, 1e-6),
        closeTo(1, 1e-6),
      ], reason: "The hidden item should keep its size");
    });
  });
}
