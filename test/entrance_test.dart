import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

/// The sizes of the elements the presets were picked on, in the springs
/// gallery.
const _chip = Size(210, 110);
const _card = Size(520, 320);
const _panel = Size(1000, 700);
const _block = Size(1400, 300);

extension on Entrance {
  double overshootAt(Size size, [int index = 0]) =>
      springFor(size, index).overshoot;
}

void main() {
  group("Entrance presets", () {
    test("play the picked motion at the sizes they were picked on", () {
      final picks = [
        (Entrance.pop, _chip, 0.6, 0.12),
        (Entrance.card, _card, 0.8, 0.07),
        (Entrance.frame, _panel, 0.95, 0.05),
        (Entrance.block, _block, 0.97, 0.04),
      ];
      for (final (entrance, size, scale, overshoot) in picks) {
        expect(
          entrance.startScale(size),
          closeTo(scale, 0.01),
          reason: "$entrance on $size should start at the picked scale",
        );
        expect(
          entrance.overshootAt(size),
          closeTo(overshoot, 0.01),
          reason: "$entrance on $size should swing as far as picked",
        );
      }
    });

    test("move a bigger element less, like a heavier weight", () {
      const sizes = [Size(40, 40), _chip, _card, _panel, _block];
      for (final entrance in [
        Entrance.item,
        Entrance.card,
        Entrance.pop,
        Entrance.block,
        Entrance.frame,
      ]) {
        for (var i = 1; i < sizes.length; i++) {
          expect(
            entrance.startScale(sizes[i]),
            greaterThanOrEqualTo(entrance.startScale(sizes[i - 1])),
            reason: "$entrance should shrink ${sizes[i]} less than smaller",
          );
          expect(
            entrance.overshootAt(sizes[i]),
            lessThanOrEqualTo(entrance.overshootAt(sizes[i - 1])),
            reason: "$entrance should swing ${sizes[i]} less than smaller",
          );
        }
      }
    });

    test("move a frame less than the content in focus of the same size", () {
      for (final focus in [Entrance.card, Entrance.pop]) {
        expect(
          Entrance.frame.startScale(_panel),
          greaterThan(focus.startScale(_panel)),
          reason: "A frame should start closer to its size than $focus",
        );
      }
    });

    test("swing every next item of a list further", () {
      final first = Entrance.item.overshootAt(_block);
      for (var index = 1; index < 5; index++) {
        expect(
          Entrance.item.overshootAt(_block, index),
          closeTo(first + 0.03 * index, 1e-9),
          reason: "Item $index should swing 0.03 more per item",
        );
      }
      expect(
        Entrance.item.overshootAt(_block, 100),
        Entrance.wildest,
        reason: "However long the list, no item should swing wildly",
      );
    });

    test("move a tiny element as one of the smallest size", () {
      expect(
        Entrance.pop.startScale(Size.zero),
        Entrance.pop.startScale(const Size(100, 100)),
        reason: "An empty element should not grow from nothing",
      );
    });
  });

  group("Spring.there", () {
    test("is when any spring has come nine tenths of the way and stays "
        "near the end", () {
      for (final overshoot in [0.0, 0.04, 0.12, 0.3, 0.5]) {
        final spring = Spring(overshoot: overshoot);
        for (var t = Spring.there; t <= 1; t += 0.001) {
          expect(
            (1 - spring.transform(t)).abs(),
            lessThanOrEqualTo(0.1),
            reason: "$spring at $t should look there",
          );
        }
      }
    });
  });

  group("Arrival", () {
    test("draws an element at rest untouched", () {
      expect(
        Arrival.rest.transformFor(_card),
        Matrix4.identity(),
        reason: "An arrived element should be drawn where it is laid out",
      );
      expect(
        const Arrival(Entrance.block, progress: 1).transformFor(_block),
        Matrix4.identity(),
        reason: "An entrance that has played should leave no transform",
      );
    });

    test("starts an element below its place and smaller around its "
        "center", () {
      final start = const Arrival(
        Entrance.block,
        progress: 0,
      ).transformFor(_block);
      final scale = Entrance.block.startScale(_block);
      final center = _block.center(Offset.zero);

      expect(
        MatrixUtils.transformPoint(start, center),
        offsetMoreOrLessEquals(center + const Offset(0, 56)),
        reason: "The center should start the rise below its place",
      );
      expect(
        MatrixUtils.transformPoint(start, Offset.zero),
        offsetMoreOrLessEquals(
          Offset(center.dx * (1 - scale), center.dy * (1 - scale) + 56),
        ),
        reason: "The element should start scaled around its center",
      );
    });
  });

  group("enter", () {
    test("starts the elements of a group apart and fades them in", () {
      final shown = TransitionProperties.hiddenList(3);
      final harness = AnimationHarness((ref) sync* {
        yield* ref(shown.enter(Entrance.pop));
      })..run(Entrance.pop.apart + 10.ms);

      expect(
        [for (final t in shown) harness.read(t.opacity) > 0],
        [true, true, false],
        reason: "The third element should wait two steps of apart",
      );
      expect(
        [for (final t in shown) harness.read(t.arrival).index],
        [0, 1, 2],
        reason: "Every element should know its place in the group",
      );

      harness.run(1.seconds);
      expect(
        [for (final t in shown) harness.read(t.opacity)],
        [1, 1, 1],
        reason: "Every element should end fully visible",
      );
      expect(
        [for (final t in shown) harness.read(t.arrival).progress],
        [1, 1, 1],
        reason: "Every element should end at its place",
      );
    });

    test("popIn grows a lone element in over the given duration", () {
      final shown = TransitionProperties.hidden();
      final harness = AnimationHarness((ref) sync* {
        yield* ref(shown.popIn(400.ms));
      })..run(200.ms);

      expect(
        harness.read(shown.arrival).progress,
        closeTo(0.5, 0.03),
        reason: "Half the duration should play half the entrance",
      );
      expect(
        harness.read(shown.arrival).entrance,
        Entrance.pop.over(400.ms),
        reason: "popIn should play the pop over its own duration",
      );
    });
  });

  group("inTurn", () {
    test("starts each group once the one before looks there", () {
      final title = TransitionProperties.hidden();
      final chips = TransitionProperties.hiddenList(2);
      final beat = Entrance.block.arrival(1);
      final harness = AnimationHarness((ref) sync* {
        yield* ref(
          [title.enter(Entrance.block), chips.enter(Entrance.pop)].inTurn(),
        );
      })..run(beat - 10.ms);

      expect(
        harness.read(chips.first.opacity),
        0,
        reason: "The chips should wait until the title looks there",
      );

      harness.run(20.ms);
      expect(
        harness.read(chips.first.opacity),
        greaterThan(0),
        reason: "The chips should start as soon as the title looks there",
      );
      expect(
        beat,
        Entrance.block.duration * Spring.there,
        reason: "A group of one looks there at its spring's share",
      );
    });

    test("a tween given an arrival time takes its turn then", () {
      final card = TransitionProperties.hidden();
      final value = Signal(() => 0.0);
      final chip = TransitionProperties.hidden();
      final harness = AnimationHarness((ref) sync* {
        yield* ref(
          [
            [card].enter(Entrance.card),
            value(1, 1.seconds).arrivesAfter(400.ms),
            [chip].enter(Entrance.pop),
          ].inTurn(),
        );
      });
      final beat = Entrance.card.arrival(1);
      harness.run(beat + 390.ms);
      expect(harness.read(value), greaterThan(0));
      expect(
        harness.read(chip.opacity),
        0,
        reason: "The chip waits for the arrival the tween was given",
      );
      harness.run(20.ms);
      expect(
        harness.read(chip.opacity),
        greaterThan(0),
        reason: "The chip starts at that arrival, before the tween ends",
      );
      expect(harness.read(value), lessThan(1));
    });
  });
}
