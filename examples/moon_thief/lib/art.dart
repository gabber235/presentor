import "dart:math" as math;
import "dart:ui" as ui;

import "package:material_ui/material_ui.dart";
import "package:moon_thief/case.dart";
import "package:moon_thief/look.dart";

/// The brass moon with its little face, 121 units from middle to rim.
void paintMoon(Canvas canvas) {
  canvas
    ..card("M48 -111 A121 121 0 1 0 109 52 A106 106 0 0 1 48 -111", Tint.brass)
    ..card("M48 -111 A121 121 0 0 0 -75 83 Q-135 -37 48 -111", Tint.cream)
    ..thread("M-99 -16Q-88 -4 -76 -17M-95 30Q-82 38 -73 29", Tint.wine, 5)
    ..card("M-73 -14L-64 12L-77 10", Tint.wine)
    ..disc(const Offset(-99, 11), 7, Tint.lacquer)
    ..spark(const Offset(40, -24), 24, Tint.cream);
}

/// The box around [paintMoon].
const moonDesign = Rect.fromLTRB(-150, -130, 130, 130);

/// The stars of one page [size] large, twinkling by [time] in seconds.
void paintStars(Canvas canvas, Size size, double time, List<Rect> quiet) {
  final unit = size.unit;
  final random = math.Random(7);
  final count = (size.width * size.height / (unit * unit) / 23000).round();
  for (var index = 0; index < count; index++) {
    final at = Offset(
      random.nextDouble() * size.width,
      random.nextDouble() * size.height,
    );
    final kind = random.nextInt(8);
    final phase = random.nextDouble() * math.pi * 2;
    final pace = 0.5 + random.nextDouble();
    final radius =
        (kind < 6 ? 1.3 + kind % 3 : 10.0 + random.nextInt(18)) * unit;
    if (quiet.any((rect) => rect.inflate(radius + 14 * unit).contains(at))) {
      continue;
    }
    final shine = 0.62 + 0.38 * math.sin(time * pace + phase);
    final color = (kind == 7 ? Tint.cream : Tint.brass).withValues(
      alpha: shine,
    );
    if (kind < 6) {
      canvas.disc(at, radius, color);
    } else {
      canvas.spark(at, radius, color);
    }
  }
}

/// The hairline gilt frame of a page [size] large.
void paintGilt(Canvas canvas, Size size) {
  final unit = size.unit;
  final corner = Path()
    ..moveTo(36 * unit, size.height / 2)
    ..lineTo(36 * unit, 98 * unit)
    ..quadraticBezierTo(100 * unit, 98 * unit, 100 * unit, 36 * unit)
    ..lineTo(size.width / 2, 36 * unit);
  final line = Paint()
    ..color = Tint.brass
    ..style = PaintingStyle.stroke
    ..strokeWidth = math.max(1, 2 * unit);
  for (final (across, down) in [
    (1.0, 1.0),
    (-1.0, 1.0),
    (1.0, -1.0),
    (-1.0, -1.0),
  ]) {
    canvas
      ..save()
      ..translate(across < 0 ? size.width : 0, down < 0 ? size.height : 0)
      ..scale(across, down)
      ..drawPath(corner, line)
      ..spark(Offset(62 * unit, 60 * unit), 21 * unit, Tint.brass)
      ..restore();
  }
}

void _window(Canvas canvas, Offset at, double width, double height) {
  void arch(double inset, Color color) {
    final half = width / 2 - inset;
    final path = Path()
      ..moveTo(-half, height)
      ..lineTo(-half, half + inset)
      ..arcToPoint(Offset(half, half + inset), radius: Radius.circular(half))
      ..lineTo(half, height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  canvas.placed(at, () {
    arch(0, Tint.brass);
    arch(5, Tint.cream);
    canvas
      ..drawLine(
        Offset.zero,
        Offset(0, height),
        Paint()
          ..color = Tint.slate
          ..strokeWidth = 5,
      )
      ..drawLine(
        Offset(-width / 2, height * 0.55),
        Offset(width / 2, height * 0.55),
        Paint()
          ..color = Tint.slate
          ..strokeWidth = 5,
      )
      ..slab(-width * 0.68, height, width * 1.36, 8, Tint.deep);
  });
}

void _tower(Canvas canvas, double wave) {
  canvas
    ..slab(-65, 0, 130, 480, Tint.slate)
    ..slab(10, 0, 55, 480, Tint.deep)
    ..card("M-94 15Q-40 -35 0 -236 Q39 -32 94 15Z", Tint.deep)
    ..card("M-94 15Q-40 -35 0 -236Q-3 -78 32 15Z", Tint.sea);
  for (var row = 0; row < 6; row++) {
    canvas.drawLine(
      Offset(-85.0 + 10 * row, 8.0 - 21 * row),
      Offset(22.0 + 6 * row, 8.0 - 21 * row),
      Paint()
        ..color = Tint.ink
        ..strokeWidth = 3,
    );
  }
  canvas.thread("M0 -214V-294", Tint.deep, 7);
  canvas.save();
  canvas.translate(0, -269);
  canvas.transform(Matrix4.skewY(wave * 0.16).storage);
  canvas.translate(0, 269);
  canvas.card("M0 -292Q51 -326 94 -283Q51 -299 0 -246Z", Tint.lacquer);
  canvas.restore();
  canvas.disc(const Offset(0, -229), 10, Tint.brass);
  _window(canvas, const Offset(0, 59), 45, 104);
  canvas.slab(-74, 196, 148, 13, Tint.sea);
  _window(canvas, const Offset(-15, 252), 31, 76);
}

void _fern(Canvas canvas, double sway) {
  for (var leaf = 0; leaf < 9; leaf++) {
    canvas.placed(
      Offset.zero,
      turn: (-75 + 18 * leaf).degrees + sway * (0.02 + 0.006 * leaf),
      scale: const [1.0, 1.3, 1.6][leaf % 3],
      () => canvas
        ..card(
          "M0 0Q-31 -103 0 -156Q24 -74 0 0",
          leaf.isEven ? Tint.deep : Tint.sea,
        )
        ..thread("M0 0V-116", Tint.ink, 3),
    );
  }
}

/// Where the lit doorway of [paintHouse] is, the point a visitor walks to.
const houseDoor = Offset(0, 164);

/// Moth House without its garden: two crooked turrets, a clock and a lit
/// door. Its flags wave by [wave], from -1 to 1.
void paintHouse(Canvas canvas, {double wave = 0}) {
  canvas
    ..card("M-562 320Q-250 83 500 206L734 534H-695Z", Tint.deep)
    ..slab(-348, -90, 696, 449, Tint.slate)
    ..card("M-414 -70L-272 -250H277L418 -70Z", Tint.deep);
  for (final across in const [-300.0, -180.0, -60.0, 60.0, 180.0, 300.0]) {
    _window(canvas, Offset(across, -14), 48, 90);
  }
  canvas
    ..placed(const Offset(-334, -145), scale: 0.82, () => _tower(canvas, wave))
    ..placed(const Offset(320, -195), scale: 1.02, () => _tower(canvas, -wave))
    ..slab(-172, -205, 342, 518, Tint.ink)
    ..card("M-211 -171L0 -415L211 -171Z", Tint.sea)
    ..card("M-177 -172L0 -376L177 -172Z", Tint.ink)
    ..disc(const Offset(0, -252), 54, Tint.brass)
    ..disc(const Offset(0, -252), 47, Tint.deep);
  for (var hour = 0; hour < 12; hour++) {
    canvas.placed(
      const Offset(0, -252),
      turn: (30 * hour).degrees,
      () => canvas.slab(-2, -43, 4, 8, Tint.cream),
    );
  }
  canvas.thread("M-21 -273L0 -252V-286", Tint.cream, 6);
  for (final across in const [-94.0, 0.0, 94.0]) {
    _window(canvas, Offset(across, -130), 53, 99);
  }
  canvas
    ..card("M-79 271V104a79 79 0 0 1 158 0V271Z", Tint.sea)
    ..card("M-61 271V104a61 61 0 0 1 122 0V271Z", Tint.brass)
    ..card("M-52 271V109a52 52 0 0 1 104 0V271Z", Tint.cream)
    ..card("M-48 103L12 135V271H-48Z", Tint.lacquer)
    ..disc(const Offset(0, 205), 6, Tint.brass);
  for (var step = 0; step < 5; step++) {
    canvas.slab(
      -90.0 - 19 * step,
      271.0 + 22 * step,
      180.0 + 38 * step,
      11,
      step.isEven ? Tint.sea : Tint.slate,
    );
  }
}

/// The garden in front of [paintHouse], its leaves swaying by [sway].
void paintGarden(Canvas canvas, {double sway = 0}) {
  const clumps = [
    (Offset(-349, 367), -23.0, 1.07),
    (Offset(337, 360), 26.0, 1.21),
    (Offset(502, 382), -14.0, 1.8),
    (Offset(-540, 420), 12.0, 1.3),
  ];
  for (final (at, turn, scale) in clumps) {
    canvas.placed(
      at,
      turn: turn.degrees,
      scale: scale,
      () => _fern(canvas, sway),
    );
  }
}

/// One side of the tied back curtain, in a frame of 1920 by 1080 units
/// whose left edge is the wing.
void paintSwag(Canvas canvas) {
  canvas
    ..card(
      "M0 0H690Q512 212 330 216Q298 403 119 594Q236 866 261 1080H0Z",
      Tint.wine,
    )
    ..card(
      "M0 0H634Q470 167 291 174Q256 394 99 580Q166 313 141 134Q110 461 "
      "48 519L0 572Z",
      Tint.lacquer,
    )
    ..card("M0 1080Q112 848 87 621Q214 872 178 1080Z", Tint.lacquer)
    ..thread(
      "M4 617Q94 598 138 575M0 629Q122 609 142 590M125 594Q290 396 330 "
      "216Q513 213 691 -2",
      Tint.brass,
      9,
    )
    ..card("M132 598L163 714L211 698Z", Tint.brass)
    ..disc(const Offset(153, 635), 15, Tint.brass);
}

/// One half of the drawn curtain, 1000 by 1080 units, hanging from the
/// left wing to the middle of the stage.
void paintDrape(Canvas canvas) {
  canvas.slab(-40, 0, 1040, 1080, Tint.lacquer);
  for (var fold = 0; fold < 7; fold++) {
    final across = 60.0 + fold * 142;
    canvas.card(
      "M$across 0Q${across + 46} 520 ${across - 8} 1080H${across + 52}"
      "Q${across + 96} 540 ${across + 58} 0Z",
      Tint.wine,
    );
  }
  canvas
    ..slab(-40, 1010, 1040, 10, Tint.brass)
    ..slab(-40, 1034, 1040, 4, Tint.brass);
}

/// The pull cord, [length] units long from its top, with its tassel.
void paintCord(Canvas canvas, double length) {
  canvas
    ..drawLine(
      Offset.zero,
      Offset(0, length),
      Paint()
        ..color = Tint.brass
        ..strokeWidth = 7,
    )
    ..save()
    ..translate(0, length)
    ..disc(const Offset(0, 14), 20, Tint.brass)
    ..card("M-22 26L-34 128H34L22 26Z", Tint.brass);
  for (final across in const [-16.0, 0.0, 16.0]) {
    canvas.drawLine(
      Offset(across * 0.7, 44),
      Offset(across * 1.4, 122),
      Paint()
        ..color = Tint.wine
        ..strokeWidth = 3,
    );
  }
  canvas.restore();
}

/// Where the star is cut into [paintStand].
const standStar = Offset(0, 150);

/// The stand the moon sits on, with a star cut into it that glows by
/// [lit], from 0 to 1. Its top is at the origin.
void paintStand(Canvas canvas, {double lit = 0, bool star = true}) {
  canvas
    ..slab(-123, 26, 246, 250, Tint.wine)
    ..slab(-154, 0, 308, 40, Tint.lacquer)
    ..slab(-154, 0, 308, 9, Tint.brass)
    ..slab(-93, 72, 186, 204, Tint.deep);
  if (!star) return;
  canvas.spark(
    const Offset(0, 150),
    57 + 9 * lit,
    Color.lerp(Tint.wine, Tint.brass, 0.35 + 0.65 * lit)!,
    turn: lit * math.pi / 2,
  );
  if (lit > 0) {
    canvas.ring(
      const Offset(0, 150),
      70 + 26 * lit,
      Tint.brass.withValues(alpha: 0.55 * (1 - (lit * 2 - 1).abs())),
      4,
    );
  }
}

/// The box around [paintStand].
const standDesign = Rect.fromLTRB(-170, -10, 170, 280);

/// The camera on its three legs, its lens at the origin.
void paintCamera(Canvas canvas, {double blink = 0}) {
  canvas
    ..thread("M-40 96L-112 420M40 96L112 420M0 96V420", Tint.deep, 12)
    ..slab(-128, -92, 256, 190, Tint.lacquer)
    ..slab(-128, 62, 256, 36, Tint.wine)
    ..slab(-150, -116, 300, 30, Tint.deep)
    ..slab(-150, -116, 300, 7, Tint.brass)
    ..slab(58, -146, 54, 32, Tint.wine)
    ..disc(Offset.zero, 74, Tint.brass)
    ..disc(Offset.zero, 62, Tint.deep)
    ..disc(Offset.zero, 44 * (1 - blink), Tint.slate)
    ..spark(const Offset(-16, -18), 15 * (1 - blink), Tint.cream)
    ..disc(const Offset(-98, -62), 9, Tint.brass);
}

/// The box around [paintCamera].
const cameraDesign = Rect.fromLTRB(-160, -150, 160, 430);

/// A dancing shoe, its toe to the right, 120 units long, with a fox's paw
/// print on its toe when [paw] names its colour.
void paintShoe(Canvas canvas, Color color, {Color? paw}) {
  canvas
    ..card("M-58 -34L-30 -40Q-22 -14 6 -6Q46 2 62 16V30H-58Z", color)
    ..slab(-58, 30, 26, 12, color);
  if (paw == null) return;
  canvas.disc(const Offset(30, 14), 9, paw);
  for (final toe in const [Offset(15, 1), Offset(29, -4), Offset(44, 2)]) {
    canvas.disc(toe, 4.5, paw);
  }
}

void _eyes(Canvas canvas, {bool open = false}) {
  canvas.mirrored(() {
    if (open) {
      canvas.drawPath(
        cut("M-88 -24Q-43 -52 -20 -6Q-66 16 -88 -24Z"),
        Paint()..blendMode = BlendMode.clear,
      );
    } else {
      canvas.card("M-88 -24Q-43 -52 -20 -6Q-66 16 -88 -24Z", Tint.deep);
    }
    canvas.thread("M-84 -12Q-46 14 -19 0", Tint.ink, 3);
  });
}

const _hareEar = "M-25 -60C-144 -341 -32 -353 -8 -157L0 -66Z";
const _hareHead =
    "M-103 -67Q0 -144 103 -67Q99 18 42 46L0 76L-42 46Q-99 18 -103 -67";
const _foxHead =
    "M0 -88L61 -90L125 -173L118 -34L154 -4L74 33L0 108L-74 33L-154 -4 "
    "L-118 -34L-125 -173L-61 -90Z";
const _owlHead =
    "M-142 -136Q-35 -91 0 -130Q35 -91 142 -136Q112 -77 136 -37Q166 56 0 "
    "105Q-166 56 -136 -37Q-112 -77 -142 -136Z";

void _secondEar(Canvas canvas, VoidCallback paint) {
  canvas
    ..save()
    ..scale(-1, 1)
    ..translate(0, -60)
    ..rotate(13.degrees)
    ..translate(0, 60);
  paint();
  canvas.restore();
}

/// The two long ears of the hare, in [color], with their inner side when
/// [lined].
void paintEars(Canvas canvas, Color color, {bool lined = false}) {
  void ear() {
    canvas.card(_hareEar, color);
    if (lined) canvas.card("M-31 -103Q-96 -292 -51 -260L-14 -113", Tint.sea);
  }

  ear();
  _secondEar(canvas, ear);
}

/// The outline of [mask] as one shape, as a camera would catch it against
/// the light.
Path maskOutline(Mask mask) => switch (mask) {
  Mask.fox => cut(_foxHead),
  Mask.owl => cut(_owlHead),
  Mask.hare => _hareOutline,
};

final Path _hareOutline = () {
  final turn = Matrix4.identity()
    ..scaleByDouble(-1, 1, 1, 1)
    ..translateByDouble(0, -60, 0, 1)
    ..rotateZ(13.degrees)
    ..translateByDouble(0, 60, 0, 1);
  final ears = Path.combine(
    PathOperation.union,
    cut(_hareEar),
    cut(_hareEar).transform(turn.storage),
  );
  return Path.combine(PathOperation.union, ears, cut(_hareHead));
}();

/// A mask of the house, 150 units from its middle to a cheek. With [worn]
/// its eyes are holes a face shows through.
void paintMask(Canvas canvas, Mask mask, {bool worn = false}) {
  if (worn) canvas.saveLayer(null, Paint());
  switch (mask) {
    case Mask.fox:
      canvas.card(_foxHead, Tint.lacquer);
      canvas.mirrored(
        () => canvas
          ..card("M-102 -123L-70 -79L-99 -68Z", Tint.wine)
          ..card("M-130 -9Q-41 -61 0 94L-80 17Z", Tint.cream),
      );
      canvas.card("M-23 76H23L0 104Z", Tint.deep);
    case Mask.owl:
      canvas.card(_owlHead, Tint.brass);
      canvas.mirrored(() {
        canvas
          ..disc(const Offset(-58, -9), 64, Tint.cream)
          ..disc(const Offset(-58, -9), 54, Tint.wine)
          ..disc(const Offset(-58, -9), 50, Tint.brass);
        for (final across in const [-104, -82, -60]) {
          canvas.card("M$across 49l16 7l-6 10Z", Tint.wine);
        }
      });
      canvas.card("M-21 25L0 13L21 25L0 76Z", Tint.lacquer);
    case Mask.hare:
      paintEars(canvas, Tint.foam, lined: true);
      canvas.card(_hareHead, Tint.foam);
      canvas.mirrored(
        () => canvas
          ..disc(const Offset(-23, 33), 25, Tint.cream, tall: 24)
          ..thread("M-35 31L-142 12M-41 41L-144 51", Tint.brass, 3),
      );
      canvas.card("M-16 21H16L0 38", Tint.wine);
  }
  _eyes(canvas, open: worn);
  canvas.spark(const Offset(0, -44), 13, Tint.cream);
  if (worn) canvas.restore();
}

/// The round plaque a mask hangs on, 226 units from middle to rim, with
/// the ribbon that ties the mask on as far as [tied], from 0 to 1.
void paintPlaque(Canvas canvas, {double tied = 0}) {
  canvas
    ..disc(Offset.zero, 226, Tint.slate)
    ..disc(Offset.zero, 209, Tint.ink)
    ..ring(Offset.zero, 200, Tint.brass, 2)
    ..spark(const Offset(0, 200), 13, Tint.brass)
    ..disc(const Offset(0, -226), 13, Tint.brass);
  if (tied <= 0) return;
  final ribbon = Paint()
    ..color = Tint.cream
    ..style = PaintingStyle.stroke
    ..strokeWidth = 9
    ..strokeCap = StrokeCap.round;
  canvas.mirrored(() {
    final whole = cut("M-150 12Q-196 40 -178 96Q-166 136 -196 168");
    for (final metric in whole.computeMetrics()) {
      canvas.drawPath(metric.extractPath(0, metric.length * tied), ribbon);
    }
  });
}

/// The box around a plaque and the mask on it, ears not counted.
const plaqueDesign = Rect.fromLTRB(-240, -240, 240, 240);

/// How a guest in a frame holds their face.
@immutable
class Face {
  const Face({
    this.smile = 0,
    this.gaze = Offset.zero,
    this.flower = 0,
    this.askew = 1,
    this.ears = 0,
  });

  /// How far the mouth smiles, from 0 to 1.
  final double smile;

  /// Where the eyes look, each axis from -1 to 1.
  final Offset gaze;

  /// How far Nell's flower has turned, in turns.
  final double flower;

  /// How crooked Otto's glasses sit, from 0 (straight) to 1.
  final double askew;

  /// How far the hare's ears have come up behind the head, from 0 to 1.
  final double ears;

  @override
  bool operator ==(Object other) =>
      other is Face &&
      other.smile == smile &&
      other.gaze == gaze &&
      other.flower == flower &&
      other.askew == askew &&
      other.ears == ears;

  @override
  int get hashCode => Object.hash(smile, gaze, flower, askew, ears);
}

const _dress = "M-202 278Q-198 164 -53 132L61 132Q206 167 208 278Z";
const _head = "M-116 -121Q0 -237 116 -121L105 33Q94 118 0 142Q-91 122 -106 37Z";

void _bust(Canvas canvas, Color dress, Color skin, {bool earrings = true}) {
  canvas
    ..card(_dress, dress)
    ..drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-43, 68, 86, 118),
        const Radius.circular(30),
      ),
      Paint()..color = skin,
    )
    ..card("M-43 110L43 102V149L-43 179Z", Tint.wine)
    ..mirrored(() {
      canvas.disc(const Offset(-110, 5), 27, skin, tall: 34);
      if (earrings) canvas.disc(const Offset(-122, 42), 14, Tint.brass);
    })
    ..card(_head, skin);
}

void _features(Canvas canvas, Face face, Color brow, {bool mouth = true}) {
  canvas.mirrored(() {
    canvas
      ..card("M-84 -4Q-56 -33 -28 -4Q-54 15 -84 -4", Tint.cream)
      ..thread("M-87 -26Q-60 -46 -29 -30", brow, 8)
      ..disc(const Offset(-78, 30), 19, Tint.blush, tall: 10);
  });
  for (final side in const [-1.0, 1.0]) {
    canvas.disc(
      Offset(side * 51 + face.gaze.dx * 9, -6 + face.gaze.dy * 6),
      12,
      Tint.deep,
    );
  }
  canvas.card("M6 -14L-12 40L14 38Z", Tint.wine);
  if (!mouth) return;
  canvas
    ..save()
    ..translate(0, 62)
    ..scale(1, 0.3 + 0.7 * face.smile)
    ..translate(0, -62)
    ..card("M-35 66Q-7 58 0 63Q18 60 36 61Q3 96 -35 66", Tint.wine)
    ..restore();
}

void _collar(Canvas canvas, String shape, Color color) {
  canvas
    ..mirrored(() => canvas.card(shape, color))
    ..spark(const Offset(0, 192), 15, Tint.brass);
}

void _nell(Canvas canvas, Face face) {
  for (final (at, radius) in const [
    (Offset(-98, -113), 104.0),
    (Offset(76, -146), 111.0),
    (Offset(-136, 6), 79.0),
    (Offset(124, 4), 91.0),
  ]) {
    canvas.disc(at, radius, Tint.ink);
  }
  _bust(canvas, Tint.lacquer, const Color(0xFFE69B72));
  canvas.card(
    "M-129 25Q-99 -60 -19 -90Q57 -111 57 -157Q61 -75 123 -22L136 -169L14 "
    "-217L-115 -148Z",
    Tint.ink,
  );
  canvas.placed(
    const Offset(-95, -161),
    turn: face.flower * math.pi * 2,
    () => paintFlower(canvas),
  );
  _features(canvas, face, Tint.ink);
  _collar(canvas, "M-48 131L0 192L-49 241L-108 151Z", Tint.cream);
}

/// Nell's flower: five petals around a star, 60 units from middle to tip.
void paintFlower(Canvas canvas, {Color color = Tint.lacquer}) {
  for (var petal = 0; petal < 5; petal++) {
    canvas.placed(
      Offset.zero,
      turn: (72 * petal).degrees,
      () => canvas.disc(const Offset(0, -31), 17, color, tall: 29),
    );
  }
  canvas.spark(Offset.zero, 19, Tint.brass);
}

void _otto(Canvas canvas, Face face) {
  const skin = Color(0xFFAF6047);
  canvas
    ..disc(const Offset(0, -95), 161, Tint.deep, tall: 146)
    ..disc(const Offset(0, 55), 125, Tint.deep, tall: 133);
  _bust(canvas, Tint.sea, skin, earrings: false);
  canvas
    ..card(
      "M-133 -38L-93 -118Q-14 -73 86 -139L123 -25V-144L0 -189L-133 -156Z",
      Tint.deep,
    )
    ..card("M-106 49Q0 143 106 49Q97 162 0 165Q-103 145 -106 49", Tint.deep);
  _features(canvas, face, Tint.deep, mouth: false);
  canvas.placed(
    Offset(0, -4 - 7 * face.askew),
    turn: (-7 * face.askew).degrees,
    () => canvas
      ..mirrored(() => canvas.ring(const Offset(-56, 0), 40, Tint.brass, 6))
      ..thread("M-16 -5H16", Tint.brass, 6),
  );
  canvas.placed(
    Offset(0, -6 * face.smile),
    () => canvas.mirrored(
      () => canvas.card("M0 54Q-20 29 -85 70Q-38 87 0 68", Tint.deep),
    ),
  );
  _collar(canvas, "M-48 131L0 192L-49 241L-108 151Z", Tint.cream);
}

void _pip(Canvas canvas, Face face) {
  const hair = Color(0xFFBA4135);
  canvas.card(
    "M-174 116L-140 -151Q0 -295 140 -140L183 105L75 152L0 95L-113 153Z",
    hair,
  );
  _bust(canvas, Tint.cream, const Color(0xFFF0B188));
  canvas.card(
    "M-136 -31L-127 -163Q0 -279 127 -151L129 -49L61 -55L51 -98L38 -52L-36 "
    "-53L-43 -91L-58 -55Z",
    hair,
  );
  _features(canvas, face, hair);
  _collar(canvas, "M-46 137L0 192L-94 229L-127 156Z", Tint.sea);
}

void _ovalFrame(Canvas canvas) {
  const outer = Rect.fromLTRB(-230, -301, 230, 301);
  const inner = Rect.fromLTRB(-213, -284, 213, 284);
  Paint gilt(double width) => Paint()
    ..color = Tint.brass
    ..style = PaintingStyle.stroke
    ..strokeWidth = width;
  canvas
    ..drawOval(outer, Paint()..color = Tint.wine)
    ..drawOval(outer, gilt(8))
    ..drawOval(inner, Paint()..color = Tint.ink)
    ..drawOval(inner, gilt(2));
}

void _ovalSparks(Canvas canvas) {
  canvas
    ..spark(const Offset(0, -301), 30, Tint.brass)
    ..spark(const Offset(0, 301), 30, Tint.brass)
    ..spark(const Offset(-230, 0), 22, Tint.cream)
    ..spark(const Offset(230, 0), 22, Tint.cream);
}

/// The portrait of [guest] in its oval frame, 301 units from its middle to
/// its top.
void paintPortrait(Canvas canvas, Guest guest, Face face) {
  _ovalFrame(canvas);
  const glass = Rect.fromLTRB(-199, -271, 199, 271);
  canvas
    ..save()
    ..clipPath(Path()..addOval(glass))
    ..drawOval(
      glass,
      Paint()
        ..color = switch (guest) {
          Guest.nell => Tint.sea,
          Guest.otto => Tint.lacquer,
          Guest.pip => const Color(0xFFE3A940),
        },
    )
    ..translate(0, 12);
  switch (guest) {
    case Guest.nell:
      _nell(canvas, face);
    case Guest.otto:
      _otto(canvas, face);
    case Guest.pip:
      _pip(canvas, face);
  }
  canvas.restore();
  if (face.ears > 0) {
    canvas.placed(
      Offset(0, -4 - 20 * face.ears),
      scale: face.ears,
      () => paintEars(canvas, Tint.foam, lined: true),
    );
  }
  _ovalSparks(canvas);
}

/// The back of [guest]'s frame, engraved with what they said.
void paintPortraitBack(Canvas canvas, Guest guest) {
  _ovalFrame(canvas);
  canvas.drawOval(
    const Rect.fromLTRB(-199, -271, 199, 271),
    Paint()..color = Tint.wine,
  );
  final line = Paint()
    ..color = Tint.brass
    ..style = PaintingStyle.stroke
    ..strokeWidth = 7
    ..strokeJoin = StrokeJoin.round;
  void engrave(Offset at, double scale, Path shape, {double turn = 0}) =>
      canvas.placed(
        at,
        scale: scale,
        turn: turn,
        () => canvas.drawPath(shape, line..strokeWidth = 7 / scale),
      );
  final shoe = cut("M-58 -34L-30 -40Q-22 -14 6 -6Q46 2 62 16V42H-58Z");
  switch (guest) {
    case Guest.nell:
      engrave(const Offset(0, -92), 0.72, maskOutline(Mask.fox));
      engrave(const Offset(-66, 116), 1.05, shoe, turn: -18.degrees);
      engrave(const Offset(70, 136), 1.05, shoe, turn: 12.degrees);
    case Guest.otto:
      engrave(const Offset(0, -92), 0.72, maskOutline(Mask.fox));
      engrave(const Offset(0, 126), 1.5, shoe);
      for (final toe in const [
        Offset(26, 118),
        Offset(48, 112),
        Offset(70, 122),
      ]) {
        canvas.disc(toe, 7, Tint.brass);
      }
      canvas.disc(const Offset(48, 142), 13, Tint.brass);
    case Guest.pip:
      engrave(const Offset(0, 88), 0.62, maskOutline(Mask.hare));
      final petals = Path();
      for (var petal = 0; petal < 5; petal++) {
        final turn = Matrix4.rotationZ((72 * petal).degrees);
        petals.addPath(
          Path()..addOval(
            Rect.fromCenter(
              center: const Offset(0, -31),
              width: 34,
              height: 58,
            ),
          ),
          Offset.zero,
          matrix4: turn.storage,
        );
      }
      engrave(const Offset(0, -178), 1.1, petals);
  }
  _ovalSparks(canvas);
}

/// The box around a portrait, the sparks on its frame included.
const portraitDesign = Rect.fromLTRB(-262, -334, 262, 334);

const _figure =
    "M-555 474Q-499 301 -308 258L-301 202Q-346 181 -334 71Q-329 -18 -226 "
    "5Q-160 31 -163 91L-134 130L-158 137Q-159 212 -230 205L-216 240L-126 "
    "274L-8 221L111 102L130 133L40 283L-153 416L-94 502Z";

/// Where the star on the stand is in the photograph.
const photoStar = Offset(254, 318);

/// Where the mask's head is in the photograph, and how it is turned and
/// scaled against [paintMask].
const photoHead = Offset(-232, 127);

/// The photograph: a figure in a mask with two long ears lifts the moon
/// from the star stand, against the lamp.
void paintPhoto(Canvas canvas) {
  const picture = Rect.fromLTWH(-602, -381, 1192, 760);
  const lamp = Offset(-55, 110);
  canvas
    ..slab(-625, -390, 1260, 834, Tint.deep)
    ..slab(-636, -413, 1260, 829, Tint.cream)
    ..save()
    ..clipRect(picture)
    ..drawRect(picture, Paint()..color = Tint.amber)
    ..disc(lamp, 453, Tint.glow);
  for (var ray = 0; ray < 12; ray++) {
    canvas.placed(
      lamp,
      turn: (30 * ray).degrees,
      () => canvas.card("M-52 -500L0 0L45 -500", Tint.cream),
    );
  }
  canvas
    ..disc(lamp, 297, Tint.cream)
    ..slab(-548, -380, 24, 785, Tint.wine)
    ..slab(458, -380, 24, 785, Tint.wine)
    ..slab(-602, -232, 1192, 25, Tint.wine)
    ..slab(134, 200, 246, 198, Tint.wine)
    ..slab(105, 174, 308, 40, Tint.ink)
    ..slab(164, 246, 185, 173, Tint.ink)
    ..spark(photoStar, 57, Tint.brass)
    ..card(_figure, Tint.ink)
    ..placed(
      photoHead,
      turn: -6.degrees,
      scale: 1.03,
      () => canvas.drawPath(maskOutline(Mask.hare), Paint()..color = Tint.ink),
    )
    ..card(
      "M100 121L113 69Q110 23 122 39L133 68L170 6Q178 -4 185 4L160 56L203 "
      "23Q217 13 219 27L186 61L219 51Q237 49 226 66L163 117L129 139Z",
      Tint.ink,
    )
    ..card(
      "M-228 249Q-155 228 -124 188L-109 260L-159 293L-116 320L-118 349L-272 "
      "304Z",
      Tint.ink,
    )
    ..placed(const Offset(265, 41), turn: 7.degrees, scale: 1.03, () {
      paintMoon(canvas);
    })
    ..card("M105 122L164 88L191 102L145 135L130 144Z", Tint.ink)
    ..restore();
}

/// The box around [paintPhoto].
const photoDesign = Rect.fromLTRB(-640, -416, 640, 446);

/// The gloved thumb of whoever holds the photograph, 570 units wide. The
/// middle of its round tip is at the origin and it reaches down.
void paintThumb(Canvas canvas) {
  RRect pad(Rect box) =>
      RRect.fromRectAndRadius(box, Radius.circular(box.width / 2));
  canvas
    ..drawRRect(
      pad(const Rect.fromLTWH(-285, -285, 570, 2400)),
      Paint()..color = Tint.deep,
    )
    ..drawRRect(
      pad(const Rect.fromLTWH(-196, -236, 392, 430)),
      Paint()..color = Tint.slate,
    )
    ..thread("M-285 560Q0 650 285 560M-285 610Q0 700 285 610", Tint.brass, 9);
}

/// The toy boat, its waterline at the origin.
void paintBoat(Canvas canvas, {double star = 1}) {
  canvas
    ..card("M-320 -58Q-51 -14 294 -72L207 77H-214Z", Tint.deep)
    ..thread("M-287 -29Q-39 13 274 -43", Tint.brass, 7);
  for (var port = 0; port < 6; port++) {
    canvas.disc(Offset(-161.0 + 64 * port, 22), 10, Tint.brass);
  }
  canvas
    ..slab(-41, -481, 12, 455, Tint.deep)
    ..card("M-55 -437Q-105 -243 -293 -94L-55 -87Z", Tint.cream)
    ..card("M-17 -386Q178 -245 206 -104L-14 -71Z", Tint.lacquer)
    ..card("M-34 -482Q55 -502 130 -448Q35 -471 -34 -414Z", Tint.brass);
  if (star > 0) canvas.spark(boatStar, 46 * star, Tint.cream);
}

/// Where the star on the red sail of [paintBoat] is.
const boatStar = Offset(64, -196);

/// One row of paper waves across [width] units, moved [drift] units along.
void paintWaves(
  Canvas canvas,
  double width, {
  required Color color,
  required Color crest,
  double drift = 0,
}) {
  const tile = 173.0;
  final start = (drift % tile) - tile;
  for (var across = start; across < width; across += tile) {
    canvas.placed(
      Offset(across, 0),
      () => canvas
        ..card("M0 0Q91 5 148 -69Q120 -19 173 0V400H0Z", color)
        ..thread("M15 17Q90 9 125 -24", crest, 4),
    );
  }
}

/// The dark of a closing shutter over a page [size] large, shut as far as
/// [shut], from 0 to 1.
void paintShutter(Canvas canvas, Size size, double shut) {
  if (shut <= 0) return;
  final center = size.center(Offset.zero);
  final reach = size.longestSide * 0.75;
  final radius = reach * (1 - shut);
  canvas.drawPath(
    Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      Path()..addPolygon([
        for (var blade = 0; blade < 6; blade++)
          center +
              Offset.fromDirection((60 * blade).degrees + shut * 1.2, radius),
      ], true),
    ),
    Paint()..color = Tint.deep,
  );
}

/// An arrow that turns back on itself, for starting over, 40 units from
/// its middle to its rim.
void paintReturn(Canvas canvas, Color color) {
  canvas
    ..drawArc(
      Rect.fromCircle(center: Offset.zero, radius: 30),
      -40.degrees,
      -270.degrees,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeCap = ui.StrokeCap.round,
    )
    ..card("M10 -44L44 -22L8 -4Z", color);
}
