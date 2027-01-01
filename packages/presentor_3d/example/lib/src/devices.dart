part of "../network_switch.dart";

typedef _Device = ({String name, IconData icon, double x, int port});

const _devices = <_Device>[
  (name: "Laptop", icon: Icons.laptop_mac, x: 300, port: 1),
  (name: "Printer", icon: Icons.print, x: 740, port: 3),
  (name: "Server", icon: Icons.dns, x: 1180, port: 4),
  (name: "Phone", icon: Icons.phone_iphone, x: 1620, port: 6),
];

const _row = 830.0;

/// The line of a device to its port. It lies in the diagram as a drawing and
/// hangs as a cable once the switch has its depth.
final _cables = [
  for (final device in _devices)
    Solid(
      "cable of ${device.name.toLowerCase()}",
      const Spot(0, 0),
      (read) => _cable(device, read(_unit.place), read(_curl)),
      space: _room,
    ),
];

Shape _cable(_Device device, Spot unit, double curl) {
  final x = _portX(device.port);
  final (outX, outY, outZ) = unit.carry(x, 215, 40);
  double low(double x) => _wire * unit.depth + _lift(x, curl);
  final halfway = device.x * .4 + outX * .6;
  return Shape.tube(
    [
      (
        device.x,
        _row - 32 + 10 * unit.depth,
        low(device.x) - 3 * _wire * unit.depth,
      ),
      (device.x * .995 + outX * .005, _row - 95, low(device.x)),
      (device.x * .95 + outX * .05, _row - 155, low(device.x)),
      (halfway, outY * .45 + (_row - 150) * .55, low(halfway)),
      (outX, outY, max(low(outX), outZ * .8)),
      unit.carry(x, 106, 46),
    ],
    radius: _wire,
    depth: unit.depth,
    surface: const Surface(_ink, rough: .5),
  );
}

const _wire = 7.0;

/// How high the sheet lies at [x] when it curls.
double _lift(double x, double curl) {
  if (curl == 0) return 0;
  final reach = 1920 / (curl * pi / 180);
  return reach * (1 - cos((x - 960) / reach));
}

/// The names stay ordinary text, each at a point of the sheet or the switch.
final _names = [
  for (final device in _devices)
    _name(device.name, Offset(device.x - 960, _row + 150 - 540)),
];

final _switchName = _name("Switch", const Offset(230, -350));

Place _portsSpot(double lower) => _unit.point(
  -280,
  120,
  46,
  pivot: Alignment.centerRight,
  gap: Offset(-36, lower),
);

/// It stands beside the front of the switch, clear of the cables.
final _portsName = BoxActor(
  "name of the ports",
  _portsSpot(20),
  (context) => const _Name("Eight ports"),
  order: 1,
);

BoxActor _name(String text, Offset at) => BoxActor(
  "name $text",
  _sheet.point(at.dx, at.dy, 0),
  (context) => _Name(text),
  order: 1,
);

/// What goes through the switch, as time.
final _traffic = ClockSignal(debugLabel: "traffic");

/// A graph that stays flat and sharp at a corner of the switch.
final _chart = BoxActor(
  "traffic",
  _unit.point(
    280,
    -40,
    92,
    pivot: Alignment.centerLeft,
    gap: const Offset(60, 0),
  ),
  (context) => const _TrafficChart(),
  order: 2,
);
