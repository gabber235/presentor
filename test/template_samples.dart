import "dart:typed_data";
import "dart:ui" as ui;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// How much text a sample of a template carries.
enum Amount {
  /// As little as the template can show.
  little,

  /// What a careful author writes.
  normal,

  /// More than fits comfortably.
  much,
}

/// A template with sample content in every [Amount], and with a picture
/// where it takes one.
class TemplateSample {
  /// A sample built by [build], and by [withPicture] where the template
  /// takes a picture.
  const TemplateSample(this.build, {this.withPicture});

  /// The template with [Amount] of text and no picture.
  final Slide Function(Amount amount) build;

  /// The template with [Amount] of text and a picture.
  final Slide Function(Amount amount)? withPicture;
}

/// A drawn landscape by day, standing in for a photo.
late final ImageProvider sampleDay;

/// The same landscape by night.
late final ImageProvider sampleNight;

/// Draws [sampleDay] and [sampleNight]. Call it once in `setUpAll`.
Future<void> loadSamplePictures() async {
  sampleDay = MemoryImage(await _landscape(night: false));
  sampleNight = MemoryImage(await _landscape(night: true));
}

Future<Uint8List> _landscape({required bool night}) async {
  const size = Size(1600, 1000);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final sky = night
      ? const [Color(0xFF0B1030), Color(0xFF3B2A6B)]
      : const [Color(0xFF7EC8F2), Color(0xFFFDE9B8)];
  canvas
    ..drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, size.height * 0.7),
          sky,
        ),
    )
    ..drawCircle(
      Offset(size.width * 0.72, size.height * 0.3),
      90,
      Paint()
        ..color = night ? const Color(0xFFF4F1DE) : const Color(0xFFFFC233),
    );
  final hills = night
      ? const [Color(0xFF27306B), Color(0xFF1B2250), Color(0xFF10163A)]
      : const [Color(0xFF7BC47F), Color(0xFF4CA35A), Color(0xFF2E7D4F)];
  for (final (index, color) in hills.indexed) {
    final base = size.height * (0.55 + index * 0.13);
    final path = Path()..moveTo(0, base);
    for (var x = 0.0; x <= size.width; x += 200) {
      final lift = (x / 200 + index).toInt().isEven ? -70.0 : 40.0;
      path.quadraticBezierTo(x + 100, base + lift, x + 200, base);
    }
    path
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }
  for (var house = 0; house < 4; house++) {
    final left = 180.0 + house * 330;
    final top = size.height * 0.74 - (house.isEven ? 30 : 0);
    canvas
      ..drawRect(
        Rect.fromLTWH(left, top, 120, 100),
        Paint()
          ..color = night ? const Color(0xFF2B2F55) : const Color(0xFFFFF4E0),
      )
      ..drawPath(
        Path()
          ..moveTo(left - 16, top)
          ..lineTo(left + 60, top - 70)
          ..lineTo(left + 136, top)
          ..close(),
        Paint()..color = const Color(0xFFE4572E),
      )
      ..drawRect(
        Rect.fromLTWH(left + 40, top + 34, 40, 40),
        Paint()
          ..color = night ? const Color(0xFFFFD166) : const Color(0xFF6FA8DC),
      );
  }
  final image = await recorder.endRecording().toImage(
    size.width.toInt(),
    size.height.toInt(),
  );
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return Uint8List.sublistView(data!);
}

/// Every template, by a short name, with its sample content.
final templateSamples = <String, TemplateSample>{
  "title": TemplateSample(
    (amount) => switch (amount) {
      Amount.little => TitleSlide(
        id: "title",
        title: "Tiles",
        subtitle: "A talk",
      ),
      Amount.normal => TitleSlide(
        id: "title",
        title: "Tiles make the planet",
        subtitle: "How one square shape draws a whole world",
        authors: ["Robin Vos", "Sam de Wit"],
      ),
      Amount.much => TitleSlide(
        id: "title",
        title:
            "Internationalization of tile planets in very large "
            "collaborative presentations",
        subtitle:
            "A long subtitle that explains at length what the talk is "
            "about, who it is for and why it runs over two lines",
        authors: [
          "Robin Vos",
          "Sam de Wit",
          "Charlie van den Berg",
          "Alex Jansen",
          "Noor Bakker",
        ],
      ),
    },
  ),
  "bullets": TemplateSample(
    _bullets,
    withPicture: (amount) => _bullets(amount, image: sampleDay),
  ),
  "cards": TemplateSample(
    (amount) => CardGridSlide(
      id: "cards",
      title: switch (amount) {
        Amount.little => "Two",
        Amount.normal => "Four kinds",
        Amount.much => "Why we teach each other in these lessons",
      },
      items: switch (amount) {
        Amount.little => const ["Sea", "Land"],
        Amount.normal => const ["Square", "Circle", "Arch", "Wave"],
        Amount.much => const [
          "Explaining to others deepens your own understanding",
          "Doing something works better than listening",
          "What you practise yourself stays with you",
          "Coaching with examples beats only telling",
          "Good design is invisible. Bad design you notice at once.",
          "How much thought goes into a form nobody notices?",
          "Make a list of every way of learning you know",
        ],
      },
    ),
  ),
  "statement": TemplateSample(
    (amount) => BigTextSlide(
      id: "statement",
      text: switch (amount) {
        Amount.little => "Tiles.",
        Amount.normal => "Every planet starts with one tile.",
        Amount.much =>
          "You are all coaches. Show how you go about it, and guide the "
              "others while they do the work themselves, one tile at a time.",
      },
    ),
  ),
  "section": TemplateSample(
    (amount) => switch (amount) {
      Amount.little => SectionSlide(id: "section", title: "Sea"),
      Amount.normal => SectionSlide(
        id: "section",
        title: "Why tiles",
        kicker: "Part 2",
        subtitle: "Three reasons",
      ),
      Amount.much => SectionSlide(
        id: "section",
        title: "Everything a planet needs before it can turn by itself",
        kicker: "Chapter 12",
        subtitle:
            "A long line that says what this part of the talk will cover "
            "and what comes after it",
      ),
    },
  ),
  "quote": TemplateSample(
    _quote,
    withPicture: (amount) => _quote(amount, image: sampleDay),
  ),
  "closing": TemplateSample(
    (amount) => switch (amount) {
      Amount.little => ClosingSlide(id: "closing", title: "Thanks!"),
      Amount.normal => ClosingSlide(
        id: "closing",
        title: "Thank you!",
        subtitle: "Questions?",
        details: const ["robin@example.com", "example.com/tiles"],
      ),
      Amount.much => ClosingSlide(
        id: "closing",
        title: "Thank you all for listening this long, and see you next week",
        subtitle:
            "Bring your own tiles, a laptop and the questions you still have",
        details: const [
          "robin@example.com",
          "example.com/tiles/slides/week-twelve",
          "Room 2.14, every Tuesday from nine",
          "Homework: chapter 3 and 4",
          "Slides are in the shared folder",
        ],
      ),
    },
  ),
  "image": TemplateSample(
    (amount) => switch (amount) {
      Amount.little => ImageSlide(id: "image", image: sampleDay),
      Amount.normal => ImageSlide(
        id: "image",
        title: "The village by day",
        image: sampleDay,
        caption: "Four houses under three hills",
      ),
      Amount.much => ImageSlide(
        id: "image",
        title:
            "The village by night, when every window is lit and the hills go "
            "dark",
        image: sampleNight,
        caption:
            "A caption that goes on for a while about the four houses, the "
            "three hills and the moon that stands above them, and then some "
            "more about the colours",
      ),
    },
    withPicture: (amount) => ImageSlide(
      id: "image",
      title: "Filling the room",
      image: sampleNight,
      fit: BoxFit.cover,
    ),
  ),
  "code": TemplateSample(
    (amount) => switch (amount) {
      Amount.little => CodeSlide(id: "code", code: "flutter run"),
      Amount.normal => CodeSlide(
        id: "code",
        title: "One tile",
        language: CodeLanguage.dart,
        code: _shortCode,
      ),
      Amount.much => CodeSlide(
        id: "code",
        title: "The whole wall, with every tile it paints",
        language: CodeLanguage.dart,
        code: [for (var i = 0; i < 4; i++) _shortCode].join("\n\n"),
      ),
    },
  ),
  "comparison": TemplateSample(
    (amount) => switch (amount) {
      Amount.little => ComparisonSlide(
        id: "comparison",
        title: "Sea or land",
        left: "Sea",
        right: "Land",
        rows: const [("Colour", "Blue", "Green")],
      ),
      Amount.normal => ComparisonSlide(
        id: "comparison",
        title: "Sea or land",
        left: "Sea",
        right: "Land",
        rows: const [
          ("Colour", "Blue", "Green"),
          ("Tiles", "Waves", "Hills"),
          ("Moves", "Always", "Never"),
        ],
      ),
      Amount.much => ComparisonSlide(
        id: "comparison",
        title: "Two ways to address a computer, and when to use each",
        left: "Hardware address",
        right: "Internet address",
        rows: const [
          ("Length", "48 bits, written as six pairs", "32 or 128 bits"),
          ("Given by", "The maker of the card", "The network it joins"),
          ("Changes", "Almost never", "With every network"),
          ("Reaches", "Only the local network", "The whole internet"),
          ("Written as", "3C:22:FB:9A:10:7E", "192.168.1.20"),
          ("Looked up with", "A broadcast to everyone", "A routing table"),
        ],
      ),
    },
  ),
  "steps": TemplateSample(
    (amount) => StepsSlide(
      id: "steps",
      title: switch (amount) {
        Amount.little => "Start",
        Amount.normal => "Make a planet",
        Amount.much => "Everything you do before the first lesson starts",
      },
      steps: switch (amount) {
        Amount.little => const ["Open", "Go"],
        Amount.normal => const ["Pick a tile", "Give it a colour", "Repeat"],
        Amount.much => const [
          "Install the tools on the laptop you bring to class",
          "Make a folder for your talks and open it",
          "Write the first slide, with only a title on it",
          "Run it and look at it on the big screen",
          "Change one thing at a time and look again",
          "Ask your neighbour to read it from the back row",
          "Save your work and push it before you leave",
          "Come back next week with one question",
        ],
      },
    ),
  ),
  "number": TemplateSample(
    (amount) => switch (amount) {
      Amount.little => BigNumberSlide(
        id: "number",
        number: "7",
        caption: "seas",
      ),
      Amount.normal => BigNumberSlide(
        id: "number",
        number: "1,024",
        caption: "tiles in one planet",
      ),
      Amount.much => BigNumberSlide(
        id: "number",
        number: "€ 12.480.500,75",
        caption:
            "is what it would cost to have every tile of every planet in "
            "this talk drawn by hand, at the usual rate",
      ),
    },
  ),
  "photo": TemplateSample(
    (amount) => switch (amount) {
      Amount.little => PhotoSlide(id: "photo", image: sampleDay),
      Amount.normal => PhotoSlide(
        id: "photo",
        image: sampleDay,
        title: "The village",
        caption: "A morning in spring",
      ),
      Amount.much => PhotoSlide(
        id: "photo",
        image: sampleNight,
        title: "The village at night, seen from the far side of the valley",
        caption:
            "Taken late in the year, when the windows are lit early and the "
            "hills have already gone dark",
      ),
    },
  ),
  "milestones": TemplateSample(
    (amount) => MilestonesSlide(
      id: "milestones",
      title: switch (amount) {
        Amount.little => "Then and now",
        Amount.normal => "How the planet grew",
        Amount.much => "Every release since the very first tile was drawn",
      },
      milestones: switch (amount) {
        Amount.little => const [("2019", "Start"), ("2026", "Now")],
        Amount.normal => const [
          ("2019", "The first tile"),
          ("2022", "A whole coast"),
          ("2024", "Light and dark"),
          ("2026", "Every sea"),
        ],
        Amount.much => const [
          ("March 2019", "The first tile, a blue square, on a whiteboard"),
          ("June 2020", "Tiles get shapes: rings, halves and quarters"),
          ("January 2021", "A whole coast line drawn from one row of tiles"),
          ("October 2022", "Planets turn, and the sea moves with them"),
          ("May 2023", "Light and dark looks share the same tiles"),
          ("February 2024", "Walls of tiles that keep turning"),
          ("November 2025", "Every sea of every planet is one tile wide"),
          ("December 2026", "The first talk made by someone else"),
        ],
      },
    ),
  ),
  "beforeafter": TemplateSample(
    _beforeAfter,
    withPicture: (amount) => _beforeAfter(amount, pictures: true),
  ),
  "bars": TemplateSample(
    (amount) => switch (amount) {
      Amount.little => ChartSlide.bars(
        id: "bars",
        title: "Sea and land",
        values: const {"Sea": 71, "Land": 29},
        unit: "%",
      ),
      Amount.normal => ChartSlide.bars(
        id: "bars",
        title: "Tiles per planet",
        values: const {"Sea": 620, "Land": 310, "Ice": 94, "Cloud": 180},
        highlight: "Sea",
      ),
      Amount.much => ChartSlide.bars(
        id: "bars",
        title: "How the tiles of this talk are spent, counted per kind",
        values: const {
          "Open sea without anything on it": 1620.5,
          "Coast lines": 310,
          "Ice at both poles": 94,
          "Cloud": 180,
          "Mountains and hills": 244,
          "Rivers": -38,
          "Cities at night": 12,
          "Forest": 412,
          "Desert": 388,
        },
        unit: " tiles",
        highlight: "Forest",
      ),
    },
  ),
  "lines": TemplateSample(
    (amount) => switch (amount) {
      Amount.little => ChartSlide.lines(
        id: "lines",
        title: "Planets",
        labels: const ["2025", "2026"],
        series: const {
          "": [3, 8],
        },
      ),
      Amount.normal => ChartSlide.lines(
        id: "lines",
        title: "Planets made per year",
        labels: const ["2023", "2024", "2025", "2026"],
        series: const {
          "Sea": [2, 5, 9, 14],
          "Land": [1, 2, 6, 8],
        },
      ),
      Amount.much => ChartSlide.lines(
        id: "lines",
        title: "Share of talks that use each kind of tile, by month",
        labels: [for (var month = 1; month <= 24; month++) "Month $month"],
        unit: "%",
        series: {
          "Rings and circles": [
            for (var month = 0; month < 24; month++) 20 + month * 2.5,
          ],
          "Squares": [
            for (var month = 0; month < 24; month++) 60 - month * 1.5,
          ],
          "Quarter circles": [
            for (var month = 0; month < 24; month++) 22 + (month % 5) * 3,
          ],
          "Everything else": [
            for (var month = 0; month < 24; month++) 5 + month * 0.75,
          ],
        },
      ),
    },
  ),
};

BulletPointSlide _bullets(Amount amount, {ImageProvider? image}) =>
    BulletPointSlide(
      id: "bullets",
      image: image,
      title: switch (amount) {
        Amount.little => "Why",
        Amount.normal => "Why tiles",
        Amount.much =>
          "Why a planet made of square tiles is the right choice for a talk",
      },
      bullets: switch (amount) {
        Amount.little => const ["Simple"],
        Amount.normal => const [
          "Square edges line up",
          "Gaps show the sea",
          "Easy to animate",
        ],
        Amount.much => const [
          "Square edges line up, so a row of tiles reads as one solid band",
          "Gaps between the tiles show the sea underneath",
          "Every tile is easy to animate on its own, in any order",
          "A tile has only a colour and a shape, so it is cheap to draw",
          "The same tiles work in light and dark without new art",
          "Tiles of two sizes are enough for a whole planet",
          "A wave is one number per tile",
          "Nobody has to draw a coast line by hand, ever again",
        ],
      },
    );

const _shortCode = """
Tile wave(int column) {
  final height = sin(column / 4);
  return Tile(
    shape: TileShape.half,
    color: height > 0 ? sea : foam,
    size: 64,
  );
}""";

QuoteSlide _quote(Amount amount, {ImageProvider? image}) => QuoteSlide(
  id: "quote",
  image: image,
  quote: switch (amount) {
    Amount.little => "Less.",
    Amount.normal =>
      "A tile is the smallest picture that still means something.",
    Amount.much =>
      "I have made this talk longer than usual because I have not had the "
          "time to make it shorter, and every tile I left in it is one I "
          "could not bring myself to take out again.",
  },
  attribution: switch (amount) {
    Amount.little => null,
    Amount.normal => "Robin Vos",
    Amount.much =>
      "Robin Vos, in the closing talk of the yearly conference on tiles",
  },
);

BeforeAfterSlide _beforeAfter(Amount amount, {bool pictures = false}) =>
    BeforeAfterSlide(
      id: "beforeafter",
      beforeImage: pictures ? sampleNight : null,
      afterImage: pictures ? sampleDay : null,
      title: switch (amount) {
        Amount.little => "Speed",
        Amount.normal => "Drawing a coast",
        Amount.much => "What changed for the people who draw the planets",
      },
      before: switch (amount) {
        Amount.little => "Slow",
        Amount.normal => "Forty minutes by hand",
        Amount.much =>
          "Every coast line was drawn by hand, checked by a second person "
              "and drawn again when the planet turned",
      },
      after: switch (amount) {
        Amount.little => "Fast",
        Amount.normal => "Four seconds with tiles",
        Amount.much =>
          "One row of tiles draws the coast, and it turns with the planet "
              "without anyone touching it",
      },
    );
