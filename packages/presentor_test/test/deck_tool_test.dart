import "dart:convert";
import "dart:io";
import "dart:typed_data";

import "package:clock/clock.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_cli/presentor_cli.dart";
import "package:presentor_test/presentor_test.dart";

final _far = Signal.constant(0.0, debugLabel: "far");
final _odd = Signal.constant(0.0, debugLabel: "odd");

class _Endless extends Slide {
  const _Endless();

  @override
  String get id => "endless";

  @override
  Widget build(BuildContext context) => const Center(
    child: Text(
      "Four words of text",
      style: TextStyle(fontSize: 24, color: Color(0xFF000000)),
    ),
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("go", (ref) sync* {
      ref
        ..plan(2.seconds)
        ..say("One two three four five.");
      yield ref.beat(
        "away",
        300.ms,
        (time) => [_far(double.infinity, 1.ms), _odd(double.nan, 1.ms)].all(),
      );
    });
  }
}

class _Photo extends Slide {
  const _Photo(this.file);

  final File file;

  @override
  String get id => "photo";

  @override
  Widget build(BuildContext context) => Image.file(file);

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("show", (ref) sync* {});
  }
}

const _plex = TextStyle(
  fontFamily: ibmPlexSansFamily,
  fontSize: 12,
  color: Color(0xFF000000),
);

/// Draws a word with a painter that says which word it draws.
class _Painted extends CustomPainter {
  const _Painted(this.word);

  final String word;

  @override
  void paint(Canvas canvas, Size size) =>
      canvas.drawText(word, _plex, Offset.zero);

  @override
  bool shouldRepaint(_Painted old) => old.word != word;
}

/// Greets in scripts the fonts of the talk do not have: in a heading, in a
/// text and in a word a painter draws.
class _Greetings extends Slide {
  const _Greetings();

  @override
  String get id => "greetings";

  @override
  String get heading => "こんにちは";

  @override
  Widget build(BuildContext context) => SlideFrame.titled(
    child: Column(
      children: [
        const Text("Welcome ようこそ", style: _plex),
        const CustomPaint(size: Size(100, 20), painter: _Painted("مرحبا")),
        Text("Привет", style: _plex.copyWith(fontFamily: atkinsonMonoFamily)),
      ],
    ),
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("show", (ref) sync* {
      yield runningHeading.play();
    });
  }
}

/// Shows what a font of the talk need not have: emoji, signs, an accent
/// that joins its letter, a space that does not break, an icon, text in a
/// font of the computer and letters the second font of a style has.
class _Signs extends Slide {
  const _Signs();

  @override
  String get id => "signs";

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const Text("😀 👍 ★ ⚠ → ✓ █ a\u00A0b e\u0301", style: _plex),
      const Icon(IconData(0xe156, fontFamily: "MaterialIcons")),
      const Text("ようこそ", style: TextStyle(fontFamily: "Helvetica")),
      Text(
        "Привет",
        style: _plex.copyWith(
          fontFamily: atkinsonMonoFamily,
          fontFamilyFallback: const [jetBrainsMonoFamily],
        ),
      ),
      Secret.text("ようこそ", style: _plex),
    ],
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("show", (ref) sync* {});
  }
}

/// Shows a picture that is not among the assets.
class _Lost extends Slide {
  const _Lost();

  @override
  String get id => "lost";

  @override
  Widget build(BuildContext context) =>
      const Image(image: AssetImage("assets/lumi.png"));

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("show", (ref) sync* {});
  }
}

/// Fails twice while it builds.
class _Broken extends Slide {
  const _Broken();

  @override
  String get id => "broken";

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Builder(builder: (context) => throw StateError("the first cause")),
      Builder(builder: (context) => throw StateError("the second cause")),
    ],
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("show", (ref) sync* {});
  }
}

/// White on a day in 2030, black on any other.
class _Calendar extends Slide {
  const _Calendar();

  @override
  String get id => "calendar";

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: clock.now().year == 2030
        ? const Color(0xFFFFFFFF)
        : const Color(0xFF000000),
    child: const SizedBox.expand(),
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("show", (ref) sync* {});
  }
}

final _time = Knob.duration("time", 1.seconds);

/// Waits as long as its knob says.
class _Timed extends Slide {
  const _Timed();

  @override
  String get id => "timed";

  @override
  Widget build(BuildContext context) => const SizedBox.expand();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("go", (ref) sync* {
      yield wait(ref.read(_time));
    });
  }
}

final _answer = Signal.constant("SIGNALLED", debugLabel: "answer");

/// Answers too small to read, each hidden in its own way.
class _Answers extends Slide {
  const _Answers();

  static const _tiny = TextStyle(fontSize: 2, color: Color(0xFF000000));

  @override
  String get id => "answers";

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Secret.text("WORDED", style: _tiny),
      const Secret.blurred(child: Text("BLURRED", style: _tiny)),
      const Secret(child: Text("BLOCKED", style: _tiny)),
      Secret(child: SignaledText(_answer, style: _tiny)),
    ],
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("show", (ref) sync* {});
  }
}

const _pixel =
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9"
    "awAAAABJRU5ErkJggg==";

void main() {
  setUpAll(loadAppFonts);
  setUp(Playthrough.forgetShared);

  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync("deck_tool"));
  tearDown(() => folder.deleteSync(recursive: true));

  /// Runs `presentor deck` with [arguments] on a talk of [slides] and returns
  /// the report's text and JSON.
  Future<({String text, Map<String, Object?> json})> deck(
    WidgetTester tester,
    List<String> arguments, {
    List<Slide> slides = const [_Endless()],
    bool secrets = false,
    Size size = const Size(320, 180),
  }) async {
    final out = "${folder.path}/out";
    final talk = Deck(
      title: "My talk",
      designSize: size,
      slides: slides,
      secrets: secrets,
    );
    await runDeckRequest(tester, {
      "my_talk": talk,
    }, DeckRequest.parse(arguments).forRun(deck: "my_talk", out: out));
    return (
      text: File("$out/report.txt").readAsStringSync(),
      json:
          jsonDecode(File("$out/report.json").readAsStringSync())
              as Map<String, Object?>,
    );
  }

  /// What [deck] throws for [arguments].
  Future<Object?> failureOf(
    WidgetTester tester,
    List<String> arguments, {
    List<Slide> slides = const [_Endless()],
  }) async {
    try {
      await deck(tester, arguments, slides: slides);
    } on Object catch (error) {
      return error;
    }
    return null;
  }

  /// The size of the picture in the PNG [file].
  Size sizeOf(File file) {
    final data = ByteData.sublistView(file.readAsBytesSync());
    return Size(data.getUint32(16).toDouble(), data.getUint32(20).toDouble());
  }

  testWidgets("shoot compares knob values whose takes differ in length", (
    tester,
  ) async {
    final sheets = <Size>[];
    for (final values in ["1s,500ms", "500ms,1s"]) {
      final report = await deck(
        tester,
        [
          ...["shoot", "my_talk", "--knob", "time=$values"],
          ...["--every", "250ms", "--hold", "0ms"],
        ],
        slides: const [_Timed()],
      );
      expect(
        report.text,
        contains("5 moments"),
        reason:
            "time=$values: the take of 1 s has five moments 250 ms apart "
            "and the take of 500 ms three, so the sheet should have a row "
            "for each of the five",
      );
      final file = (report.json["files"]! as List).single as Map;
      sheets.add(sizeOf(File(file["path"] as String)));
    }
    expect(
      sheets.first,
      equals(sheets.last),
      reason: "The order of the values should not change the sheet's size",
    );
  });

  testWidgets("shoot keeps the rest of a stage on one row for every value", (
    tester,
  ) async {
    final report = await deck(
      tester,
      [
        ...["shoot", "my_talk", "--knob", "time=1s,500ms"],
      ],
      slides: const [_Timed()],
    );
    expect(
      report.text,
      contains("1 moments"),
      reason:
          "The stage comes to rest at another time for each value, and "
          "those two pictures belong side by side",
    );
  });

  testWidgets("lint never writes what a slide hides", (tester) async {
    final report = await deck(
      tester,
      ["lint", "my_talk"],
      slides: const [_Answers()],
      secrets: true,
    );
    final written = "${report.text}\n${jsonEncode(report.json)}";
    for (final answer in ["WORDED", "BLURRED", "BLOCKED", "SIGNALLED"]) {
      expect(
        written,
        isNot(contains(answer)),
        reason: "$answer is hidden on the slide, so no report may hold it",
      );
    }
    expect(
      report.text,
      contains("small"),
      reason:
          "The neutral words that stand in for an answer are as small as "
          "the answer, and the report should still say so",
    );
  });

  testWidgets("lint of revealed secrets writes the text as it is drawn", (
    tester,
  ) async {
    final report = await deck(
      tester,
      ["lint", "my_talk", "--reveal"],
      slides: const [_Answers()],
      secrets: true,
    );
    for (final answer in ["WORDED", "BLURRED", "BLOCKED", "SIGNALLED"]) {
      expect(
        report.text,
        contains(answer),
        reason: "$answer is drawn too small once revealed and should be named",
      );
      expect(
        jsonEncode(report.json),
        contains(answer),
        reason: "The JSON report should name $answer as well",
      );
    }
  });

  testWidgets("probe never writes a text a slide may hide", (tester) async {
    for (final moments in [
      <String>[],
      ["--at", "0ms"],
    ]) {
      final report = await deck(
        tester,
        ["probe", "my_talk", ...moments],
        slides: const [_Answers()],
        secrets: true,
      );
      final written = "${report.text}\n${jsonEncode(report.json)}";
      expect(
        written,
        isNot(contains("SIGNALLED")),
        reason:
            "probe ${moments.join(" ")}: the text of the signal is hidden "
            "on the slide, so no report may hold it",
      );
      expect(
        written,
        contains("answer"),
        reason:
            "probe ${moments.join(" ")}: the signal should still be in the "
            "report by its name",
      );
    }
  });

  testWidgets("probe of revealed secrets writes the text of a signal", (
    tester,
  ) async {
    final report = await deck(
      tester,
      ["probe", "my_talk", "--at", "0ms", "--reveal"],
      slides: const [_Answers()],
      secrets: true,
    );
    expect(
      report.text,
      contains("SIGNALLED"),
      reason: "With the secrets shown the report should hold the real text",
    );
  });

  testWidgets("a signal without an end reads as its name at a moment", (
    tester,
  ) async {
    final report = await deck(tester, ["probe", "my_talk", "--at", "300ms"]);
    final slide = (report.json["slides"]! as List).single as Map;
    final values = ((slide["moments"] as List).single as Map)["values"] as Map;
    expect(
      values["far"],
      "Infinity",
      reason: "JSON has no infinity, so the report should name it",
    );
    expect(
      values["odd"],
      "NaN",
      reason: "JSON has no such number, so the report should name it",
    );
  });

  testWidgets("steps shorter than a frame show every frame once", (
    tester,
  ) async {
    final report = await deck(tester, [
      ...["shoot", "my_talk", "--every", "0.01ms", "--hold", "0"],
    ]);
    expect(
      report.text,
      contains(" 19 moments"),
      reason: "300 ms has 18 frames of a sixtieth of a second and a start",
    );
  }, timeout: const Timeout(Duration(minutes: 1)));

  testWidgets("an unknown slide says how to see the names", (tester) async {
    final failure = await failureOf(tester, [
      ...["shoot", "my_talk", "--slide", "rubbish"],
    ]);
    expect(
      "$failure",
      allOf(contains('"rubbish"'), contains("presentor deck list my_talk")),
      reason: "A wrong name should lead to the right ones",
    );
  });

  testWidgets("a slide with a picture from disk is drawn", (tester) async {
    final photo = File("${folder.path}/photo.png")
      ..writeAsBytesSync(base64Decode(_pixel));
    final report = await deck(
      tester,
      ["shoot", "my_talk", "--stage", "1"],
      slides: [_Photo(photo), const _Endless()],
    );
    expect(
      report.json["files"],
      hasLength(2),
      reason: "Every slide should have its picture",
    );
  }, timeout: const Timeout(Duration(minutes: 1)));

  testWidgets("a film shows the day it is made", (tester) async {
    final film = File("${folder.path}/day.mp4");
    final talk = Deck(
      title: "My talk",
      designSize: const Size(160, 90),
      slides: const [_Calendar()],
    );
    await runDeckRequest(
      tester,
      {"my_talk": talk},
      DeckRequest.parse([
        ...["film", "my_talk", "--fps", "10", "--output", film.path],
      ]).forRun(
        deck: "my_talk",
        out: "${folder.path}/out",
        today: DateTime(2030, 5, 6),
      ),
    );
    final middle = Process.runSync("ffmpeg", [
      ...["-v", "error", "-i", film.path, "-frames:v", "1"],
      ...["-vf", "crop=2:2,scale=1:1", "-pix_fmt", "gray"],
      ...["-f", "rawvideo", "-"],
    ], stdoutEncoding: null);
    expect(
      (middle.stdout as List<int>).single,
      greaterThan(200),
      reason: "A slide that asks for the day should get the one given",
    );
  });

  testWidgets("a picture that does not load is named", (tester) async {
    final missing = File("${folder.path}/missing.png");
    final failure = await failureOf(
      tester,
      ["shoot", "my_talk"],
      slides: [_Photo(missing)],
    );
    expect(
      "$failure",
      contains("missing.png"),
      reason: "The message should say which picture to look for",
    );
  }, timeout: const Timeout(Duration(minutes: 1)));

  /// The messages of the `font` findings in [report].
  List<String> lettersIn(Map<String, Object?> json) => [
    for (final slide in json["slides"]! as List)
      for (final finding in (slide as Map)["findings"] as List)
        if ((finding as Map)["rule"] == "font") finding["message"] as String,
  ];

  testWidgets("lint names the letters none of a text's fonts has", (
    tester,
  ) async {
    final report = await deck(
      tester,
      ["lint", "my_talk"],
      slides: const [_Greetings()],
      size: const Size(1920, 1080),
    );
    final found = lettersIn(report.json);
    for (final (text, letters) in [
      ("こんにちは", "こ ん に ち は"),
      ("Welcome ようこそ", "よ う こ そ"),
      ("_Painted", "م ر ح ب ا"),
      ("Привет", "П р и в е т"),
    ]) {
      expect(
        found,
        contains(allOf(contains(text), contains(letters))),
        reason:
            "No font of $text has the letters $letters, which the pictures "
            "show as empty boxes, so the report should name them",
      );
    }
    expect(
      found,
      everyElement(contains("fontFamilyFallback")),
      reason: "Each finding should say what to do about it",
    );
    expect(
      report.text,
      contains("problem font"),
      reason: "An empty box is a problem the audience sees",
    );
    expect(
      report.text,
      contains("greetings"),
      reason: "The report should say which slide it is on",
    );
  });

  testWidgets("lint says nothing of signs, emoji, icons and letters another "
      "font of the style has", (tester) async {
    final report = await deck(
      tester,
      ["lint", "my_talk"],
      slides: const [_Signs(), _Endless()],
      secrets: true,
    );
    expect(
      lettersIn(report.json),
      isEmpty,
      reason:
          "Emoji, signs, an icon, text in a font of the computer, letters "
          "the second font has and a hidden answer are no letters the talk "
          "forgot a font for",
    );
  });

  testWidgets("a picture that is not among the assets is named with its "
      "slide", (tester) async {
    for (final command in ["check", "lint", "shoot"]) {
      final failure = await failureOf(
        tester,
        [command, "my_talk"],
        slides: const [_Endless(), _Lost()],
      );
      expect(
        "$failure",
        allOf(contains("assets/lumi.png"), contains("slide 2, lost")),
        reason:
            "$command should say which picture is missing and on which "
            "slide, not only how many errors there were",
      );
    }
  }, timeout: const Timeout(Duration(minutes: 1)));

  testWidgets("a slide that fails more than once says the first cause", (
    tester,
  ) async {
    final failure = await failureOf(
      tester,
      ["check", "my_talk"],
      slides: const [_Broken()],
    );
    expect(
      "$failure",
      allOf(contains("the first cause"), contains("slide 1, broken")),
      reason:
          "Two errors in one frame should come out as the first of them "
          "and the slide, not as a count",
    );
  });

  testWidgets("check looks at a slide in every way at once", (tester) async {
    final report = await deck(tester, ["check", "my_talk"]);
    final slide = (report.json["slides"]! as List).single as Map;
    expect(
      slide["words"],
      6,
      reason: "Its own four words and the two of the talk's title above it",
    );
    expect(slide["plannedMs"], 2000, reason: "Its stage is planned at 2 s");
    expect(
      slide["readAloudMs"],
      2000,
      reason: "Five words take two seconds at 150 words a minute",
    );
    final picture = (slide["files"] as List).single as Map;
    expect(
      File(picture["path"] as String).existsSync(),
      isTrue,
      reason: "There should be a picture to look at",
    );
    expect(
      report.text,
      contains(picture["path"]),
      reason: "The report should say where the picture is",
    );
    expect(
      report.json["problems"],
      isA<int>(),
      reason: "The report should count the layout problems",
    );
  });

  testWidgets("the script says how long the notes take to read aloud", (
    tester,
  ) async {
    final report = await deck(tester, ["script", "my_talk"]);
    final step = (report.json["steps"]! as List).single as Map;
    expect(
      step["readAloudMs"],
      2000,
      reason: "Five words take two seconds at 150 words a minute",
    );
    expect(
      report.text,
      contains("| Read aloud |"),
      reason: "The table should have a column for it",
    );
  });
}
