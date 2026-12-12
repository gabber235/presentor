import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

/// A place that is not one of the types a tween knows by itself.
@immutable
class _Seat {
  const _Seat(this.row, this.lean);

  final double row;
  final double lean;

  @override
  bool operator ==(Object other) =>
      other is _Seat && other.row == row && other.lean == lean;

  @override
  int get hashCode => Object.hash(row, lean);
}

class _Guest extends PlacedActor<_Seat> {
  _Guest(String name)
    : super(
        name,
        const _Seat(0, 0),
        tween: (begin, end) => ClosureTween(
          begin: begin,
          end: end,
          closure: (t) => _Seat(
            begin.row + (end.row - begin.row) * t,
            begin.lean + (end.lean - begin.lean) * t,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => const SizedBox();
}

BoxActor _box(String name) =>
    BoxActor(name, const Place.rect(Rect.zero), (context) => const SizedBox());

extension on Place {
  /// The rect of a place that is one.
  Rect get rect => (this as RectPlace).rect;
}

void main() {
  const left = Place.rect(Rect.fromLTWH(0, 0, 100, 100));
  const right = Place.rect(Rect.fromLTWH(500, 0, 100, 100));
  const wide = Place.rect(Rect.fromLTWH(0, 300, 800, 100));

  test("one move takes every actor of a pose to its place", () {
    final card = _box("card");
    final chart = _box("chart");
    final resting = Pose([card.at(left), chart.at(wide)]);
    final harness = AnimationHarness((ref) sync* {
      yield* ref(resting(400.ms));
    })..run(200.ms);

    expect(
      harness.read(card.place).rect.width,
      inExclusiveRange(0, 100),
      reason: "Every actor should be on its way at the same time",
    );
    expect(harness.read(chart.place).rect.width, inExclusiveRange(0, 800));

    harness.run(300.ms);
    expect(harness.read(card.place), left);
    expect(harness.read(chart.place), wide);
  });

  test("an actor a pose does not name stays where it is", () {
    final card = _box("card");
    final chart = _box("chart");
    final harness = AnimationHarness((ref) sync* {
      yield* ref(Pose([card.at(left), chart.at(wide)])(Duration.zero));
      yield* ref(Pose([card.at(right)])(100.ms));
    })..run(300.ms);

    expect(harness.read(card.place), right);
    expect(harness.read(chart.place), wide);
  });

  test("a pose is struck from wherever the actors stand", () {
    final card = _box("card");
    final harness = AnimationHarness((ref) sync* {
      ref.set(card.place, right);
      yield* ref(Pose([card.at(left)])(400.ms, curve: Curves.linear));
    })..run(200.ms);

    expect(
      harness.read(card.place).rect.left,
      closeTo(250, 30),
      reason:
          "The move should start from where the actor stood, not from "
          "another pose",
    );
  });

  test("a pose on top of another replaces only the actors it names", () {
    final card = _box("card");
    final chart = _box("chart");
    final both = Pose([
      card.at(left),
      chart.at(wide),
    ]).and(Pose([card.at(right)]));
    final harness = AnimationHarness((ref) sync* {
      yield* ref(both(Duration.zero));
    })..run(100.ms);

    expect(harness.read(card.place), right);
    expect(harness.read(chart.place), wide);
  });

  test("an actor with a place of its own kind moves with its own tween", () {
    final guest = _Guest("guest");
    final seated = Pose([guest.at(const _Seat(4, 1))]);
    final harness = AnimationHarness((ref) sync* {
      yield* ref(seated(400.ms, curve: Curves.linear));
    })..run(200.ms);

    expect(harness.read(guest.place).row, closeTo(2, 0.4));

    harness.run(300.ms);
    expect(harness.read(guest.place), const _Seat(4, 1));
  });
}
