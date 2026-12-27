import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/style.dart";
import "package:presentor_tour/look.dart";
import "package:presentor_tour/world.dart";

/// The size the small talk is drawn at; every window scales it.
const miniSize = Size(1600, 900);

/// One moment of the small talk about day and night: the planet turning
/// under the sun, and its night page with the moon and the city lights.
@immutable
class MiniMoment {
  const MiniMoment({
    required this.time,
    this.night = 0,
    this.lights = 0,
    this.focus = 0,
    this.label = 0,
    this.fixed = 0,
  });

  /// Seconds of planet time.
  final double time;

  /// How far it has turned to the night page.
  final double night;

  /// How far the city lights are on.
  final double lights;

  /// How far the planet has stepped back for the lights.
  final double focus;

  /// How far the badly placed label shows, and how far it has been fixed.
  final double label;
  final double fixed;

  @override
  bool operator ==(Object other) =>
      other is MiniMoment &&
      other.time == time &&
      other.night == night &&
      other.lights == lights &&
      other.focus == focus &&
      other.label == label &&
      other.fixed == fixed;

  @override
  int get hashCode => Object.hash(time, night, lights, focus, label, fixed);
}

/// The small talk inside the window, at the moment the deck is at, or at
/// [still] when given, drawn in [look] or else the look of the theme around
/// it, to fill [miniSize].
class MiniSlide extends ConsumerWidget {
  const MiniSlide({this.still, this.look, super.key});

  final MiniMoment? still;
  final WindowLook? look;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final moment =
        still ??
        MiniMoment(
          time: ref.watch(planetTime),
          night: ref.watch(miniNight),
          lights: ref.watch(miniLights),
          focus: ref.watch(miniFocus),
          label: ref.watch(lintLabel),
          fixed: ref.watch(lintFixed),
        );
    return SizedBox.fromSize(
      size: miniSize,
      child: CustomPaint(
        painter: _MiniPainter(moment, look ?? WindowLook.of(context)),
      ),
    );
  }
}

final _stars = TileStars.scatter(
  center: miniSize.center(Offset.zero),
  area: Offset.zero & miniSize,
  count: 26,
  seed: 5,
  minSize: 10,
  maxSize: 22,
);

/// Where the city lights stand on the planet, in units of its radius from
/// its middle.
const _lights = [
  Offset(0.42, 0.10),
  Offset(0.55, 0.32),
  Offset(0.30, 0.48),
  Offset(0.66, -0.12),
  Offset(0.20, 0.70),
  Offset(0.48, -0.40),
  Offset(0.74, 0.22),
  Offset(0.12, 0.30),
  Offset(0.36, -0.22),
  Offset(0.58, 0.56),
];

class _MiniPainter extends CustomPainter {
  _MiniPainter(this.moment, this.window);

  final MiniMoment moment;
  final WindowLook window;

  SkyLook get look => window.sky;
  Color get night => window.night;

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    canvas.drawSky(area, look);
    _stars.draw(canvas, look, time: moment.time * 0.6);

    final turn = Curves.easeInOutCubic.transform(moment.night);
    final focus = Curves.easeInOutCubic.transform(moment.focus);
    final center = Offset.lerp(
      const Offset(800, 500),
      const Offset(470, 500),
      turn,
    )!;
    final radius = 270 - 50 * turn - 40 * focus;
    final planet = TilePlanet(center: center, radius: radius, tile: 30, gap: 5);

    // The sun swings slowly over the planet on the day page and sets
    // behind it on the night page.
    final swing = -2.25 + 0.28 * math.sin(moment.time * 0.45);
    final sunAngle = swing + 1.2 * turn;
    final sunCenter =
        center +
        Offset(math.cos(sunAngle), math.sin(sunAngle)) * (radius + 190);
    final sunRadius = 62 - 18 * turn;
    final glow = Paint()
      ..color = look.beam.withValues(alpha: 0.18)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 30);
    canvas
      ..drawCircle(sunCenter, sunRadius * 1.6, glow)
      ..drawCircle(sunCenter, sunRadius, Paint()..color = look.beam);

    // The label stands behind the planet, so the planet hides it until the
    // agent moves it clear.
    if (moment.label > 0) _labelWord(canvas, center, radius);

    canvas
      ..inspectAs("planet")
      ..saveLayer(
        area,
        Paint()..color = Color.fromRGBO(0, 0, 0, 1 - 0.45 * focus),
      );
    planet.draw(canvas, look, time: moment.time, visible: area);

    // The night side: the planet without the part the sun lights.
    final toSun = (sunCenter - center) / (sunCenter - center).distance;
    final disc = Path()
      ..addOval(Rect.fromCircle(center: center, radius: radius));
    final lit = Path()
      ..addOval(
        Rect.fromCircle(center: center + toSun * radius * 0.9, radius: radius),
      );
    final shade = Path.combine(PathOperation.difference, disc, lit);
    canvas.drawPath(shade, Paint()..color = night.withValues(alpha: 0.62));

    // City lights on the night side.
    if (moment.lights > 0) {
      for (final (index, spot) in _lights.indexed) {
        final away = Offset(-toSun.dx, -toSun.dy);
        final side = Offset(-away.dy, away.dx);
        final at = center + (away * spot.dx + side * spot.dy) * radius;
        final wave = ((moment.lights * 1.6) - index / _lights.length * 0.6)
            .clamp(0.0, 1.0);
        final twinkle = 0.75 + 0.25 * math.sin(moment.time * 3 + index * 1.7);
        canvas.drawTile(
          at,
          16,
          look.beam.withValues(alpha: wave * twinkle),
          shape: TileShape.solid[index % TileShape.solid.length],
        );
      }
    }
    canvas.restore();

    if (moment.night > 0) _nightPanel(canvas, turn);
    if (moment.label > 0) _labelMarks(canvas, center, radius);
  }

  /// The night page's card: the moon over a row of houses with lit windows.
  void _nightPanel(Canvas canvas, double turn) {
    final rise = Curves.easeOutBack.transform(moment.night.clamp(0, 1));
    final card = Rect.fromLTWH(860, 200 + 60 * (1 - rise), 560, 520);
    final paint = Paint()..color = night.withValues(alpha: turn.clamp(0, 1));
    canvas.drawRRect(
      RRect.fromRectAndRadius(card, const Radius.circular(36)),
      paint,
    );
    final moon = card.topCenter + const Offset(0, 150);
    final crescent = Path.combine(
      PathOperation.difference,
      Path()..addOval(Rect.fromCircle(center: moon, radius: 70)),
      Path()..addOval(
        Rect.fromCircle(center: moon + const Offset(34, -20), radius: 62),
      ),
    );
    canvas.drawPath(
      crescent,
      Paint()..color = const Color(0xFFF6F1DC).withValues(alpha: turn),
    );
    const heights = [150.0, 220.0, 120.0, 190.0, 160.0];
    for (final (index, height) in heights.indexed) {
      final house = Rect.fromLTWH(
        card.left + 40 + index * 98,
        card.bottom - 40 - height,
        84,
        height,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(house, const Radius.circular(10)),
        Paint()
          ..color = look.shapes[index.isEven ? 0 : 3].withValues(
            alpha: turn * 0.85,
          ),
      );
      for (var row = 0; row < (height - 30) ~/ 46; row++) {
        final index2 = index * 5 + row;
        final on = ((moment.lights * 1.8) - index2 / 22).clamp(0.0, 1.0);
        final twinkle = 0.7 + 0.3 * math.sin(moment.time * 2.6 + index2 * 2.1);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(house.left + 26, house.top + 22 + row * 46, 32, 24),
            const Radius.circular(6),
          ),
          Paint()..color = look.beam.withValues(alpha: on * twinkle * turn),
        );
      }
    }
  }

  TextPainter _labelText() => TextPainter(
    text: TextSpan(text: "Night", style: window.label),
    textDirection: TextDirection.ltr,
  )..layout();

  /// The label "Night", first half behind the planet, then moved clear.
  void _labelWord(Canvas canvas, Offset center, double radius) {
    final fixed = Curves.easeInOutCubic.transform(moment.fixed);
    final text = _labelText();
    final at = labelAt(center, radius, fixed) - text.size.center(Offset.zero);
    canvas.saveLayer(
      null,
      Paint()..color = Color.fromRGBO(0, 0, 0, moment.label),
    );
    canvas.inspectAs(
      "Night",
      meant: const MeantOverlap(
        "planet",
        because: "the agent finds the hidden word and moves it clear",
      ),
    );
    text.paint(canvas, at);
    canvas.restore();
  }

  /// What the check marks on the label: a red box round it while the planet
  /// hides it, a green check beside it once it is clear.
  void _labelMarks(Canvas canvas, Offset center, double radius) {
    final fixed = Curves.easeInOutCubic.transform(moment.fixed);
    final text = _labelText();
    final box = Rect.fromCenter(
      center: labelAt(center, radius, fixed),
      width: text.width,
      height: text.height,
    ).inflate(20);
    final problem = (1 - fixed * 2).clamp(0.0, 1.0) * moment.label;
    if (problem > 0) {
      canvas.drawRect(
        box,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 12
          ..color = lintRed.withValues(alpha: problem),
      );
    }
    final check = ((fixed - 0.6) / 0.4).clamp(0.0, 1.0) * moment.label;
    if (check <= 0) return;
    final mid = box.centerRight + const Offset(80, 0);
    final grow = Curves.easeOutBack.transform(check);
    canvas
      ..drawCircle(
        mid,
        58 * grow,
        Paint()..color = lintGreen.withValues(alpha: check),
      )
      ..drawPath(
        Path()
          ..moveTo(mid.dx - 26 * grow, mid.dy + 2 * grow)
          ..lineTo(mid.dx - 8 * grow, mid.dy + 20 * grow)
          ..lineTo(mid.dx + 28 * grow, mid.dy - 18 * grow),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 12 * grow
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0xFFFFFFFF).withValues(alpha: check),
      );
  }

  @override
  bool shouldRepaint(_MiniPainter old) =>
      old.moment != moment || old.window != window;
}

/// The red of a problem the agent finds, and the green of its fix.
const lintRed = Color(0xFFE5484D);
const lintGreen = Color(0xFF30A46C);

/// Where the middle of the label stands in the small talk, [fixed] of the
/// way from half behind the planet at [center] with [radius] to clear of
/// it.
Offset labelAt(Offset center, double radius, double fixed) => Offset.lerp(
  center + Offset(-radius * 0.62, -radius * 0.25),
  const Offset(1200, 140),
  fixed,
)!;
