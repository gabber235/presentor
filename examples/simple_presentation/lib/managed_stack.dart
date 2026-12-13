import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Where the boxes stand: the whole slide.
final _roomSlot = Slot("demo room");

/// The room the boxes stand in.
final _room = BoxActor(
  "demo room",
  _roomSlot.onPage,
  (context) => const SizedBox(),
);

BoxActor _box(String label, Color color, Place place) => BoxActor(
  label,
  place,
  (context) => Container(
    width: 100,
    height: 100,
    color: color,
    child: Center(child: Text(label)),
  ),
  parent: _room,
);

final _a = _box("A", Colors.blue, const Place.align(Alignment.center));
final _b = _box(
  "B",
  Colors.red,
  Place.beside(_a, side: Alignment.centerRight, gap: 16),
);
final _c = _box("C", Colors.green, const Place.align(Alignment(-0.5, -0.5)));

class ManagedStackDemo extends Slide {
  const ManagedStackDemo();

  @override
  String get id => "ManagedStackDemo";
  @override
  Widget build(BuildContext context) => SlotBox(_roomSlot);

  @override
  Turn turn(AnimationRef ref) =>
      Turn.slide(beside: [_room.fadeIn(duration: Duration.zero)]);

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("boxes", (ref) sync* {
      yield* ref.all([
        for (final box in [_a, _b, _c]) box.fadeIn(duration: Duration.zero),
      ]);
    });

    yield* ref.stage("move_a", (ref) sync* {
      yield* ref(_a.to(const Place.align(Alignment(0.5, 0.5)), 600.ms));
    });
    yield* ref.stage("around", (ref) sync* {
      yield* ref(
        [
          for (final anchor in [_c, _a])
            _b.to(Place.beside(anchor), 1600.ms, arc: true),
        ].sequence(),
      );

      yield* ref.all([
        _c.to(
          Place.beside(_b, side: Alignment.centerLeft, gap: 4),
          1600.ms,
          arc: true,
        ),
        _a.to(const Place.align(Alignment(-0.4, 0.3)), 1600.ms),
      ]);
    });
  }
}
