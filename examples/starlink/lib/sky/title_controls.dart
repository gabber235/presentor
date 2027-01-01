/// What the presenter can change of the title in Studio, and what the title
/// and the dive after it read of it.
library;

import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/style.dart";
import "package:starlink/sky/tile_planet.dart";
import "package:starlink/sky/title_planet.dart";

/// Where the title's words stand, on the [skyCanvas].
final titlePlace = Knob.position(
  "titlePlace",
  const Offset(134, 300),
  label: "Title position",
);

final titleText = Knob.text(
  "titleText",
  "Dissecting\nthe Starlink",
  lines: 2,
  label: "Title",
);

final _author = Knob.text("name", "", label: "Name");

final titleAuthors = Knob.rows(
  "authors",
  [_author],
  [
    KnobValues({_author: "Hendrik Cech"}),
    KnobValues({_author: "Nitinder Mohan"}),
    KnobValues({_author: "Jörg Ott"}),
  ],
);

final titleCredit = Knob.toggle("credit", fallback: true, label: "Credit");

/// How many times as fast as its clock the sky turns.
final skySpeed = Knob.number("skySpeed", 1, min: 0, max: 4, unit: "×");

/// The authors in one line.
String authorsLine(List<KnobValues> authors) =>
    authors.map((author) => author.read(_author)).join(" · ");

final _sunUp = Knob.toggle("sunUp", fallback: false, label: "Shows");
final _sunTurn = Knob.number(
  "sunTurn",
  -18,
  min: -40,
  max: 34,
  step: 1,
  unit: "°",
  label: "Direction",
);
final _sunHeight = Knob.number(
  "sunHeight",
  210,
  min: -60,
  max: 560,
  step: 1,
  label: "Height",
);
final _sunWarmth = Knob.number(
  "sunWarmth",
  0.5,
  min: 0,
  max: 1,
  step: 0.01,
  label: "Warmth",
);

/// The sun behind the title's planet, or null while it does not show.
TitleSun? titleSun(WidgetRef ref) {
  if (!ref.watch(_sunUp)) return null;
  return TitleSun(
    turn: ref.watch(_sunTurn) * math.pi / 180,
    height: ref.watch(_sunHeight),
    warmth: ref.watch(_sunWarmth),
  );
}

/// One panel over the four knobs of the sun, made of Studio's own pieces.
/// Its handle on the slide is the sun itself, which sets the direction and
/// the height at once.
final _sunPanel = StudioPanel(
  title: "Sun",
  knobs: [_sunUp, _sunTurn, _sunHeight, _sunWarmth],
  builder: (context, sun) {
    KnobValues at(double turn, double height, double warmth) => sun.value
        .having(_sunUp, true)
        .having(_sunTurn, turn)
        .having(_sunHeight, height)
        .having(_sunWarmth, warmth);
    return Column(
      spacing: 6,
      children: [
        KnobControl(sun.of(_sunUp)),
        Row(
          spacing: 6,
          children: [
            KnobButton("Dawn", onPressed: () => sun.set(at(-34, 40, 0.9))),
            KnobButton("Noon", onPressed: () => sun.set(at(-4, 440, 0.1))),
            KnobButton("Dusk", onPressed: () => sun.set(at(24, 60, 1))),
          ],
        ),
        KnobControl(sun.of(_sunTurn)),
        KnobControl(sun.of(_sunHeight)),
        KnobControl(sun.of(_sunWarmth)),
      ],
    );
  },
  handle: (context, sun) => sun.of(_sunUp).value
      ? KnobGrip(
          sun,
          anchor: Alignment.center,
          at: (values) => sunPosition(
            values.read(_sunTurn) * math.pi / 180,
            values.read(_sunHeight),
          ),
          move: (values, to) {
            final (:turn, :height) = sunAt(to);
            return values
                .having(_sunTurn, (turn * 180 / math.pi).clamp(-40, 34))
                .having(_sunHeight, height.clamp(-60, 560));
          },
        )
      : null,
);

/// How many seconds the satellites are ahead when the title opens.
final skyStart = Knob.number("skyStart", 0, min: -300, max: 300, unit: " s");

/// A dial the talk draws itself: a small planet whose satellites turn with
/// the pointer, and on the slide the inner orbit to pull along.
final _skyPanel = StudioPanel(
  title: "Satellites",
  knobs: [skyStart],
  builder: (context, sky) => _SkyDial(sky.of(skyStart)),
  handle: (context, sky) => _OrbitHandle(sky.of(skyStart)),
);

/// Everything Studio offers for the title.
final titleControls = <StudioControl>[
  titlePlace,
  titleText,
  titleAuthors,
  titleCredit,
  skySpeed,
  _sunPanel,
  _skyPanel,
];

/// Turns the sky by pulling something round [center]: the satellites of the
/// inner orbit stay under the pointer.
class _PullsRound extends StatefulWidget {
  const _PullsRound(this.edit, {required this.center, required this.child});

  final KnobEdit<double> edit;
  final Offset center;
  final Widget child;

  @override
  State<_PullsRound> createState() => _PullsRoundState();
}

class _PullsRoundState extends State<_PullsRound> {
  double _start = 0;
  double _angle = 0;
  double _turned = 0;

  double _angleOf(Offset at) => (at - widget.center).direction;

  void _pull(DragUpdateDetails details) {
    final angle = _angleOf(details.localPosition);
    final by = (angle - _angle + math.pi) % (2 * math.pi) - math.pi;
    _angle = angle;
    _turned += by;
    final seconds = _start + _turned / rings.first.speed;
    widget.edit.change((seconds * 10).round().clamp(-3000, 3000) / 10);
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    hitTestBehavior: HitTestBehavior.deferToChild,
    cursor: SystemMouseCursors.grab,
    child: GestureDetector(
      onPanDown: (details) {
        _start = widget.edit.value;
        _angle = _angleOf(details.localPosition);
        _turned = 0;
      },
      onPanUpdate: _pull,
      onPanEnd: (_) => widget.edit.done(),
      onPanCancel: widget.edit.done,
      child: widget.child,
    ),
  );
}

class _SkyDial extends StatelessWidget {
  const _SkyDial(this.edit);

  final KnobEdit<double> edit;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final size = Size(box.maxWidth, box.maxWidth * 0.52);
      return KnobKeys(
        edit,
        move: (seconds, by) => (seconds + by.dx - by.dy).clamp(-300, 300),
        child: _PullsRound(
          edit,
          center: _SkyDialPainter.centerIn(size),
          child: CustomPaint(size: size, painter: _SkyDialPainter(edit.value)),
        ),
      );
    },
  );
}

class _SkyDialPainter extends CustomPainter {
  const _SkyDialPainter(this.seconds);

  final double seconds;

  static const _inks = [
    StudioColors.accent,
    Color(0xFF75DFCA),
    Color(0xFFF5BE83),
  ];

  static Offset centerIn(Size size) => Offset(size.width / 2, size.height + 6);

  @override
  bool hitTest(Offset position) => true;

  @override
  void paint(Canvas canvas, Size size) {
    final center = centerIn(size);
    final scale = (size.height - 6) / rings.last.radius;
    canvas
      ..save()
      ..clipRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(8)),
      )
      ..drawRect(Offset.zero & size, Paint()..color = const Color(0xFF14171D))
      ..drawCircle(
        center,
        planetRadius * scale,
        Paint()..color = StudioColors.field,
      );
    for (final (index, ring) in rings.indexed) {
      canvas.drawCircle(
        center,
        ring.radius * scale,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = _inks[index].withValues(alpha: 0.3),
      );
    }
    for (final satellite in satellitesAt(seconds)) {
      canvas.drawTile(
        center + (satellite.position - planetCenter) * scale,
        satellite.ring == rings.first ? 9 : 6,
        _inks[rings.indexOf(satellite.ring)],
        turn: satellite.angle,
      );
    }
    final words = TextPainter(
      text: TextSpan(
        text: "${seconds > 0 ? "+" : ""}${seconds.toStringAsFixed(1)} s",
        style: 13.0.chrome(weight: 600),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    words.paint(
      canvas,
      Offset((size.width - words.width) / 2, size.height - words.height - 6),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SkyDialPainter old) => old.seconds != seconds;
}

class _OrbitHandle extends StatelessWidget {
  const _OrbitHandle(this.edit);

  final KnobEdit<double> edit;

  @override
  Widget build(BuildContext context) {
    final KnobHandle(:pixel, :isActive) = KnobHandle.of(context);
    return _PullsRound(
      edit,
      center: planetCenter,
      child: CustomPaint(
        size: skyCanvas,
        painter: _OrbitPainter(strong: isActive, pixel: pixel),
      ),
    );
  }
}

class _OrbitPainter extends CustomPainter {
  const _OrbitPainter({required this.strong, required this.pixel});

  final bool strong;
  final double pixel;

  static const _from = math.pi * 1.5 - 0.62;
  static const _sweep = 1.0;

  @override
  bool hitTest(Offset position) {
    final from = position - planetCenter;
    final off = (from.distance - rings.first.radius).abs();
    final angle = from.direction % (2 * math.pi) - _from;
    return off < 14 * pixel && angle > 0 && angle < _sweep;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final radius = rings.first.radius;
    final circle = Rect.fromCircle(center: planetCenter, radius: radius);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final tips = Path();
    for (final (angle, side) in [(_from, 1), (_from + _sweep, -1)]) {
      final tip = planetCenter + Offset.fromDirection(angle, radius);
      final back = Offset.fromDirection(angle + side * math.pi / 2, 9 * pixel);
      final out = Offset.fromDirection(angle, 6 * pixel);
      tips
        ..moveTo((tip + back + out).dx, (tip + back + out).dy)
        ..lineTo(tip.dx, tip.dy)
        ..lineTo((tip + back - out).dx, (tip + back - out).dy);
    }
    for (final (width, color) in [
      (strong ? 5.0 : 3.0, const Color(0x99191C23)),
      (strong ? 3.0 : 1.5, StudioColors.accent),
    ]) {
      paint
        ..strokeWidth = width * pixel
        ..color = color;
      canvas
        ..drawArc(circle, _from, _sweep, false, paint)
        ..drawPath(tips, paint);
    }
  }

  @override
  bool shouldRepaint(_OrbitPainter old) =>
      old.strong != strong || old.pixel != pixel;
}
