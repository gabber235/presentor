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

const _red = Color(0xFFFF0000);
const _blue = Color(0xFF0000FF);

class _Watching extends ConsumerWidget {
  const _Watching(this.look);

  final Widget Function(WidgetRef ref) look;

  @override
  Widget build(BuildContext context, WidgetRef ref) => look(ref);
}

final _late = Signal.constant(_red, debugLabel: "late");

/// Turns blue after ninety frames that it asks for one by one.
class _Counting extends Slide {
  const _Counting();

  @override
  String get id => "counting";

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => _Watching(
    (ref) =>
        ColoredBox(color: ref.watch(_late), child: const SizedBox.expand()),
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("count", (ref) sync* {
      for (var frame = 0; frame < 90; frame++) {
        yield nextFrame;
      }
      yield _late(_blue, 1.ms);
      yield wait(3.seconds);
    });
  }
}

final _turned = Signal.constant(false, debugLabel: "turned");

/// Turns blue in a time that Flutter's own widget keeps.
class _Gliding extends Slide {
  const _Gliding();

  @override
  String get id => "gliding";

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => _Watching(
    (ref) => AnimatedContainer(
      duration: 1500.ms,
      color: ref.watch(_turned) ? _blue : _red,
      child: const SizedBox.expand(),
    ),
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("glide", (ref) sync* {
      yield wait(1.seconds);
      yield _turned(true, 1.ms);
      yield wait(3.seconds);
    });
  }
}

final _sent = Signal.constant(false, debugLabel: "sent");

/// Turns blue once a marker is seen on the right, where only painting puts it.
class _Arriving extends Slide {
  const _Arriving();

  @override
  String get id => "arriving";

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) =>
      _Watching((ref) => _Marker(isSent: ref.watch(_sent)));

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("arrive", (ref) sync* {
      yield wait(1.seconds);
      yield _sent(true, 1.ms);
      yield wait(3.seconds);
    });
  }
}

class _Marker extends StatefulWidget {
  const _Marker({required this.isSent});

  final bool isSent;

  @override
  State<_Marker> createState() => _MarkerState();
}

class _MarkerState extends State<_Marker> {
  final _marker = GlobalKey();
  var _color = _red;

  @override
  void didUpdateWidget(_Marker old) {
    super.didUpdateWidget(old);
    if (old.isSent == widget.isSent) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final marker = _marker.currentContext!.findRenderObject()! as RenderBox;
      final at = marker.localToGlobal(
        Offset.zero,
        ancestor: context.findRenderObject(),
      );
      setState(() => _color = at.dx > 80 ? _blue : _red);
    });
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: _color,
    child: Flow(
      delegate: _Places(widget.isSent ? 100 : 10),
      children: [SizedBox.square(key: _marker, dimension: 8)],
    ),
  );
}

class _Places extends FlowDelegate {
  const _Places(this.x);

  final double x;

  @override
  void paintChildren(FlowPaintingContext context) =>
      context.paintChild(0, transform: Matrix4.translationValues(x, 0, 0));

  @override
  bool shouldRepaint(_Places old) => old.x != x;
}

/// Turns blue in a time that starts once its picture from disk is there.
class _Revealing extends Slide {
  const _Revealing(this.file);

  final File file;

  @override
  String get id => "revealing";

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: _red,
    child: Image.file(
      file,
      frameBuilder: (context, child, frame, _) => AnimatedOpacity(
        opacity: frame == null ? 0 : 1,
        duration: 4.seconds,
        child: const ColoredBox(color: _blue, child: SizedBox.expand()),
      ),
    ),
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("reveal", (ref) sync* {
      yield wait(5.seconds);
    });
  }
}

final _passed = Signal.constant(0.0, debugLabel: "passed");

/// Turns blue while a part that has a layer of its own changes and goes.
class _Passing extends Slide {
  const _Passing();

  @override
  String get id => "passing";

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => _Watching((ref) {
    final passed = ref.watch(_passed);
    return ColoredBox(
      color: Color.lerp(_red, _blue, passed)!,
      child: passed < 0.5
          ? RepaintBoundary(
              child: Opacity(
                opacity: 1 - passed,
                child: const ColoredBox(color: _red, child: SizedBox.expand()),
              ),
            )
          : const SizedBox.expand(),
    );
  });

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("pass", (ref) sync* {
      yield wait(500.ms);
      yield _passed(1, 1.seconds);
      yield wait(3.seconds);
    });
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

  /// Runs `presentor` with [arguments] on a talk of [slides] and returns
  /// the report's text and JSON.
  Future<({String text, Map<String, Object?> json})> deck(
    WidgetTester tester,
    List<String> arguments, {
    List<Slide> slides = const [_Endless()],
    bool secrets = false,
  }) async {
    final out = "${folder.path}/out";
    final talk = Deck(
      title: "My talk",
      designSize: const Size(320, 180),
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

  testWidgets("shoot compares values whose takes differ in length", (
    tester,
  ) async {
    final sheets = <Size>[];
    for (final values in ["1s,500ms", "500ms,1s"]) {
      final report = await deck(
        tester,
        [
          ...["shoot", "my_talk", "--try", "time=$values"],
          ...["--every", "250ms", "--after", "0ms"],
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

  testWidgets("a value a knob does not take is told and not drawn", (
    tester,
  ) async {
    final failure = await failureOf(
      tester,
      ["shoot", "my_talk", "--try", "time=soon"],
      slides: const [_Timed()],
    );
    expect(
      "$failure",
      allOf(contains('"time"'), contains("1.5s")),
      reason: "a picture of the fallback would pass for one of the value",
    );
  });

  testWidgets("shoot keeps the rest of a stage on one row for every value", (
    tester,
  ) async {
    final report = await deck(
      tester,
      [
        ...["shoot", "my_talk", "--try", "time=1s,500ms"],
      ],
      slides: const [_Timed()],
    );
    expect(
      report.text,
      contains("1 moment,"),
      reason:
          "The stage comes to rest at another time for each value, and "
          "those two pictures belong side by side",
    );
  });

  testWidgets("check never writes what a slide hides", (tester) async {
    final report = await deck(
      tester,
      ["check", "my_talk"],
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
      written,
      contains("small"),
      reason:
          "The neutral words that stand in for an answer are as small as "
          "the answer, and the report should still say so",
    );
  });

  testWidgets("check of revealed secrets writes the text as it is drawn", (
    tester,
  ) async {
    final report = await deck(
      tester,
      ["check", "my_talk", "--reveal"],
      slides: const [_Answers()],
      secrets: true,
    );
    for (final answer in ["WORDED", "BLURRED", "BLOCKED", "SIGNALLED"]) {
      expect(
        jsonEncode(report.json),
        contains(answer),
        reason: "$answer is drawn too small once revealed and should be named",
      );
    }
  });

  testWidgets("list never writes a text a slide may hide", (tester) async {
    for (final moments in [
      <String>[],
      ["--at", "0ms"],
    ]) {
      final report = await deck(
        tester,
        ["list", "my_talk", "1", ...moments],
        slides: const [_Answers()],
        secrets: true,
      );
      final written = "${report.text}\n${jsonEncode(report.json)}";
      expect(
        written,
        isNot(contains("SIGNALLED")),
        reason:
            "list 1 ${moments.join(" ")}: the text of the signal is hidden "
            "on the slide, so no report may hold it",
      );
      expect(
        written,
        contains("answer"),
        reason:
            "list 1 ${moments.join(" ")}: the signal should still be in the "
            "report by its name",
      );
    }
  });

  testWidgets("list of revealed secrets writes the text of a signal", (
    tester,
  ) async {
    final report = await deck(
      tester,
      ["list", "my_talk", "1", "--at", "0ms", "--reveal"],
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
    final report = await deck(tester, [
      "list",
      "my_talk",
      "1",
      "--at",
      "300ms",
    ]);
    final slide = (report.json["slides"]! as List).single as Map;
    final stage = (slide["stages"] as List).single as Map;
    final values = (stage["values"] as Map).values.single as Map;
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
      ...["shoot", "my_talk", "--every", "0.01ms", "--after", "0"],
    ]);
    expect(
      report.text,
      contains(" 19 moments"),
      reason: "300 ms has 18 frames of a sixtieth of a second and a start",
    );
  }, timeout: const Timeout(Duration(minutes: 1)));

  testWidgets("an unknown slide says how to see the names", (tester) async {
    final failure = await failureOf(tester, [
      ...["shoot", "my_talk", "rubbish"],
    ]);
    expect(
      "$failure",
      allOf(contains('"rubbish"'), contains("presentor list my_talk")),
      reason: "A wrong name should lead to the right ones",
    );
  });

  testWidgets("a slide with a picture from disk is drawn", (tester) async {
    final photo = File("${folder.path}/photo.png")
      ..writeAsBytesSync(base64Decode(_pixel));
    final report = await deck(
      tester,
      ["shoot", "my_talk", "1/1", "2/1"],
      slides: [_Photo(photo), const _Endless()],
    );
    expect(
      report.json["files"],
      hasLength(2),
      reason: "Every slide should have its picture",
    );
  }, timeout: const Timeout(Duration(minutes: 1)));

  for (final (id, slideOf) in <(String, Slide Function(File photo))>[
    ("counting", (_) => const _Counting()),
    ("gliding", (_) => const _Gliding()),
    ("arriving", (_) => const _Arriving()),
    ("passing", (_) => const _Passing()),
    ("revealing", _Revealing.new),
  ]) {
    testWidgets("a film of a part shows the $id slide as the whole does", (
      tester,
    ) async {
      final photo = File("${folder.path}/photo.png")
        ..writeAsBytesSync(base64Decode(_pixel));
      final talk = Deck(
        title: "My talk",
        designSize: const Size(160, 90),
        slides: [slideOf(photo)],
      );
      Future<List<List<int>>> film(String name, [String? range]) async {
        final file = File("${folder.path}/$name.mkv");
        await runDeckRequest(
          tester,
          {"my_talk": talk},
          DeckRequest.parse([
            ...["film", "my_talk", ?range],
            ...["--fps", "2", "--output", file.path],
          ]).forRun(deck: "my_talk", out: "${folder.path}/$name"),
        );
        await tester.pumpWidget(const SizedBox());
        imageCache
          ..clear()
          ..clearLiveImages();
        return file._colors;
      }

      final whole = await film("whole");
      expect(
        whole.first,
        isNot(whole[6]),
        reason: "Setup: the slide should change before the part",
      );
      expect(
        await film("part", "3s..4s"),
        whole.sublist(6, 8),
        reason: "What came before should count, though nobody sees it",
      );
    });
  }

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

  testWidgets("list gives a line per stage with its times and words", (
    tester,
  ) async {
    final report = await deck(tester, ["list", "my_talk"]);
    final slide = (report.json["slides"]! as List).single as Map;
    final stage = (slide["stages"] as List).single as Map;
    expect(
      (stage["place"], stage["plannedMs"], stage["readAloudMs"]),
      ("1/1 endless/go", 2000, 2000),
      reason: "five words take two seconds at 150 words a minute",
    );
    expect(
      report.text,
      matches(RegExp(r"1/1 endless/go +0\.30s +0:02 +One two three four five")),
      reason: "a person reads the same on one line",
    );
  });

  testWidgets("a place may be a number, a key, a title or a time", (
    tester,
  ) async {
    const slides = [_Timed(), _Endless()];
    for (final (place, found) in [
      ("2", ["2/1 endless/go"]),
      ("2/1", ["2/1 endless/go"]),
      ("1..2", ["1/1 timed/go", "2/1 endless/go"]),
      ("endless", ["2/1 endless/go"]),
      ("endless/go", ["2/1 endless/go"]),
      ("endless/go/away", ["2/1 endless/go"]),
      ("0.5s", ["1/1 timed/go"]),
    ]) {
      final report = await deck(tester, [
        "list",
        "my_talk",
        place,
      ], slides: slides);
      expect(
        [
          for (final slide in report.json["slides"]! as List)
            for (final stage in (slide as Map)["stages"] as List)
              (stage as Map)["place"],
        ],
        found,
        reason: '"$place" should lead to $found',
      );
    }
    for (final (place, says) in [
      ("3", "There is no slide 3: My talk has 2 slides"),
      ("1/2", "There is no 1/2: slide 1, timed, has 1 stage"),
      ("100s", "100.0 s lies past the end of My talk"),
    ]) {
      expect(
        "${await failureOf(tester, ["list", "my_talk", place], slides: slides)}",
        contains(says),
        reason: "$place is in no part of this talk",
      );
    }
  });
}

extension on File {
  /// The color in the middle of every frame of this film.
  List<List<int>> get _colors {
    final result = Process.runSync("ffmpeg", [
      ...["-v", "error", "-i", path, "-vf", "crop=2:2,scale=1:1"],
      ...["-pix_fmt", "rgb24", "-f", "rawvideo", "-"],
    ], stdoutEncoding: null);
    final bytes = result.stdout as List<int>;
    return [
      for (var at = 0; at < bytes.length; at += 3) bytes.sublist(at, at + 3),
    ];
  }
}
