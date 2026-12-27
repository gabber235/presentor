import "dart:math" as math;
import "dart:ui" as ui;

import "package:material_ui/material_ui.dart";
import "package:moon_thief/art.dart";
import "package:moon_thief/case.dart";
import "package:moon_thief/look.dart";
import "package:moon_thief/stage.dart";

/// The gallery at Moth House, seen at three distances and in the light
/// of the open stage as the masks find their owners.
enum Gallery {
  masks,
  portrait,
  lineup,
  proof;

  Widget wall({required List<Rect> frames, required List<Rect> quiet}) =>
      RepaintBoundary(
        child: PageArt(
          state: (this, frames.length),
          regions: [...frames, ...quiet],
          paint: (canvas, size) => _paint(canvas, size, frames, quiet),
        ),
      );

  void _paint(Canvas canvas, Size size, List<Rect> frames, List<Rect> quiet) {
    final w = size.width;
    final h = size.height;
    final u = size.unit;
    final phone = size.upright;
    final paper = switch (this) {
      masks => const Color(0xFF542136),
      portrait => const Color(0xFF124345),
      lineup => const Color(0xFF222342),
      proof => const Color(0xFF553044),
    };
    final middle = switch (this) {
      masks => const Color(0xFF893241),
      portrait => const Color(0xFF166260),
      lineup => const Color(0xFF423454),
      proof => const Color(0xFF953C40),
    };
    final wall = Offset.zero & size;
    canvas.drawRect(
      wall,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, h),
          [Tint.deep, paper, middle, paper, Tint.deep],
          const [0, 0.22, 0.48, 0.77, 1],
        ),
    );
    final rail = h * (phone ? 0.84 : 0.764);
    final repeat = (phone ? 156 : 139) * u;
    final ink = Tint.deep.withValues(alpha: 0.23);
    final gilt = Tint.brass.withValues(alpha: 0.32);
    final rows = this == lineup || this == proof;
    final cornice = this == portrait
        ? h * 0.087
        : phone
        ? h * 0.22
        : h * 0.232;
    final limit = this == masks && phone ? h * 0.28 : cornice;
    final band = rows ? (phone ? h * 0.85 : h * 0.78) : rail;
    for (var col = -1; col <= (w / repeat).ceil(); col++) {
      final x = w / 2 + (col - (w / repeat / 2).round()) * repeat;

      for (
        var y = col.isEven ? 0.0 : repeat * 0.55;
        y < rail;
        y += repeat * 1.1
      ) {
        if (y < limit + repeat * 0.23 ||
            y > band - repeat * 0.25 ||
            quiet.any((r) => r.inflate(repeat * 0.36).contains(Offset(x, y)))) {
          continue;
        }
        canvas.placed(Offset(x, y), scale: repeat / 150, () {
          canvas.mirrored(() {
            canvas
              ..card(
                "M-3 -6C-11 -33 -44 -36 -48 -30C-47 -8 -34 0 -18 3Q-39 14 -25 28Q-7 25 -3 8Z",
                ink,
              )
              ..thread("M-4 -8Q-4 -23 -16 -28M-10 3L-32 -11", gilt, 1.3);
          });
          canvas.disc(Offset.zero, 3.8, ink, tall: 20);
        });
      }
    }
    canvas.slab(0, band, w, h - band, Tint.ink.withValues(alpha: 0.74));
    for (var i = 0; !rows && i < (phone ? 3 : 6); i++) {
      final panel = Rect.fromLTWH(
        w * i / (phone ? 3 : 6),
        rail,
        w / (phone ? 3 : 6),
        h - rail,
      );
      canvas.drawRect(
        panel.deflate(22 * u),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4 * u
          ..color = ink,
      );
      canvas.drawRect(
        panel.deflate(29 * u),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 * u
          ..color = gilt,
      );
    }
    for (final at in [if (this == portrait || this == masks) limit, band]) {
      canvas
        ..slab(0, at - 13 * u, w, 23 * u, Tint.deep)
        ..slab(0, at - 11 * u, w, 3 * u, gilt)
        ..slab(0, at + 3 * u, w, 3 * u, Tint.brass.withValues(alpha: 0.55));
    }
    for (final box in frames) {
      final point = box.topCenter;
      if (point.dy > limit && !(phone && rows)) {
        canvas.slab(point.dx - 2 * u, limit, 4 * u, point.dy - limit, gilt);
      }
      if (!rows) {
        canvas.drawOval(
          box.shift(Offset(12 * u, 18 * u)),
          Paint()..color = Tint.deep.withValues(alpha: 0.4),
        );
      }
    }
    final lights = switch (this) {
      masks when phone => [
        Offset(w * 0.135, h * 0.583),
        Offset(w * 0.865, h * 0.583),
      ],
      portrait when phone => [
        Offset(w * 0.123, h * 0.29),
        Offset(w * 0.877, h * 0.29),
      ],
      portrait => [Offset(w * 0.469, h * 0.46)],
      proof when phone => <Offset>[],
      _ when phone => [
        Offset(w * 0.87, h * 0.323),
        Offset(w * 0.87, h * 0.532),
        Offset(w * 0.87, h * 0.741),
      ],
      _ => [Offset(w * 0.352, h * 0.473), Offset(w * 0.648, h * 0.473)],
    };
    for (final lamp in lights) {
      final scale = u * (phone ? 0.86 : 1.0);
      canvas.placed(lamp, scale: scale, () => _lamp(canvas));
    }
    if (rows) {
      for (final box in frames) {
        canvas.drawOval(
          Rect.fromCenter(
            center: box.center,
            width: box.width * 0.83,
            height: box.height * 0.86,
          ),
          Paint()..color = Tint.ink,
        );
      }
    }
  }
}

void _lamp(Canvas canvas) {
  canvas
    ..drawCircle(
      const Offset(0, -39),
      235,
      Paint()
        ..shader = ui.Gradient.radial(
          const Offset(0, -39),
          235,
          const [Color(0xCCFFAF48), Color(0x44FA7435), Color(0x00FF9732)],
          const [0, 0.36, 1],
        ),
    )
    ..card("M-45 3L0 76L45 3L0 -110Z", Tint.deep)
    ..thread("M0 118V30M-48 12H48", Tint.brass, 4)
    ..card("M-31 13L0 44L31 13Z", Tint.brass)
    ..card("M-24 0Q-39 -35 0 -101Q39 -35 24 0Z", Tint.brass)
    ..card("M-18 0Q-25 -37 0 -80Q25 -37 18 0Z", Tint.cream)
    ..spark(const Offset(0, 102), 17, Tint.brass);
}

/// A view through the gallery into the ballroom. Both partners are cut
/// from the same template, with just the detail the witness described.
class Ballroom extends StatelessWidget {
  const Ballroom({
    required this.guest,
    required this.progress,
    required this.closing,
    super.key,
  });

  final Guest guest;
  final double progress;
  final double closing;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: Cutout(
      design: const Rect.fromLTRB(-354, -170, 354, 174),
      state: (guest, progress, closing),
      paint: _paint,
    ),
  );

  void _paint(Canvas canvas) {
    final arch = cut("M-332 148V-25C-332 -188 332 -188 332 -25V148Z");
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..color = Tint.brass
      ..strokeWidth = 5;
    canvas
      ..drawPath(
        arch,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 29
          ..color = Tint.deep,
      )
      ..drawPath(arch, line)
      ..save()
      ..clipPath(arch)
      ..drawRect(
        const Rect.fromLTRB(-340, -160, 340, 155),
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(0, -140),
            const Offset(0, 145),
            const [
              Color(0xFF87384A),
              Color(0xFFF3A657),
              Color(0xFFFFDB93),
              Color(0xFFAD5550),
            ],
            const [0, 0.49, 0.86, 1],
          ),
      );
    for (final x in [-228.0, 0.0, 228.0]) {
      canvas.placed(Offset(x, 0), () {
        canvas
          ..thread(
            "M-96 129V-10A96 96 0 0 1 96 -10V129M0 -106V124M-96 -10H96M-68 -78L0 -10L68 -78",
            const Color(0x44813F43),
            6,
          )
          ..thread("M-96 96H96", const Color(0x44813F43), 7);
      });
    }
    final beat = ((progress - 0.18) / 0.82).clamp(0.0, 1.0);
    final bow = guest == Guest.pip;
    final dip = math.sin(beat * math.pi);
    final lean = bow ? beat * 0.58 : math.sin(beat * math.pi * 2) * 0.18;
    final sweep = bow ? 0.0 : math.sin(beat * math.pi * 2) * 46;
    final step = bow ? 0.0 : dip * 32;
    final span = bow ? 115.0 : 81.0 - step * 0.22;
    for (final side in [-1.0, 1.0]) {
      final left = side < 0;
      final foot = Offset(sweep + side * span, 120);
      canvas.disc(foot, 76, const Color(0x44792A35), tall: 9);
      canvas.placed(foot, flipped: !left, scale: bow ? 0.875 : 1, () {
        _dancer(
          canvas,
          left: left,
          bow: bow,
          lean: bow && !left ? 0 : lean,
          step: step * (guest == Guest.otto ? 1 : 0.6),
        );
      });
    }
    final open =
        Curves.easeOutCubic.transform((progress * 1.8).clamp(0, 1)) *
        (1 - closing);
    canvas.mirrored(() {
      canvas.placed(Offset(40 - 315 * open, 0), () {
        canvas
          ..card("M-350 -170H0Q-2 17 -38 48L4 158H-350Z", Tint.wine)
          ..card("M-350 -170H-51Q-49 -10 -72 48L-41 158H-350Z", Tint.lacquer)
          ..card("M-199 -170L-135 52L-169 158H-250L-191 51Z", Tint.wine)
          ..thread("M-350 15Q-260 71 -40 44", Tint.brass, 8);
      });
    });
    canvas
      ..restore()
      ..slab(-350, 147, 700, 17, Tint.deep)
      ..slab(-350, 146, 700, 4, Tint.brass);
  }

  void _dancer(
    Canvas canvas, {
    required bool left,
    required bool bow,
    required double lean,
    required double step,
  }) {
    const dark = Color(0xFF3B2034);
    canvas
      ..thread("M-10 -79L-26 -34L-35 0M5 -79L18 -36", dark, 14)
      ..drawLine(
        const Offset(18, -36),
        Offset(28 + step, 0),
        Paint()
          ..color = dark
          ..strokeWidth = 14,
      )
      ..disc(const Offset(-32, -2), 16, dark, tall: 7)
      ..disc(
        Offset(32 + step, -2),
        17,
        left && guest == Guest.otto ? Tint.cream : dark,
        tall: 7,
      );
    canvas.placed(const Offset(0, -75), turn: lean, () {
      canvas
        ..card(
          "M-31 14L-19 -41Q-48 -79 -17 -91L0 -100L21 -90Q38 -85 22 -41L32 14Z",
          dark,
        )
        ..disc(const Offset(0, -114), 32, dark, tall: 36);
      if (left && guest != Guest.otto) {
        canvas.placed(const Offset(-25, -137), () {
          for (var i = 0; i < 5; i++) {
            canvas.placed(
              Offset.zero,
              turn: i * 72.degrees,
              () => canvas.disc(const Offset(0, -8), 6, Tint.lacquer, tall: 9),
            );
          }
          canvas.disc(Offset.zero, 5, Tint.brass);
        });
      }
      if (!left) {
        canvas.placed(
          const Offset(4, -112),
          scale: 0.29,
          () => paintMask(canvas, bow ? Mask.hare : Mask.fox),
        );
      }
      if (bow) {
        canvas.thread("M-16 -75L-44 -40L-13 -21M11 -75L31 -45L29 0", dark, 12);
        return;
      }
      canvas.thread("M-15 -76L-54 -26L-87 -11M11 -74L46 -47L84 -80", dark, 13);
      canvas.disc(const Offset(84, -80), 10, dark);
    });
  }
}
