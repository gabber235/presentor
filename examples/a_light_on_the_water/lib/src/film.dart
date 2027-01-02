import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";

import "cabin.dart";
import "crew.dart";
import "day.dart";
import "dials.dart";
import "hull.dart";
import "knee.dart";
import "livery.dart";
import "propeller.dart";
import "small_circles.dart";
import "space.dart";
import "stage.dart";

/// The corners of the picture are a little darker, as through an old lens, and
/// less so by day.
final _edge = BoxActor(
  "edge",
  Place.fill,
  (context) => ConsumerBuilder(
    builder: (context, ref) => Enlarged(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -40 / 540),
            radius: 1240 / 1080,
            colors: [
              const Color(0x00040814),
              const Color(0x00040814),
              Color.fromRGBO(4, 8, 20, .40 - .26 * ref.watch(moment).dawn),
            ],
            stops: const [0, .45, 1],
          ),
        ),
      ),
    ),
  ),
  order: 10,
);

Color _light(SignalReader read) => read(moment).paintLight;

/// The one plane the film stays with.
final _first = [
  ...paintedPlane("first", Coat.first, at: plane, light: _light, space: around),
  room,
  throttle,
  board,
  knobs,
  ...dials,
  finderByDay,
  coaming,
  hood,
  posts,
  finderPod,
  needle,
  finderGlass,
  thrownBack,
  lamps,
  ...seenFromOutside(
    "first",
    at: plane,
    light: _light,
    hasCabin: true,
    follows: since(37, plane, until: onKneeFrom),
    space: around,
  ),
  whirling(
    "first",
    at: plane,
    follows: since(39.6, plane, until: onKneeFrom),
    space: around,
  ),
  ...onTheKnee,
];

const _middle = Spot(0, 0);

/// The one that came in with it.
final Solid second = Solid(
  "second",
  outOfSight,
  (read) => const Shape.group([]),
  follows: beside,
  space: around,
  parts: [
    ...paintedPlane("second", Coat.second, at: _middle, light: _light),
    ...seenFromOutside("second", at: _middle, light: _light, hasCabin: false),
    whirling("second", at: _middle, phase: 3),
  ],
);

final _cast = <Actor>[around, ..._first, second, _edge];

/// One chapter of the film. All chapters show the same picture, so nothing
/// happens on screen where one goes over into the next.
class Chapter extends Slide {
  const Chapter(this.name);

  final String name;

  @override
  String get id => name;

  @override
  bool get hasFooter => false;

  @override
  bool get movesWhileWaiting => true;

  @override
  Turn turn(AnimationRef ref) => const Turn.cut();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    for (final stretch in chapters[name]!) {
      yield stretch.stage(ref, story, _cast);
    }
  }
}
