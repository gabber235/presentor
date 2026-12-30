part of "../network_switch.dart";

const _flatUnit = Spot(960, 330, depth: 0);
const _ports = 8;

/// The port that was clicked, or null.
final _chosen = Signal<int?>.constant(null, debugLabel: "chosen port");

/// The switch: its flat icon is what is printed on its top.
final _unit = Solid(
  "switch",
  _flatUnit,
  (read) => const Shape.box(
    560,
    240,
    92,
    corner: 20,
    edge: 7,
    surface: Surface(_steel, rough: .42),
  ),
  space: _room,
  page: (context) => const _SwitchIcon(),
  parts: [for (var index = 0; index < _ports; index++) _port(index)],
);

double _portX(int index) => (index - (_ports - 1) / 2) * 62;

/// A socket in the front of the switch, that lights up when it is clicked.
Solid _port(int index) => Solid(
  "port ${index + 1}",
  Spot(_portX(index), 118, z: 46, tilt: 90),
  (read) => Shape.group([
    Shape.outline(_socket, 3, edge: 1, surface: _rim),
    Shape.box(40, 30, 2.2, surface: read(_chosen) == index ? _lit : _dark),
  ]),
  onTap: (ref) => ref.set(_chosen, ref.read(_chosen) == index ? null : index),
);

const _rim = Surface(Color(0xffd9dfe0), rough: .3, metal: .6);
const _dark = Surface(Color(0xff14232d), rough: .6);
const _lit = Surface(Color(0xfff2b33d), glow: 1.4);

final _socket = Path()
  ..fillType = PathFillType.evenOdd
  ..addRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTRB(-25, -20, 25, 20),
      const Radius.circular(5),
    ),
  )
  ..addRect(const Rect.fromLTRB(-20, -15, 20, 15));
