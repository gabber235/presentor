import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/style.dart";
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
/// [still] when given, drawn in the look of the theme around it to fill
/// [miniSize].
class MiniSlide extends ConsumerWidget {
  const MiniSlide({this.still, super.key});

  final MiniMoment? still;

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
    final slide = context.slide;
    return SizedBox.fromSize(
      size: miniSize,
      child: CustomPaint(
        painter: _MiniPainter(
          moment,
          look: SkyLook.of(context),
          night: slide.dark ? const Color(0xFF0B1230) : const Color(0xFF1B2350),
          labelStyle: slide.title.copyWith(fontSize: 64),
          tangerine: slide.shape(4),
          mint: slide.shape(2),
        ),
      ),
    );
  }
}

extension on SlideTheme {
  bool get dark => surface.computeLuminance() < 0.3;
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
  _MiniPainter(
    this.moment, {
    required this.look,
    required this.night,
    required this.labelStyle,
    required this.tangerine,
    required this.mint,
  });

  final MiniMoment moment;
  final SkyLook look;
  final Color night;
  final TextStyle labelStyle;
  final Color tangerine;
  final Color mint;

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

    canvas.saveLayer(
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
    if (moment.label > 0) _label(canvas, center, radius);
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

  /// The label "Night" that first sits over the planet, outlined as lint
  /// marks it, and then moves clear of it.
  void _label(Canvas canvas, Offset center, double radius) {
    final fixed = Curves.easeInOutCubic.transform(moment.fixed);
    final text = TextPainter(
      text: TextSpan(text: "Night", style: labelStyle),
      textDirection: TextDirection.ltr,
    )..layout();
    final covered = center + Offset(radius * 0.25, -radius * 0.2);
    final clear = const Offset(1140, 150);
    final at =
        Offset.lerp(covered, clear, fixed)! - text.size.center(Offset.zero);
    final box = (at & text.size).inflate(18);
    canvas.saveLayer(
      null,
      Paint()..color = Color.fromRGBO(0, 0, 0, moment.label),
    );
    text.paint(canvas, at);
    canvas.drawRRect(
      RRect.fromRectAndRadius(box, const Radius.circular(14)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..color = Color.lerp(tangerine, mint, fixed)!,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MiniPainter old) =>
      old.moment != moment ||
      old.look != look ||
      old.night != night ||
      old.tangerine != tangerine;
}
