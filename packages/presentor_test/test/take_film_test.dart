import "dart:convert";
import "dart:io";
import "dart:typed_data";

import "package:crypto/crypto.dart";
import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart" show MaterialApp;
import "package:presentor/presentor.dart";
import "package:presentor/quiz.dart";
import "package:presentor/recovery.dart";
import "package:presentor/takes.dart";
import "package:presentor_cli/presentor_cli.dart";
import "package:presentor_test/presentor_test.dart";
import "package:presentor_test/src/take_film.dart";
import "package:presentor_test/src/video_frames.dart";

const _rival = Player("Rival", id: "red", color: Color(0xFFFF0000));
const _team = Player("Team", id: "blue", color: Color(0xFF0000FF));
final _lit = Signal.constant(false, debugLabel: "lit");

class _Board extends Slide with QuestionSlide {
  const _Board();

  @override
  String get id => "board";

  @override
  Question get question => const Question();

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) => ColoredBox(
      color: !SecretMode.hiddenOf(context)
          ? const Color(0xFFFFFFFF)
          : Scores.of(context).totalOf(_team) > 0
          ? const Color(0xFF0000FF)
          : ref.watch(_lit)
          ? const Color(0xFF00FF00)
          : const Color(0xFFFF0000),
      child: const SizedBox.expand(),
    ),
  );

  @override
  Iterable<Script> script(AnimationRef ref) => [
    for (final name in ["show", "skip", "end"])
      ref.stage(name, (ref) => [wait(1.seconds)]),
  ];
}

final _deck = Deck(
  title: "Test",
  designSize: const Size(160, 90),
  slides: const [_Board()],
  extensions: const [
    Quiz(players: [_team]),
  ],
  builder: (context, child) =>
      TakeSignals(saved: [SavedSignal("lamp", _lit)], child: child),
);

TakeVisit _visit(int order, Duration at, String name, int stage) => TakeVisit(
  order: order,
  at: at,
  id: name,
  key: "board/$name",
  slide: 0,
  stage: stage,
  within: Duration.zero,
  entry: stage == 0 ? VisitEntry.start : VisitEntry.next,
);

StudioClip _tone(Directory folder) {
  final file = File("${folder.path}/tone.wav");
  final result = Process.runSync("ffmpeg", [
    "-v",
    "error",
    "-f",
    "lavfi",
    "-i",
    "sine=frequency=900:duration=0.15:sample_rate=48000",
    file.path,
  ]);
  if (result.exitCode != 0) throw StateError("${result.stderr}");
  final sound = StudioSound(
    hash: sha256.convert(file.readAsBytesSync()).toString(),
    name: "test tone",
    format: "wav",
    length: 150.ms,
  );
  final destination = File("${folder.path}/media/talk/${sound.file}");
  destination.parent.createSync(recursive: true);
  file.renameSync(destination.path);
  return StudioClip(
    id: "tone",
    key: "board/show",
    track: ClipTrack.sound,
    sound: TalkSound(sound),
  );
}

TakeBranch _record(
  Directory folder, {
  StudioClip? tone,
  bool recorded = true,
  bool secret = false,
}) {
  final manifest = TakeManifest(
    id: "sample",
    title: "omit-this-title",
    talk: "test",
    started: DateTime.utc(2026),
    slides: const ["board"],
    played: Overrides.none,
    studio: StudioLayer(Overrides.none, [?tone]),
    initial: {if (recorded) "audio": 1},
  );
  final records = [
    _visit(1, Duration.zero, "show", 0),
    TakeCue(
      order: 2,
      at: 150.ms,
      visit: "show",
      key: "board/show",
      kind: StudioKind.stage,
      reached: true,
    ),
    if (tone != null && recorded)
      TakeOutcome(
        order: 3,
        at: 150.ms,
        visit: "show",
        id: "tone1",
        origin: TakeOrigin.script,
        operation: "audio.start@1",
        result: {
          ...TakeAudio(
            [
              PlacedClip(
                tone,
                (tone.sound as TalkSound).sound,
                tone.key,
                Duration.zero,
              ),
            ].mixFrom(Duration.zero).single,
          ).toJson(part: "effects"),
          if (secret) "secret": true,
        },
      ),
    TakeOutcome(
      order: 4,
      at: 200.ms,
      visit: "show",
      id: "light",
      origin: TakeOrigin.script,
      operation: "state.sample@1",
      result: const {
        "lamp": {"version": 1, "value": true},
      },
    ),
    TakeOutcome(
      order: 5,
      at: 300.ms,
      visit: "show",
      id: "win",
      origin: TakeOrigin.presenter,
      operation: TakeScores.award,
      result: const {
        "player": "blue",
        "award": 1,
        "question": "board",
        "points": 1,
      },
    ),
    _visit(6, 400.ms, "skip", 1),
    _visit(7, 600.ms, "end", 2),
    TakeOutcome(
      order: 8,
      at: 700.ms,
      visit: "end",
      id: "undo",
      origin: TakeOrigin.presenter,
      operation: TakeScores.correction,
      corrects: "win",
      result: const {"award": 1},
    ),
    TakeEnd(order: 9, at: 1.seconds),
  ];
  File(
    "${folder.path}/take.jsonl",
  ).writeAsStringSync(encodeTakeHeader(manifest) + encodeTakeBatch(records));
  final branch = TakeBranch.of(PerformanceTake(manifest, records)).adding([
    TrimTake(100.ms, 900.ms),
    CutVisit("skip"),
    RetimeVisit("show", 800.ms),
  ]);
  File("${folder.path}/edits.json").writeAsStringSync(branch.encode());
  return branch;
}

/// A talk whose first stage says something after a second, with the points.
class _Spoken extends Slide with QuestionSlide {
  const _Spoken();

  @override
  String get id => "board";

  @override
  Question get question => const Question();

  @override
  Widget build(BuildContext context) => const Scoreboard();

  @override
  Iterable<Script> script(AnimationRef ref) => [
    ref.stage("show", (ref) sync* {
      yield wait(1.seconds);
      ref.say("One second in.");
    }),
    ref.stage("skip", (ref) => [wait(1.seconds)]),
  ];
}

final _spokenDeck = Deck(
  title: "Test",
  designSize: const Size(1200, 400),
  slides: const [_Spoken()],
  extensions: const [
    Quiz(players: [_team, _rival]),
  ],
);

/// Saves [records] as a take of the talk, with [edits].
void _save(
  Directory folder,
  List<TakeRecord> records, {
  List<TakeEdit> edits = const [],
}) {
  final manifest = TakeManifest(
    id: "sample",
    title: "talk",
    talk: "test",
    started: DateTime.utc(2026),
    slides: const ["board"],
    played: Overrides.none,
    studio: StudioLayer(Overrides.none, const []),
  );
  File(
    "${folder.path}/take.jsonl",
  ).writeAsStringSync(encodeTakeHeader(manifest) + encodeTakeBatch(records));
  if (edits.isEmpty) return;
  final branch = TakeBranch.of(PerformanceTake(manifest, records));
  File(
    "${folder.path}/edits.json",
  ).writeAsStringSync(branch.adding(edits).encode());
}

TakeOutcome _award(int order, Duration at, Player player, int points) =>
    TakeOutcome(
      order: order,
      at: at,
      visit: "show",
      id: "award$order",
      origin: TakeOrigin.presenter,
      operation: TakeScores.award,
      result: {
        "player": player.id,
        "award": order,
        "question": "board",
        "points": points,
      },
    );

Uint8List _decode(String file, List<String> options) {
  final result = Process.runSync("ffmpeg", [
    "-v",
    "error",
    "-i",
    file,
    ...options,
    "pipe:1",
  ], stdoutEncoding: null);
  if (result.exitCode != 0) throw StateError("${result.stderr}");
  return result.stdout as Uint8List;
}

void main() {
  setUpAll(loadAppFonts);
  late Directory folder;
  late DeckRequest request;
  setUp(() {
    Playthrough.forgetShared();
    folder = Directory.systemTemp.createTempSync("take_film");
    request = DeckRequest.parse([
      "film",
      "test",
      "--take",
      folder.path,
      "--fps",
      "10",
      "--output",
      "${folder.path}/take.mp4",
    ]).forRun(deck: "test", out: "${folder.path}/out");
  });
  tearDown(() => folder.deleteSync(recursive: true));

  Future<List<String>> captionsOf(WidgetTester tester) async {
    final spoken = DeckRequest.parse([
      ...["film", "test", "--take", folder.path, "--fps", "10", "--captions"],
      ...["--audio", "none", "--output", "${folder.path}/spoken.mp4"],
    ]).forRun(deck: "test", out: "${folder.path}/spoken");
    await runDeckRequest(tester, {"test": _spokenDeck}, spoken);
    return [
      for (final line in File("${folder.path}/spoken.srt").readAsLinesSync())
        if (line.contains("-->")) line,
    ];
  }

  testWidgets("the captions follow the cuts and the speed of a visit", (
    tester,
  ) async {
    final records = [
      _visit(1, Duration.zero, "show", 0),
      _visit(2, 2.seconds, "skip", 1),
      TakeEnd(order: 3, at: 2500.ms),
    ];
    _save(folder, records, edits: [TrimTake(500.ms, 2500.ms)]);
    expect(await captionsOf(tester), [
      "00:00:00,500 --> 00:00:01,500",
    ], reason: "a second in is half a second after the trim");
    _save(folder, records, edits: [RetimeVisit("show", 1.seconds)]);
    expect(await captionsOf(tester), [
      "00:00:00,500 --> 00:00:01,000",
    ], reason: "twice as fast, a second in is half a second");
  });

  testWidgets("a stage shown again says its words again", (tester) async {
    _save(folder, [
      _visit(1, Duration.zero, "show", 0),
      TakeVisit(
        order: 2,
        at: 1500.ms,
        id: "again",
        key: "board/show",
        slide: 0,
        stage: 0,
        within: Duration.zero,
        entry: VisitEntry.restart,
      ),
      TakeEnd(order: 3, at: 4.seconds),
    ]);
    expect(await captionsOf(tester), [
      "00:00:01,000 --> 00:00:01,500",
      "00:00:02,500 --> 00:00:03,700",
    ], reason: "once in each visit, as it was heard");
  });

  testWidgets("a film of the scores glides on the recorded clock", (
    tester,
  ) async {
    _save(folder, [
      _visit(1, Duration.zero, "show", 0),
      _award(2, 100.ms, _team, 10),
      _award(3, 1.seconds, _rival, 30),
      TakeEnd(order: 4, at: 3.seconds),
    ]);
    final film = TakeFilm.open(_spokenDeck, request);
    Future<List<Object>> pictureAt(Duration at, {bool alone = false}) async {
      if (alone) await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(MaterialApp(home: film.pictureAt(at)));
      final board = find.byType(Scoreboard);
      final numbers = find.descendant(
        of: board,
        matching: find.textContaining(RegExp(r"^\d+$")),
      );
      return [
        for (final name in ["Team", "Rival"])
          tester.getTopLeft(find.text(name)).dy.round(),
        for (final text in tester.widgetList<Text>(numbers)) text.data!,
      ];
    }

    final times = [0, 100, 300, 800, 1000, 1200, 1700, 2500];
    final played = [for (final at in times) await pictureAt(at.ms)];
    final alone = [for (final at in times) await pictureAt(at.ms, alone: true)];
    expect(
      played,
      alone,
      reason: "a frame is the same whatever was drawn before it",
    );
    final [_, start, rising, team, _, passing, after, end] = [
      for (final picture in played)
        (int.parse("${picture[3]}"), int.parse("${picture[5]}")),
    ];
    expect(
      (start, team, after, end),
      ((0, 0), (10, 0), (10, 30), (10, 30)),
      reason: "every total ends where the recording left it",
    );
    expect(
      rising.$1,
      inExclusiveRange(0, 10),
      reason: "and counts up in between, as it did live",
    );
    expect(
      passing.$2,
      inExclusiveRange(0, 30),
      reason: "and the other total counts up after its own award",
    );
    expect(
      played.last[1] as int,
      lessThan(played.last[0] as int),
      reason: "the player with more points has gone to the top",
    );
  });

  test("a film samples the bundled video and holds the last picture", () {
    final assets = Directory("build/unit_test_assets")
      ..createSync(recursive: true);
    final sample = assets.createTempSync("video_test");
    addTearDown(() => sample.deleteSync(recursive: true));
    final key = "${sample.uri.pathSegments.reversed.elementAt(1)}/sample.mp4";
    final movie = Process.runSync("ffmpeg", [
      "-v",
      "error",
      "-f",
      "lavfi",
      "-i",
      "color=red:s=16x16:d=0.5:r=10",
      "-f",
      "lavfi",
      "-i",
      "color=blue:s=16x16:d=0.5:r=10",
      "-filter_complex",
      "concat=n=2:v=1:a=0",
      "${assets.path}/$key",
    ]);
    expect(movie.exitCode, 0, reason: "The synthetic movie must encode");
    final frames = VideoFrames();
    final first = frames.frame(key, Duration.zero);
    final second = frames.frame(key, 700.ms);
    final hold = frames.frame(key, 1.seconds);
    expect(
      first.bytes,
      isNot(orderedEquals(second.bytes)),
      reason: "A film must show the change from red to blue",
    );
    expect(
      hold.bytes,
      orderedEquals(second.bytes),
      reason: "An exact end seek must keep the last blue frame",
    );
    expect(
      frames.frame(key, 1.seconds),
      same(hold),
      reason: "A stationary clock must not launch another decoder",
    );
    expect(
      () => frames.frame("../$key", Duration.zero),
      throwsFormatException,
      reason: "Only bundled assets may be opened",
    );
  });

  testWidgets(
    "a private film includes protected pictures and audio only by explicit choice",
    (tester) async {
      final branch = _record(folder, tone: _tone(folder), secret: true);
      final locked = TakeFilm.open(_deck, request);
      expect(
        locked.mix(request, Duration.zero, 1.seconds),
        isEmpty,
        reason: "A normal export cannot play protected audio",
      );
      final private = DeckRequest.parse([
        "film",
        "test",
        "--take",
        folder.path,
        "--take-revision",
        "${branch.revision}",
        "--reveal",
        "--fps",
        "10",
        "--output",
        "${folder.path}/private.mp4",
      ]).forRun(deck: "test", out: "${folder.path}/private");
      await runDeckRequest(tester, {"test": _deck}, private);
      final rgb = _decode(private.output!, [
        "-vf",
        "crop=2:2,scale=1:1",
        "-f",
        "rawvideo",
        "-pix_fmt",
        "rgb24",
      ]);
      expect(
        rgb,
        hasLength(27),
        reason: "All nine private frames should be present",
      );
      expect(
        rgb.every((value) => value > 200),
        isTrue,
        reason: "The protected white picture should appear in the private copy",
      );
      final pcm = _decode(private.output!, [
        "-vn",
        "-ac",
        "1",
        "-ar",
        "48000",
        "-f",
        "s16le",
      ]).buffer.asInt16List();
      expect(
        pcm.any((value) => value.abs() > 300),
        isTrue,
        reason: "The selected protected audio should reach the private film",
      );
    },
  );

  testWidgets(
    "edited state, quiz, cuts and pinned audio reach the encoded film",
    (tester) async {
      _record(folder, tone: _tone(folder));
      await runDeckRequest(tester, {"test": _deck}, request);
      final text = File("${request.out}/report.json").readAsStringSync();
      final report = jsonDecode(text) as Map<String, Object?>;
      expect(
        text,
        isNot(contains("omit-this-title")),
        reason: "Private manifest text stays out of the report",
      );
      expect(
        text,
        isNot(contains("blue")),
        reason: "The report omits player ids",
      );
      expect(
        report["frames"],
        9,
        reason:
            "The trim keeps 600 ms of retimed motion and 300 ms after the cut",
      );
      expect((report["steps"]! as List).map((step) => (step as Map)["stage"]), [
        1,
        3,
      ], reason: "The cut visit should never appear");
      final rgb = _decode(request.output!, [
        "-vf",
        "crop=2:2,scale=1:1",
        "-f",
        "rawvideo",
        "-pix_fmt",
        "rgb24",
      ]);
      final colors = [
        for (var i = 0; i < rgb.length; i += 3)
          (rgb[i] > 200, rgb[i + 1] > 200, rgb[i + 2] > 200),
      ];
      const red = (true, false, false);
      const green = (false, true, false);
      const blue = (false, false, true);
      expect(
        colors,
        [red, red, green, green, blue, blue, blue, green, green],
        reason:
            "The decoded pixels follow sampled state, an award and its correction with secrets hidden",
      );
      final audio = _decode(request.output!, [
        "-vn",
        "-ac",
        "1",
        "-ar",
        "48000",
        "-f",
        "s16le",
      ]).buffer.asInt16List();
      bool audible(int start, int end) => audio
          .sublist(start * 48, end * 48)
          .any((sample) => sample.abs() > 300);
      expect(
        audible(0, 70),
        isFalse,
        reason: "The cue follows the edited start",
      );
      expect(
        audible(130, 210),
        isTrue,
        reason: "The pinned tone should be heard after 100 ms",
      );
      expect(
        audible(280, 800),
        isFalse,
        reason: "Retiming a visit preserves pitch and source duration",
      );
    },
  );

  testWidgets("a silent lossless excerpt can be exported without missing media", (
    tester,
  ) async {
    final tone = _tone(folder);
    _record(folder, tone: tone);
    File(
      "${folder.path}/media/talk/${(tone.sound as TalkSound).sound.file}",
    ).writeAsStringSync("changed");
    await expectLater(
      runDeckRequest(tester, {"test": _deck}, request),
      throwsFormatException,
      reason: "Changed media must not sneak into an export",
    );
    expect(
      File(request.output!).existsSync(),
      isFalse,
      reason: "A bad source should fail before writing video",
    );
    final selection = DeckRequest.parse([
      "film",
      "test",
      "--take",
      folder.path,
      "--fps",
      "10",
      "--range",
      "400ms..700ms",
      "--audio",
      "none",
      "--output",
      "${folder.path}/selection.mkv",
    ]).forRun(deck: "test", out: "${folder.path}/out");
    await runDeckRequest(tester, {"test": _deck}, selection);
    final result = Process.runSync("ffprobe", [
      "-v",
      "error",
      "-count_frames",
      "-show_entries",
      "stream=codec_name,nb_read_frames",
      "-of",
      "json",
      selection.output!,
    ]);
    final streams = (jsonDecode(result.stdout as String) as Map)["streams"];
    expect(
      streams,
      [
        {"codec_name": "ffv1", "nb_read_frames": "3"},
      ],
      reason:
          "The edited selection contains three lossless frames and no audio stream",
    );
  });

  test(
    "recorded excerpts retain the source offset and end at the selection",
    () {
      _record(folder, tone: _tone(folder));
      final film = TakeFilm.open(_deck, request);
      final sound = film.mix(request, 150.ms, 200.ms).single;
      expect(
        sound.seek,
        50.ms,
        reason: "An excerpt begins inside the sound that started at 100 ms",
      );
      expect(sound.plays, 50.ms, reason: "The sound ends with the excerpt");
    },
  );

  test("legacy cues and range selections follow the edited output clock", () {
    _record(folder, tone: _tone(folder), recorded: false);
    final film = TakeFilm.open(_deck, request);
    final sound = film.mix(request, 150.ms, 600.ms).single;
    expect(
      sound.seek,
      50.ms,
      reason: "An excerpt begins inside the already playing tone",
    );
    expect(
      sound.delay,
      Duration.zero,
      reason: "The first sample of the excerpt should be audible",
    );
  });

  test(
    "stale, contradictory and damaged edits never fall back to autoplay",
    () {
      final branch = _record(folder);
      final stale = DeckRequest.parse([
        "film",
        "test",
        "--take",
        folder.path,
        "--take-revision",
        "0",
      ]);
      expect(
        () => TakeFilm.open(_deck, stale),
        throwsFormatException,
        reason: "An edit changed since the dialog opened",
      );
      final edits = File("${folder.path}/edits.json")
        ..writeAsStringSync(branch.adding([CutVisit("show")]).encode());
      expect(
        () => TakeFilm.open(_deck, request),
        throwsFormatException,
        reason: "A cut with unresolved outcomes requires a decision",
      );
      edits.writeAsStringSync("{");
      expect(
        () => TakeFilm.open(_deck, request),
        throwsFormatException,
        reason: "Broken edits must never disappear silently",
      );
    },
  );
}
