import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

void main() {
  group("Room.show", () {
    test("lets its part arrive once the room looks there", () {
      final part = Signal.constant(0.0, debugLabel: "part");
      final room = Room("table", enter: part(1, Duration.zero));
      final harness = AnimationHarness((ref) sync* {
        yield* ref(room.show(1.seconds));
      })..run(590.ms);

      expect(
        harness.read(part),
        0,
        reason: "The part should wait while the room is still opening",
      );
      harness.run(20.ms);
      expect(
        harness.read(part),
        1,
        reason: "The part should arrive once the room looks there",
      );
      harness.run(1.seconds);
      expect(
        harness.read(room.share),
        1,
        reason: "The room should end fully open",
      );
    });

    test("lets its part arrive straight away when the room is open", () {
      final part = Signal.constant(0.0, debugLabel: "part");
      final room = Room("table", open: true, enter: part(1, Duration.zero));
      final harness = AnimationHarness((ref) sync* {
        yield* ref(room.show(1.seconds));
      })..run(10.ms);

      expect(
        harness.read(part),
        1,
        reason: "Nothing has to move aside, so the part should not wait",
      );
    });

    test("looks there once its part has arrived", () {
      final room = Room("table", enter: const _Nothing().arrivesAfter(300.ms));
      final harness = AnimationHarness((_) => []);

      expect(
        room.show(1.seconds).arrival(harness.ref),
        900.ms,
        reason: "It should look there when the room does and its part has",
      );
    });
  });

  group("Room.hide", () {
    test("lets its part go while the room closes", () {
      final part = Signal.constant(1.0, debugLabel: "part");
      final room = Room(
        "table",
        open: true,
        leave: part(0, 400.ms, curve: Curves.linear),
      );
      final harness = AnimationHarness((ref) sync* {
        yield* ref(room.hide(1.seconds));
      })..run(200.ms);

      expect(
        harness.read(part),
        closeTo(0.5, 0.05),
        reason: "The part should go from the start, not after the room",
      );
      expect(
        harness.read(room.share),
        allOf(greaterThan(0), lessThan(1)),
        reason: "The room should close while the part goes",
      );
      harness.run(1.seconds);
      expect(harness.read(room.share), 0, reason: "The room should end closed");
    });
  });

  group("RoomChange", () {
    test("moves every room together", () {
      final book = Room("book", open: true);
      final bubble = Room("bubble", open: true);
      final harness = AnimationHarness((ref) sync* {
        yield* ref([book, bubble].hide(1.seconds));
      })..run(500.ms);

      expect(
        [harness.read(book.share), harness.read(bubble.share)],
        everyElement(allOf(greaterThan(0), lessThan(1))),
        reason: "Both rooms should close at the same time",
      );
    });

    test("takes no time when no room changes", () {
      final book = Room("book");
      final bubble = Room("bubble");
      final part = Signal.constant(0.0, debugLabel: "part");
      final harness = AnimationHarness((ref) sync* {
        yield* ref(
          RoomChange(
            {book: 0, bubble: 0},
            duration: 1.seconds,
            arriving: [part(1, Duration.zero)],
          ),
        );
      })..run(10.ms);

      expect(
        harness.read(part),
        1,
        reason:
            "With every room at its share nothing moves aside, so the part "
            "should arrive straight away",
      );
    });
  });

  group("RoomBox", () {
    testWidgets("takes its share of the part along its axis", (tester) async {
      final room = Room("bubble", axes: const {Axis.horizontal});
      final signals = Signals()..set(room.share, 0.25);
      await tester.pumpWidget(
        presentationHarness(
          signals,
          Center(
            child: RoomBox(
              room,
              key: const Key("room"),
              child: const SizedBox(width: 400, height: 100),
            ),
          ),
        ),
      );

      expect(
        tester.getSize(find.byKey(const Key("room"))),
        const Size(100, 100),
        reason: "A quarter open room should take a quarter of the width",
      );
    });

    testWidgets("opens along both axes and fades with its share", (
      tester,
    ) async {
      await tester.pumpWidget(
        const Center(
          child: RoomBox.share(
            0.5,
            key: Key("room"),
            axes: {Axis.horizontal, Axis.vertical},
            fade: true,
            child: SizedBox(width: 400, height: 100),
          ),
        ),
      );

      expect(
        tester.getSize(find.byKey(const Key("room"))),
        const Size(200, 50),
        reason: "A half open room along both axes should take half of each",
      );
      expect(
        tester.widget<Opacity>(find.byType(Opacity)).opacity,
        0.5,
        reason: "A fading part should be as far there as its room is open",
      );
    });

    testWidgets("lifts its clip the moment the part starts to arrive", (
      tester,
    ) async {
      final part = Signal.constant(0.0, debugLabel: "part");
      final room = Room("table", enter: part(1, Duration.zero));
      final harness = AnimationHarness((ref) sync* {
        yield* ref(room.show(1.seconds));
      });
      Future<Clip> clipAt(Duration time) async {
        harness.run(time);
        final signals = Signals()..set(room.share, harness.read(room.share));
        await tester.pumpWidget(
          presentationHarness(
            signals,
            RoomBox(
              room,
              clip: true,
              child: const SizedBox(width: 400, height: 100),
            ),
          ),
        );
        return tester.widget<ClipRect>(find.byType(ClipRect)).clipBehavior;
      }

      expect(
        await clipAt(590.ms),
        Clip.hardEdge,
        reason: "The part should be cut while the room opens before it",
      );
      expect(
        await clipAt(20.ms),
        Clip.none,
        reason:
            "Once the part starts to arrive its entrance should reach past "
            "the room, so the clip should be gone",
      );
      expect(
        harness.read(part),
        1,
        reason: "The part should have started to arrive at that moment",
      );
    });
  });
}

class _Nothing extends Choreographer {
  const _Nothing();

  @override
  Performer generate(AnimationRef ref) => SimultaneousPerformerFactory(
    animatorTime: ref.animator.animatorTime,
    performers: const [],
  );
}
