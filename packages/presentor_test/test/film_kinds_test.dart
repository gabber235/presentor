import "dart:convert";
import "dart:io";
import "dart:math";
import "dart:typed_data";

import "package:crypto/crypto.dart";
import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_cli/presentor_cli.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_test/presentor_test.dart";

final _height = Signal.constant(0.0, debugLabel: "height");

abstract final class _Sounds {
  static const pop = SoundKind("pop");
  static const whoosh = SoundKind("whoosh", importance: SoundImportance.low);
  static const impact = SoundKind("impact", importance: SoundImportance.high);
}

class _Short extends _Hits {
  const _Short();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("only", (ref) sync* {
      ref.plan(Animator.timeOf(62));
      yield* ref.waitFor(100.ms);
    });
  }
}

class _Hits extends Slide {
  const _Hits();

  @override
  String get id => "Hits";

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) => Center(
      child: Container(
        width: 40,
        height: 20 + 40 * ref.watch(_height),
        color: const Color(0xFF3366FF),
      ),
    ),
  );

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("hits", (ref) sync* {
      yield* ref.beat(
        "a",
        150.ms,
        (time) => _height(1.0, time),
        sounds: [_Sounds.pop],
      );
      yield* ref.beat(
        "b",
        150.ms,
        (time) => _height(0.0, time),
        sounds: [_Sounds.pop],
      );
      yield* ref.waitFor(500.ms);
      yield* ref.beat(
        "c",
        400.ms,
        (time) => _height(1.0, time),
        sounds: [_Sounds.whoosh],
      );
      yield* ref.waitFor(300.ms);
      yield* ref.beat(
        "d",
        400.ms,
        (time) => _height(0.0, time),
        sounds: [_Sounds.impact],
      );
      yield* ref.waitFor(600.ms);
    });
    yield* ref.stage("after", (ref) sync* {
      yield* ref.waitFor(300.ms);
    });
  }
}

/// The audio of [film] from [from] to [to], decoded to mono 48 kHz samples.
Float64List _samples(File film, Duration from, Duration to) {
  final result = Process.runSync("ffmpeg", [
    ...["-hide_banner", "-loglevel", "error", "-i", film.path],
    ...[
      "-ss",
      "${from.inMicroseconds / 1e6}",
      "-t",
      "${(to - from).inMicroseconds / 1e6}",
    ],
    ...["-ac", "1", "-ar", "48000", "-f", "s16le", "-"],
  ], stdoutEncoding: null);
  if (result.exitCode != 0) throw StateError("ffmpeg: ${result.stderr}");
  final bytes = Uint8List.fromList(result.stdout as List<int>);
  final view = ByteData.sublistView(bytes);
  return Float64List.fromList([
    for (var at = 0; at + 1 < bytes.length; at += 2)
      view.getInt16(at, Endian.little) / 32768,
  ]);
}

/// The frequency of a pure tone in [samples] at 48 kHz, from its rising
/// zero crossings, each placed between its two samples.
double _frequency(Float64List samples) {
  final crossings = <double>[];
  for (var index = 1; index < samples.length; index++) {
    final (a, b) = (samples[index - 1], samples[index]);
    if (a < 0 && b >= 0) crossings.add(index - 1 + a / (a - b));
  }
  return (crossings.length - 1) * 48000 / (crossings.last - crossings.first);
}

/// The level of [samples] in dB of full scale, from their mean square.
double _level(Float64List samples) {
  final power = samples.fold<double>(0, (sum, value) => sum + value * value);
  return 10 * log(power / samples.length) / ln10;
}

class _Handover extends Slide {
  const _Handover();

  @override
  String get id => "Handover";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("score", (ref) => ref.waitFor(1.seconds));
    yield* ref.stage("bed", (ref) sync* {
      ref.set(
        SoundLane.music,
        SoundBed.loop(const SoundTrack("pop"), fade: 100.ms),
      );
      yield* ref.waitFor(1.seconds);
    });
    yield* ref.stage("again", (ref) sync* {
      ref.set(SoundLane.music, null);
      yield* ref.waitFor(1.seconds);
    });
  }
}

void main() {
  setUpAll(loadAppFonts);
  setUp(Playthrough.forgetShared);

  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync("film_kinds"));
  tearDown(() => folder.deleteSync(recursive: true));

  final deck = Deck(
    title: "Hits",
    slides: const [_Hits()],
    designSize: const Size(160, 90),
  );

  /// A library at `sounds/` in [folder] with a group per kind: pop of one
  /// 1000 Hz tone, whoosh of a 600 Hz one and impact of a 400 Hz one, each
  /// 120 ms at the same level, so the evened gain is the same for each.
  String library() {
    final sounds = Directory("${folder.path}/sounds/audio")
      ..createSync(recursive: true);
    final path = "${folder.path}/sounds/${SoundLibrary.file}";
    final store = StudioStore.create(path, schema: StudioSchema.library);
    final edits = <RowEdit>[];
    final audio = <String, String>{};
    for (final (kind, hertz) in [
      ("pop", 1000),
      ("whoosh", 600),
      ("impact", 400),
    ]) {
      final made = File("${folder.path}/$kind.wav");
      final result = Process.runSync("ffmpeg", [
        ...["-y", "-loglevel", "error", "-f", "lavfi"],
        ...["-i", "sine=frequency=$hertz:sample_rate=48000:duration=0.12"],
        made.path,
      ]);
      if (result.exitCode != 0) throw StateError("ffmpeg: ${result.stderr}");
      final sound = made
          .measuredWav(name: kind)
          .withCredits(source: "own", license: "CC0-1.0", author: "test");
      expect(
        sha256.convert(made.readAsBytesSync()).toString(),
        sound.hash,
        reason: "a sound should be named by its audio",
      );
      edits.addAll([
        RowEdit.sound(sound.hash, sound),
        RowEdit.group(kind, sound.hash),
      ]);
      audio[sound.hash] = made.path;
    }
    store
      ..apply(StudioChange(edits, audio: audio), folder: sounds.parent.path)
      ..close();
    return path;
  }

  for (final selection in [false, true]) {
    testWidgets(
      "a single stage retains its partial last frame (selection $selection)",
      (tester) async {
        final out = "${folder.path}/out";
        final film = File("${folder.path}/one.mp4");
        final request = DeckRequest.parse([
          "film",
          "one",
          "--fps",
          "10",
          "--output",
          film.path,
          if (selection) ...["--range", "1016.667ms..1033.333ms"],
        ]).forRun(deck: "one", out: out);
        final one = Deck(
          title: "One",
          slides: const [_Short()],
          designSize: const Size(160, 90),
        );
        await runDeckRequest(tester, {"one": one}, request);
        final report =
            jsonDecode(File("$out/report.json").readAsStringSync()) as Map;
        expect(
          report["frames"],
          selection ? 1 : 11,
          reason:
              "The last two talk frames occupy one more output frame at 10 fps",
        );
      },
    );
  }

  for (final lane in ["voice", "none", "music"]) {
    testWidgets("rendering a range with $lane excludes the other tracks", (
      tester,
    ) async {
      final talk = Directory("${folder.path}/talk")..createSync();
      final file = File("${folder.path}/recording.wav");
      final result = Process.runSync("ffmpeg", [
        "-loglevel",
        "error",
        "-f",
        "lavfi",
        "-i",
        "sine=frequency=700:sample_rate=48000:duration=1",
        file.path,
      ]);
      if (result.exitCode != 0) throw StateError("${result.stderr}");
      final sound = file.measured(name: "Recording");
      final db = "${talk.path}/studio.db";
      final voice = StudioClip(
        id: "take",
        key: StudioClip.fixed,
        track: ClipTrack.narration,
        sound: TalkSound(sound),
      );
      final music = voice.copyWith(
        id: "bed",
        track: ClipTrack.music,
        key: "Hits/hits/c",
        offset: -700.ms,
      );
      StudioStore.create(db)
        ..apply(
          StudioChange(
            [RowEdit.clip(voice.id, voice), RowEdit.clip(music.id, music)],
            audio: {sound.hash: file.path},
          ),
          folder: talk.path,
        )
        ..close();
      final out = "${folder.path}/out";
      final film = File("${folder.path}/part.mp4");
      final request = DeckRequest.parse([
        "film",
        "hits",
        "--fps",
        "30",
        "--output",
        film.path,
        "--audio",
        lane,
        "--range",
        "100ms..600ms",
      ]).forRun(deck: "hits", out: out, studioFile: db, libraryFile: library());
      await runDeckRequest(tester, {"hits": deck}, request);
      final report =
          jsonDecode(File("$out/report.json").readAsStringSync()) as Map;
      expect(
        report["frames"],
        15,
        reason: "The requested half second contains fifteen frames",
      );
      final probe = Process.runSync("ffprobe", [
        "-v",
        "error",
        "-show_entries",
        "stream=codec_type",
        "-of",
        "csv=p=0",
        film.path,
      ]);
      expect(probe.exitCode, 0, reason: "The output must be a readable movie");
      expect("${probe.stdout}".trim().split("\n"), [
        "video",
        if (lane != "none") "audio",
      ], reason: "Silent export should omit the audio stream entirely");
      if (lane == "none") return;
      final events = ((report["audio"] as Map)["events"] as List).cast<Map>();
      expect(
        events.single["clip"],
        lane == "voice" ? "take" : "bed",
        reason: "The requested lane includes audio that leads a later cue",
      );
      final samples = await tester.runAsync(
        () async => _samples(film, 50.ms, 350.ms),
      );
      expect(
        _frequency(samples!),
        closeTo(700, 5),
        reason:
            "The selected track is audible even if its cue follows the range",
      );
    });
  }

  testWidgets("a film brings the studio's music back after a bed", (
    tester,
  ) async {
    final talk = Directory("${folder.path}/talk")..createSync();
    final file = File("${folder.path}/score.wav");
    final result = Process.runSync("ffmpeg", [
      ...["-loglevel", "error", "-f", "lavfi"],
      ...["-i", "sine=frequency=700:sample_rate=48000:duration=10"],
      file.path,
    ]);
    if (result.exitCode != 0) throw StateError("${result.stderr}");
    final sound = file.measured(name: "score");
    final score = StudioClip(
      id: "score",
      key: "Handover/score",
      track: ClipTrack.music,
      sound: TalkSound(sound),
    );
    final holds = Overrides({
      for (final stage in ["score", "bed", "again"])
        StudioSetting.hold.on("Handover/$stage"): 1.seconds,
    });
    final db = "${talk.path}/studio.db";
    StudioStore.create(db)
      ..apply(
        StudioChange(
          StudioLayer.none.changeTo(StudioLayer(holds, [score])).edits,
          audio: {sound.hash: file.path},
        ),
        folder: talk.path,
      )
      ..close();
    final out = "${folder.path}/out";
    final film = File("${folder.path}/handover.mp4");
    final request =
        DeckRequest.parse([
          ...["film", "handover", "--fps", "30", "--output", film.path],
        ]).forRun(
          deck: "handover",
          out: out,
          studioFile: db,
          libraryFile: library(),
        );
    await runDeckRequest(tester, {
      "handover": Deck(
        title: "Handover",
        slides: const [_Handover()],
        designSize: const Size(160, 90),
      ),
    }, request);
    final heard = await tester.runAsync(
      () async => [
        for (final (from, to) in [
          (300.ms, 900.ms),
          (1500.ms, 1900.ms),
          (2300.ms, 2900.ms),
        ])
          _frequency(_samples(film, from, to)),
      ],
    );
    expect(heard, [
      closeTo(700, 5),
      closeTo(1000, 40),
      closeTo(700, 5),
    ], reason: "the score should give way to the bed and come back after it");
  });

  for (final (from, to, key, hertz) in [
    (0, 500, "Hits/hits/a", 1000),
    (700, 1300, "Hits/hits/c", 600),
  ]) {
    testWidgets("a selection of only sounds from ${from}ms plays its picks", (
      tester,
    ) async {
      final out = "${folder.path}/out";
      final film = File("${folder.path}/part.mp4");
      final request =
          DeckRequest.parse([
            ...["film", "hits", "--fps", "30", "--output", film.path],
            ...["--audio", "sounds", "--range", "${from}ms..${to}ms"],
          ]).forRun(
            deck: "hits",
            out: out,
            studioFile: "${folder.path}/talk/studio.db",
            libraryFile: library(),
          );
      await runDeckRequest(tester, {"hits": deck}, request);
      final report =
          jsonDecode(File("$out/report.json").readAsStringSync()) as Map;
      final audio = report["audio"] as Map?;
      expect(audio, isNotNull, reason: "the selection holds a pick to mix");
      final event = (audio!["events"] as List).cast<Map>().firstWhere(
        (event) => event["key"] == key,
        orElse: () => fail("the pick of $key plays in the selection"),
      );
      final start = max(0, (event["startMs"]! as num).toInt()).ms;
      final samples = await tester.runAsync(
        () async => _samples(film, start + 10.ms, start + 90.ms),
      );
      expect(
        _level(samples!),
        greaterThan(-50),
        reason: "the pick should be heard in the film",
      );
      expect(
        _frequency(samples),
        closeTo(hertz, hertz * .03),
        reason: "the tone heard should be the pick's",
      );
    });
  }

  testWidgets("the film mixes each kind's pick with its pitch and level", (
    tester,
  ) async {
    final out = "${folder.path}/out";
    final film = File("${folder.path}/hits.mkv");
    final request =
        DeckRequest.parse([
          ...["film", "hits", "--fps", "30", "--output", film.path],
        ]).forRun(
          deck: "hits",
          out: out,
          studioFile: "${folder.path}/talk/studio.db",
          libraryFile: library(),
        );
    await runDeckRequest(tester, {"hits": deck}, request);
    final report =
        jsonDecode(File("$out/report.json").readAsStringSync()) as Map;

    final events = ((report["audio"]! as Map)["events"]! as List).cast<Map>();
    expect(
      [for (final event in events) (event["key"], event["kind"])],
      [
        ("Hits/hits/a", "pop"),
        ("Hits/hits/b", "pop"),
        ("Hits/hits/c", "whoosh"),
        ("Hits/hits/d", "impact"),
      ],
      reason: "each beat's kind should play its pick in the film",
    );
    final byKey = {for (final event in events) event["key"]: event};
    final b = byKey["Hits/hits/b"]!;
    expect(
      File(
        "${folder.path}/talk/${AudioFolders.pitched}/"
        "${b["sound"]}_${b["cents"]}.wav",
      ).existsSync(),
      isTrue,
      reason: "the film should mix the shift rendered in the talk's build",
    );
    expect(
      (b["cents"]! as num).abs(),
      inInclusiveRange(1, 30),
      reason: "the second pop 150 ms after the first should be shifted",
    );

    final samples = {
      for (final event in events)
        event["key"]: await tester.runAsync(() async {
          final start = (event["startMs"]! as num).toInt().ms;
          return _samples(film, start + 10.ms, start + 110.ms);
        }),
    };
    final a = _frequency(samples["Hits/hits/a"]!);
    final shifted = _frequency(samples["Hits/hits/b"]!);
    final cents = 1200 * log(shifted / a) / ln2;
    expect(
      a,
      closeTo(1000, 1),
      reason: "the first pop should play at its own 1000 Hz",
    );
    expect(
      cents,
      closeTo((b["cents"]! as num).toDouble(), 2),
      reason: "the film should shift the second pop by the cents it reports",
    );
    final levels = {
      for (final MapEntry(:key, :value) in samples.entries) key: _level(value!),
    };
    final evened = {
      for (final sound in StudioStore.read(
        "${folder.path}/sounds/${SoundLibrary.file}",
        (store) => store.library,
        schema: StudioSchema.library,
      ).sounds.values)
        sound.name: sound.evenedGain,
    };
    double reported(String key) => (byKey[key]!["levelDb"]! as num).toDouble();
    for (final (key, sound, importance) in [
      ("Hits/hits/a", "pop", SoundImportance.normal),
      ("Hits/hits/c", "whoosh", SoundImportance.low),
      ("Hits/hits/d", "impact", SoundImportance.high),
    ]) {
      expect(
        reported(key),
        closeTo(evened[sound]! + importance.level, 1e-9),
        reason:
            "the level of $sound should be its evened gain plus "
            "${importance.level} dB for its importance",
      );
    }
    final source = await tester.runAsync(
      () async =>
          _level(_samples(File("${folder.path}/pop.wav"), 10.ms, 110.ms)),
    );
    expect(
      levels["Hits/hits/a"],
      closeTo(source! + reported("Hits/hits/a"), 0.3),
      reason:
          "the film should play the first pop at its own level plus the "
          "gain it reports, with no loss from mono to stereo",
    );
    for (final key in ["Hits/hits/c", "Hits/hits/d"]) {
      expect(
        levels[key]! - levels["Hits/hits/a"]!,
        closeTo(reported(key) - reported("Hits/hits/a"), 0.3),
        reason:
            "the film should sound $key as much over or under the first pop "
            "as their levels say",
      );
    }
  });
}
