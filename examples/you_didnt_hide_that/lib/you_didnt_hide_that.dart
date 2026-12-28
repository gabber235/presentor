import "package:flutter/widgets.dart";
import "package:presentor/motion.dart";
import "package:presentor/presentor.dart";
import "package:you_didnt_hide_that/pixels.dart";

final _pixels = [
  for (final digit in passCode.split(""))
    for (final v in blocks[int.parse(digit)]) Color.fromARGB(255, v, v, v),
];

/// A vote, a visual puzzle and a safer way to share a screenshot.
final hidingDeck = Deck(
  title: "Presentor",
  plannedDuration: 137.seconds,
  slides: orbitSlides([
    Opening(
      "vote",
      "Which PowerPoint slide is safe to send?",
      choices: const {
        "Cropped": _Pass(crop: 1),
        "Pixelated": _Pass(mosaic: true),
        "Boxed": _Pass(cover: 1),
      },
      cues: [
        (
          "One Moon pass. Three ways to hide its number. Hands up for the one you’d send. [Wait for the vote.]",
          10.seconds,
        ),
      ],
    ),
    OrbitScene(
      "reveal",
      "What did you actually send?",
      _reveal,
      rotating: true,
      cues: [
        (
          "PowerPoint usually keeps the part outside the crop. There’s the twenty nine. I’m saving the last two digits for you.",
          9.seconds,
        ),
        (
          "That black rectangle is a separate shape. Move it and the same number is still underneath.",
          7.seconds,
        ),
        (
          "What about the middle one? This time the picture really has changed. Have we got away with it?",
          7.seconds,
        ),
      ],
    ),
    OrbitScene(
      "match",
      "Read the pixels",
      _match,
      cues: [
        (
          "One square shows how much ink was in that patch. Look at the dark strokes in the first two digits.",
          8.seconds,
        ),
        (
          "Same typed digits, same font and size, same grid. What are the last two? [Let them call out both. Wait before you click.]",
          16.seconds,
        ),
        (
          "Seven and four. You just read my pass. Nobody had to put the original pixels back.",
          7.seconds,
        ),
      ],
    ),
    Counts(
      "pairs",
      "Two digits. Ten choices each.",
      const {"Pairs\n10 × 10": 100, "Checks\n10 + 10": 20},
      cues: [
        (
          "If the last two digits were completely missing, any pair from zero zero through ninety nine would fit.",
          8.seconds,
        ),
        (
          "Here, each digit left its own pattern. You had ten choices for one and ten for the other. That’s only twenty comparisons.",
          9.seconds,
        ),
      ],
    ),
    Total(
      "sixteen",
      160,
      "16 digits like these.\n10 checks each.",
      cues: [
        (
          "Even sixteen digits would take only a hundred and sixty comparisons here. That’s arithmetic for our matching font and aligned blocks, not a measured result.",
          11.seconds,
        ),
      ],
    ),
    Change(
      "flatten",
      "When does the black box work?",
      before: "A shape you can move",
      after: "Black pixels in a new PNG",
      first: const _Pass(cover: 0),
      last: const _Pass(flattened: true),
      cues: [
        (
          "Everyone who voted for the box gets another go. Here it’s a loose shape. The number is still there.",
          8.seconds,
        ),
        (
          "Here I covered the whole number with solid black and exported one flat picture. The black pixels replaced the digits. There’s nothing underneath.",
          10.seconds,
        ),
      ],
    ),
    Points(
      "send",
      "Before you hit Send",
      const [
        "Cover every digit.",
        "Export a flat PNG.",
        "Reopen it. Send only the PNG.",
      ],
      picture: const _Pass(flattened: true),
      cues: [
        (
          "On a copy of the screenshot, cover the whole number with a fully opaque block. Look past the edges for any strays.",
          9.seconds,
        ),
        (
          "Export a new, flat PNG. If you need a slide, start a clean slide with that picture. Leave the original out.",
          9.seconds,
        ),
        (
          "Open the actual attachment. Is it the right copy? Good. That’s the one that gets a ticket to the Moon.",
          9.seconds,
        ),
      ],
    ),
  ], pixels: _pixels),
);

void _reveal(OrbitFrame page, int step, double t) {
  final focus = [0, 2, 1][step];
  final reveal = Curves.easeInOut.transform(((t - .58) / .4).clamp(0, 1));
  final reset = Curves.easeInOut.transform((t / .23).clamp(0, 1));
  final crop = step == 0
      ? 1 - reveal
      : step == 1
      ? reset
      : 1.0;
  final cover = step == 0
      ? 1.0
      : step == 1
      ? 1 - reveal
      : reset;
  page.words(
    "heading",
    [
      "By default, PowerPoint keeps what you crop out.",
      "The box moves. The number stays.",
      "But the pixels really did change.",
    ][step],
    const Rect.fromLTWH(80, 30, 1760, 180),
    110,
    center: true,
  );
  final views = [
    _Pass(crop: crop, saveLast: true),
    const _Pass(mosaic: true),
    _Pass(cover: cover),
  ];
  var left = 70.0;
  for (final (i, name) in ["Cropped", "Pixelated", "Boxed"].indexed) {
    final r = i == focus ? 350.0 : 205.0;
    final center = Offset(left + r, 606);
    page
      ..ring(center, r, index: i, of: 3)
      ..place(
        name,
        Rect.fromCenter(center: center, width: r * 1.22, height: r * 1.22),
        views[i],
      );
    left += 2 * r + 130;
  }
}

void _match(OrbitFrame page, int step, double t) {
  final answer = step == 2;
  final row = step > 0;
  final title = [
    "Each square keeps a trace of the ink.",
    "Same font. Same grid. Last two digits?",
    "All three leaked the number.",
  ][step];
  page.words(
    "heading",
    title,
    const Rect.fromLTWH(85, 30, 1750, 155),
    104,
    center: true,
  );
  final side = row ? 46.0 : 90.0;
  final top = row ? 218.0 : 264.0;
  final stride = row ? 212.0 : 351.0;
  for (final (i, pixel) in page.pixels.indexed) {
    final x = 960 + (i ~/ 15 - 1.5) * stride;
    final box = Rect.fromLTWH(
      x + (i % 3 - 1.5) * side,
      top + (i % 15 ~/ 3) * side,
      side + .35,
      side + .35,
    );
    page.pixel(box, pixel);
  }
  for (final (i, digit) in passCode.split("").indexed) {
    final x = 960 + (i - 1.5) * stride;
    final ink = i < 2 ? page.theme.ink : page.theme.accents[i == 2 ? 1 : 2];
    page.words(
      "digit$i",
      i < 2 || answer ? digit : "?",
      Rect.fromCenter(
        center: Offset(x, row ? 515 : 820),
        width: 180,
        height: row ? 123 : 175,
      ),
      row ? 105 : 158,
      center: true,
      digits: true,
      color: ink,
      delay: .025 * i,
    );
  }
  if (!row) return;
  for (final (i, values) in blocks.indexed) {
    final x = 150 + i * 180.0;
    final match = passCode.indexOf("$i");
    final active = answer && match >= 2;
    final ink = active
        ? page.theme.accents[match == 2 ? 1 : 2]
        : page.theme.ink;
    final colors = [for (final v in values) Color.fromARGB(255, v, v, v)];
    page
      ..place(
        "sample$i",
        Rect.fromCenter(center: Offset(x, 746), width: 114, height: 190),
        CustomPaint(painter: _Blocks(colors)),
        delay: .014 * i,
      )
      ..words(
        "key$i",
        "$i",
        Rect.fromCenter(center: Offset(x, 918), width: 150, height: 113),
        90,
        center: true,
        digits: true,
        color: ink,
        delay: .014 * i,
      );
    if (active) {
      page.place(
        "pick$i",
        Rect.fromCenter(center: Offset(x, 746), width: 140, height: 216),
        DecoratedBox(
          decoration: BoxDecoration(border: Border.all(width: 7, color: ink)),
        ),
      );
    }
  }
}

class _Pass extends StatelessWidget {
  const _Pass({
    this.crop = 0,
    this.cover,
    this.mosaic = false,
    this.saveLast = false,
    this.flattened = false,
  });
  final double crop;
  final double? cover;
  final bool mosaic;
  final bool saveLast;
  final bool flattened;
  @override
  Widget build(BuildContext context) => FittedBox(
    child: SizedBox(
      width: 192,
      height: 210,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(9),
        child: ClipRect(
          clipper: _Crop(crop),
          child: Stack(
            children: [
              Positioned.fill(
                child: Image(
                  image: AssetImage(
                    flattened ? "assets/flat.png" : "assets/pass.png",
                    package: "you_didnt_hide_that",
                  ),
                  semanticLabel: flattened
                      ? "Moon pass with a solid black patch in place of its number"
                      : "Moon pass",
                  fit: BoxFit.fill,
                  filterQuality: FilterQuality.none,
                ),
              ),
              if (mosaic)
                Positioned.fromRect(
                  rect: const Rect.fromLTWH(48, 156, 96, 40),
                  child: CustomPaint(painter: _Blocks(_pixels)),
                ),
              if (cover case final cover?)
                Positioned(
                  left: 96 - 56 * cover,
                  top: 153,
                  width: 112,
                  height: 46,
                  child: const ColoredBox(color: Color(0xFF000000)),
                ),
              if (saveLast)
                Positioned(
                  left: 96,
                  top: 153,
                  width: 56,
                  height: 46,
                  child: ColoredBox(
                    color: SlidePalette.sun,
                    child: Center(
                      child: Text(
                        "?",
                        style: context.slide.display.copyWith(
                          fontSize: 32,
                          height: 1,
                          color: SlidePalette.light.ink,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Crop extends CustomClipper<Rect> {
  const _Crop(this.amount);
  final double amount;
  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width, size.height - 66 * amount);
  @override
  bool shouldReclip(_Crop oldClipper) => amount != oldClipper.amount;
}

class _Blocks extends CustomPainter {
  const _Blocks(this.colors);
  final List<Color> colors;
  @override
  void paint(Canvas canvas, Size size) {
    final side = size.height / 5;
    final paint = Paint()..isAntiAlias = false;
    for (final (i, color) in colors.indexed) {
      final column = i ~/ 15 * 3 + i % 3;
      final row = i % 15 ~/ 3;
      canvas.drawRect(
        Rect.fromLTWH(column * side, row * side, side, side),
        paint..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_Blocks oldDelegate) => colors != oldDelegate.colors;
}
