import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Where the boxes move about: the whole slide.
final _roomSlot = Slot("animated room");

/// The room the boxes stand in. The slide puts it on its own page, so it
/// turns and leaves with that page.
final _room = BoxActor(
  "animated room",
  _roomSlot,
  (context) => const SizedBox(),
);

final _boxes = [
  for (final (index, color) in [Colors.blue, Colors.red, Colors.green].indexed)
    BoxActor(
      "box ${index + 1}",
      const Place.align(Alignment.center),
      (context) => Container(
        width: 100,
        height: 100,
        color: color,
        child: Center(child: Text("${index + 1}")),
      ),
      parent: _room,
    ),
];

class AnimatedStack extends Slide {
  const AnimatedStack();

  @override
  String get id => "AnimatedStack";
  @override
  Widget build(BuildContext context) => SlotBox(_roomSlot);

  @override
  Turn turn(AnimationRef ref) => Turn.slide(
    beside: [
      _room.to(_roomSlot.inside(ref.page), Duration.zero),
      for (final actor in [_room, ..._boxes])
        actor.fadeIn(duration: Duration.zero),
    ],
  );

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("start", (ref) sync* {});
    yield* ref.stage("scatter", (ref) sync* {
      yield* ref.stagger([
        _boxes[0].to(const Place.at(Offset(100, 500)), 500.ms),
        _boxes[1].to(const Place.at(Offset(500, 100)), 500.ms, arc: true),
        _boxes[2].to(const Place.align(Alignment(0.5, 0.5)), 500.ms),
      ]);

      yield* ref.stagger([
        _boxes[0].to(const Place.align(Alignment.topLeft), 1600.ms),
        _boxes[1].to(const Place.align(Alignment.topRight), 1600.ms),
        _boxes[2].to(const Place.align(Alignment(0.5, 1.0)), 1600.ms),
      ]);

      yield* ref.stagger([
        _boxes[0].to(const Place.at(Offset(300, 200)), 1700.ms, arc: true),
        _boxes[1].to(const Place.at(Offset(200, 300)), 1700.ms),
        _boxes[2].to(const Place.at(Offset(400, 400)), 1700.ms, arc: true),
      ]);

      yield* ref.stagger([
        _boxes[0].to(const Place.align(Alignment(0.2, 0.8)), 900.ms),
        _boxes[1].to(const Place.align(Alignment(0.8, 0.2)), 900.ms, arc: true),
        _boxes[2].to(const Place.align(Alignment(0.1, 0.1)), 900.ms),
      ]);
    });
  }
}
