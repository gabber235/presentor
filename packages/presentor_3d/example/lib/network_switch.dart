import "dart:math";

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";

part "src/devices.dart";
part "src/drawings.dart";
part "src/unit.dart";

const _paper = Color(0xfff3eee2);
const _ink = Color(0xff1f3a4d);
const _steel = Color(0xff3f7f8c);

/// A flat diagram whose switch gets depth, turns into a room, and lies down
/// again, in one take.
final networkSwitchDeck = Deck(
  title: "A switch with depth",
  colors: SlideColors.sky,
  background: SlideBackground((context) => const ColoredBox(color: _paper)),
  credit: false,
  slides: const [_Diagram(), _Room()],
);

/// The space of the whole talk.
final _room = Space("room");

/// How far the sheet curls, in degrees over its width.
final _curl = Signal.constant(0.0, debugLabel: "curl");

/// The slide itself: the diagram on a sheet of paper.
final _sheet = Solid(
  "sheet",
  const Spot(960, 540),
  (read) => Shape.sheet(
    1920,
    1080,
    bend: read(_curl),
    surface: const Surface(_paper, rough: .95),
  ),
  space: _room,
  page: (context) => const _DiagramDrawing(),
);

final _desk = Solid(
  "desk",
  const Spot(960, 540, z: -43),
  (read) => const Shape.box(
    9600,
    7200,
    40,
    surface: Surface(Color(0xff8a5a3b), rough: .55),
  ),
  space: _room,
  page: (context) => const _WoodDrawing(),
);

/// The diagram gets its switch, and the switch gets its depth.
class _Diagram extends Slide {
  const _Diagram();

  @override
  String get id => "diagram";

  @override
  bool get hasFooter => false;

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("flat", (ref) sync* {
      yield [
        _room.fadeIn(duration: 0.ms),
        _sheet.fadeIn(duration: 0.ms),
        for (final cable in _cables) cable.fadeIn(duration: 0.ms),
        _unit.fadeIn(duration: 0.ms),
        for (final name in [..._names, _switchName])
          name.fadeIn(duration: 0.ms),
      ].all();
    });
    yield ref.stage("rises", (ref) sync* {
      ref.set(_traffic.speed, 1.0);
      yield [
        _room.shine(const Light(turn: -145, tilt: 40), 2600.ms),
        _unit.to(const Spot(960, 360, z: 210, turn: -20, tilt: -50), 3200.ms),
        [wait(900.ms), _portsName.enter()].sequence(),
        [wait(1800.ms), _chart.enter()].sequence(),
        [wait(2000.ms), _switchName.leave()].sequence(),
      ].all();
    });
  }
}

/// The slide lies on a desk and the camera moves through the room, back to
/// the flat diagram.
class _Room extends Slide {
  const _Room();

  @override
  String get id => "room";

  @override
  bool get hasFooter => false;

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("low", (ref) sync* {
      yield [
        _desk.fadeIn(duration: 0.ms),
        _curl(7, 3.seconds),
        _unit.to(const Spot(960, 350, z: 30, turn: -8), 3400.ms),
        _room.look(Shot.of(_unit, turn: 24, tilt: 58, fill: .62), 4.seconds),
      ].all();
    });
    yield ref.stage("past", (ref) sync* {
      yield [
        _room.look(Shot.of(_unit, turn: -38, tilt: 66, fill: .95), 4.seconds),
        _portsName.to(_portsSpot(80), 3.seconds),
      ].all();
    });
    yield ref.stage("over", (ref) sync* {
      yield _room.look(
        const Shot.at(1000, 600, height: 1400, turn: -14, tilt: 38),
        3600.ms,
      );
    });
    yield ref.stage("flat", (ref) sync* {
      yield [
        _curl(0, 3.seconds),
        _unit.to(_flatUnit, 3200.ms),
        _room.look(const Shot.page(), 3600.ms),
        _room.shine(Light.page, 3400.ms),
        _chart.leave(),
        _portsName.leave(),
      ].all();
      yield [_desk.leave(duration: 0.ms), _switchName.enter()].all();
    });
  }
}
