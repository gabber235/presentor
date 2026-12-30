import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";

import "cabin.dart";
import "dials.dart";
import "hull.dart";
import "stage.dart";

/// The corners of the picture are a little darker, as through an old lens.
final _edge = BoxActor(
  "edge",
  Place.fill,
  (context) => const DecoratedBox(
    decoration: BoxDecoration(
      gradient: RadialGradient(
        center: Alignment(0, -40 / 540),
        radius: 1240 / 1080,
        colors: [Color(0x00040814), Color(0x00040814), Color(0x66040814)],
        stops: [0, .45, 1],
      ),
    ),
  ),
  order: 10,
);

final _cast = <Actor>[
  night,
  for (final solid in [
    hull,
    cowl,
    wings,
    struts,
    room,
    throttle,
    board,
    ...dials,
    coaming,
    posts,
    finderPod,
    needle,
    lamps,
  ])
    solid,
  _edge,
];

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
