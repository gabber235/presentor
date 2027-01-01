import "dart:convert";
import "dart:io";
import "dart:math";

import "package:crypto/crypto.dart";
import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_cli/presentor_cli.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_test/presentor_test.dart";
import "package:presentor_test/src/film_audio.dart";

final _height = Signal.constant(0.0, debugLabel: "height");

class _Launch extends Slide {
  const _Launch();

  @override
  String get id => "Launch";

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
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("intro", (ref) sync* {
      yield ref.beat("rise", 400.ms, (time) => _height(1.0, time));
    });
    yield ref.stage("fall", (ref) sync* {
      yield fork(
        ref.loop("bounce", (ref) sync* {
          yield ref.beat("drop", 300.ms, (time) => _height(0.0, time));
        }),
      );
    });
  }
}

final _clock = ClockSignal(debugLabel: "clock");

/// Hops that each wait for a clock, as actors wait for their world: three
/// frames of the talk at a time, which no film at [_fps] frames a second
/// draws all of.
class _Relay extends Slide {
  const _Relay();

  @override
  String get id => "Relay";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("hops", (ref) sync* {
      ref.set(_clock.speed, 1.0);
      yield wait(50.ms);
      yield fork(
        ref.loop("hop", times: 12, (ref) sync* {
          final next = ref.read(_clock) + .05;
          yield waitUntil((_) => ref.read(_clock) >= next);
          yield ref.beat("hop", 50.ms, wait);
        }),
      );
      yield wait(2.seconds);
    });
  }
}

List<StudioClip> _none(StudioSound tick) => const [];

const _fps = 30;

/// One frame of the film: whole frames of the animator, as the film ticks.
final _frame = (framesPerSecond ~/ _fps).frames;

/// The tones a test films with, made by ffmpeg into this folder.
extension on Directory {
  /// A sine tone of [hertz] that lasts [length], at [volume], as a wav
  /// file [name].
  File tone(
    String name, {
    required int hertz,
    required Duration length,
    double? volume,
    String? codec,
  }) {
    final file = File("$path/$name");
    final result = Process.runSync("ffmpeg", [
      ...["-y", "-loglevel", "error", "-f", "lavfi"],
      "-i",
      "sine=frequency=$hertz:sample_rate=48000:"
          "duration=${length.inMicroseconds / 1000000}",
      if (volume != null) ...["-af", "volume=$volume"],
      if (codec != null) ...["-c:a", codec],
      file.path,
    ]);
    if (result.exitCode != 0) throw StateError("ffmpeg: ${result.stderr}");
    return file;
  }

  /// A sine tone of [hertz] that lasts [length] as the sound [name] of the
  /// talk in this folder: its audio in `audio/`, named by its sha256.
  StudioSound sound(
    String name, {
    required int hertz,
    required Duration length,
    double? volume,
    String? codec,
  }) {
    final made = Directory("$path/made")..createSync(recursive: true);
    final file = made.tone(
      "$name.wav",
      hertz: hertz,
      length: length,
      volume: volume,
      codec: codec,
    );
    final sound = StudioSound(
      hash: sha256.convert(file.readAsBytesSync()).toString(),
      name: name,
      format: "wav",
      length: length,
    );
    file.renameSync("$path/${sound.file}");
    return sound;
  }
}

/// What ffprobe and ffmpeg tell of a film.
extension on File {
  /// The kinds of its streams, such as `video` and `audio`.
  List<String> get streams {
    final result = Process.runSync("ffprobe", [
      ...["-v", "error", "-show_entries", "stream=codec_type"],
      ...["-of", "csv=p=0", path],
    ]);
    return "${result.stdout}".trim().split("\n");
  }

  /// The mean loudness, in dB, of the part of its audio near [hertz]
  /// between [from] and [to], from ffmpeg's volumedetect.
  double loudnessNear(
    int hertz, {
    required Duration from,
    required Duration to,
  }) {
    final result = Process.runSync("ffmpeg", [
      ...["-hide_banner", "-nostats", "-i", path],
      "-af",
      "atrim=start=${_secondsOf(from)}:end=${_secondsOf(to)},"
          "bandpass=f=$hertz:width_type=q:w=20,volumedetect",
      ...["-f", "null", "-"],
    ]);
    final mean = RegExp(
      "mean_volume: (-?[0-9.]+|-inf) dB",
    ).firstMatch("${result.stderr}");
    if (mean == null) throw StateError("ffmpeg: ${result.stderr}");
    return mean[1] == "-inf" ? double.negativeInfinity : double.parse(mean[1]!);
  }

  /// When sound starts after a silence, from ffmpeg's silencedetect; a
  /// silence that lasts to the end also ends there.
  List<Duration> get onsets {
    final result = Process.runSync("ffmpeg", [
      ...["-hide_banner", "-nostats", "-i", path],
      ...["-af", "silencedetect=noise=-40dB:d=0.02", "-f", "null", "-"],
    ]);
    return [
      for (final match in RegExp(
        "silence_end: ([0-9.]+)",
      ).allMatches("${result.stderr}"))
        (double.parse(match[1]!) * 1000).ms,
    ];
  }
}

String _secondsOf(Duration time) => "${time.inMicroseconds / 1000000}";

void main() {
  setUpAll(loadAppFonts);
  setUp(Playthrough.forgetShared);

  late Directory talk;
  late String studio;

  setUp(() {
    talk = Directory.systemTemp.createTempSync("film_audio");
    Directory("${talk.path}/audio").createSync();
    studio = "${talk.path}/${StudioStore.file}";
  });
  tearDown(() => talk.deleteSync(recursive: true));

  final deck = Deck(
    title: "Launch",
    slides: const [_Launch()],
    designSize: const Size(160, 90),
  );

  /// Films [deck] with the talk's studio file, into [name], and returns
  /// the report's JSON.
  Future<Map<String, Object?>> film(
    WidgetTester tester,
    String name, {
    bool withStudio = true,
    Deck? of,
  }) async {
    final out = "${talk.path}/out_$name";
    final request = DeckRequest.parse([
      ...["film", "launch", "--fps", "$_fps"],
      ...["--output", "${talk.path}/$name"],
    ]).forRun(deck: "launch", out: out, studioFile: withStudio ? studio : null);
    await runDeckRequest(tester, {"launch": of ?? deck}, request);
    return jsonDecode(File("$out/report.json").readAsStringSync())
        as Map<String, Object?>;
  }

  /// Writes the voice on the intro, ending 800 ms in, a tick on every
  /// round of the bounce 100 ms late, a hold on the fall, and [extra]
  /// clips of the tick's sound.
  void voiceAndTicks({
    List<StudioClip> Function(StudioSound tick) extra = _none,
  }) {
    final intro = talk.sound("intro", hertz: 440, length: 600.ms);
    final tick = talk.sound("tick", hertz: 1000, length: 50.ms);
    StudioStore.create(studio)
      ..apply(
        StudioChange([
          for (final clip in [
            StudioClip(
              track: ClipTrack.voice,
              key: "Launch/intro",
              sound: TalkSound(intro),
              offset: 200.ms,
            ),
            StudioClip(
              id: "tick",
              track: ClipTrack.sound,
              key: "Launch/fall/bounce/drop",
              sound: TalkSound(tick),
              offset: 100.ms,
            ),
            ...extra(tick),
          ])
            RowEdit.clip(clip.id, clip),
        ]),
      )
      ..apply(
        StudioChange([
          RowEdit.cell(StudioSetting.hold.on("Launch/fall"), 1500.ms),
        ]),
      )
      ..close();
  }

  testWidgets(
    "a film sounds a fixed chain and an echo for each repeated tick",
    (tester) async {
      voiceAndTicks(
        extra: (tick) => [
          for (final (id, key, offset) in [
            ("start", StudioClip.fixed, 20.ms),
            ("reply", StudioClip.attachedTo("start"), 100.ms),
            ("echo", StudioClip.attachedTo("tick"), 120.ms),
          ])
            StudioClip(
              id: id,
              key: key,
              track: ClipTrack.sound,
              sound: TalkSound(tick),
              offset: offset,
            ),
        ],
      );
      final report = await film(tester, "chain.mp4");
      final events = ((report["audio"]! as Map)["events"]! as List).cast<Map>();
      final hits = events.where((e) => e["clip"] == "tick").toList();
      final echoes = events.where((e) => e["clip"] == "echo").toList();
      expect(
        echoes.map((e) => e["startMs"]),
        hits.map((e) => (e["startMs"]! as int) + 120),
        reason: "every occurrence should have one echo",
      );
      expect(events.take(2).map((e) => e["startMs"]), [
        20,
        120,
      ], reason: "fixed clips and their children should sound once");
      final end = ((report["seconds"]! as num) * 1000).ms;
      final heard = File(
        "${talk.path}/chain.mp4",
      ).onsets.where((at) => end - at > _frame).toList();
      expect(
        heard,
        hasLength(events.length),
        reason: "the encoded soundtrack should contain every linked hit",
      );
      for (final (index, at) in heard.indexed) {
        expect(
          (at - (events[index]["startMs"]! as int).ms).abs(),
          lessThanOrEqualTo(_frame),
          reason:
              "onset $index should agree with Studio within one video frame",
        );
      }
    },
  );

  test("a dense mix keeps every onset at its absolute sample", () async {
    final tick = talk.sound("tick", hertz: 880, length: 50.ms);
    final target = File("${talk.path}/sequence.mkv");
    final video = await Process.run("ffmpeg", [
      "-loglevel",
      "error",
      "-f",
      "lavfi",
      "-i",
      "color=s=16x16:r=1:d=40",
      "-c:v",
      "ffv1",
      target.path,
    ]);
    expect(
      video.exitCode,
      0,
      reason: "A silent master should be available for the test",
    );
    final clip = StudioClip(
      id: "hit",
      track: ClipTrack.sound,
      key: StudioClip.fixed,
      sound: TalkSound(tick),
    );
    final starts = [for (var i = 0; i < 300; i++) (37 + i * 131).ms];
    final cuts = await mixFilm(
      target,
      [
        for (final at in starts.reversed)
          PlacedClip(clip, tick, StudioClip.fixed, at),
      ],
      folders: AudioFolders(talk: talk.path, library: talk.path),
      length: 40.seconds,
    );
    expect(cuts, isEmpty, reason: "All 300 hits fit in the master");
    final found = target.onsets.where((at) => at < 39900.ms).toList();
    expect(
      found,
      hasLength(starts.length),
      reason: "Every separated hit should be audible",
    );
    for (final (i, start) in starts.indexed) {
      expect(
        (found[i] - start).abs(),
        lessThanOrEqualTo(1.ms),
        reason: "The attack of hit $i should stay on its original clock",
      );
    }
  });

  test("a film mixes its beds as they were played", () async {
    final fire = talk.sound("fire", hertz: 300, length: 1.seconds);
    final calm = talk.sound("calm", hertz: 700, length: 8.seconds);
    final song = talk.sound("song", hertz: 1500, length: 8.seconds);
    final target = File("${talk.path}/beds.mkv");
    final video = await Process.run("ffmpeg", [
      ...["-loglevel", "error", "-f", "lavfi", "-i", "color=s=16x16:r=1:d=6"],
      ...["-c:v", "ffv1", target.path],
    ]);
    expect(
      video.exitCode,
      0,
      reason: "A silent master should be available for the test",
    );
    BedSelection playing(StudioSound sound) => BedSelection(
      sound.name,
      BedProgram.loop(BedSource(sound, gain: -12)),
      fade: 1.seconds,
    );
    final ambience = BedLane("ambience")
      ..select(playing(fire), at: Duration.zero);
    final music = BedLane("music")
      ..select(playing(calm), at: Duration.zero)
      ..select(playing(song), at: 4000.ms)
      ..select(playing(calm), at: 4400.ms);
    await mixFilm(
      target,
      const [],
      folders: AudioFolders(talk: talk.path, library: talk.path),
      length: 6.seconds,
      beds: [ambience, music].mixFrom(2.seconds, until: 8.seconds),
    );

    double near(double hertz, Duration at) =>
        target.loudnessNear(hertz.round(), from: at - 50.ms, to: at + 50.ms);
    for (final at in [500.ms, 2300.ms, 5500.ms]) {
      expect(
        near(300, at) - near(300, 1.seconds),
        closeTo(0, .6),
        reason: "the fire should burn on at $at",
      );
    }
    final full = near(700, 1.seconds);
    for (final at in [2200.ms, 2350.ms, 2700.ms, 3100.ms]) {
      final level = music
          .partsIn(at + 2.seconds, at + 2.seconds + 1.ms)
          .firstWhere((part) => part.source.sound == calm)
          .levelAt(at + 2.seconds);
      expect(
        near(700, at) - full,
        closeTo(20 * log(level) / ln10, .8),
        reason: "the calm piece should be at $level of its volume at $at",
      );
    }
    expect(
      near(1500, 5.seconds),
      closeTo(near(1500, 1.seconds), 1),
      reason: "the song should be as absent as before it was asked for",
    );
  });

  test(
    "a film fades a clip as the studio does, from inside a fade too",
    () async {
      final tone = talk.sound("tone", hertz: 440, length: 4.seconds);
      final target = File("${talk.path}/fades.mkv");
      final video = await Process.run("ffmpeg", [
        ...["-loglevel", "error", "-f", "lavfi", "-i", "color=s=16x16:r=1:d=4"],
        ...["-c:v", "ffv1", target.path],
      ]);
      expect(
        video.exitCode,
        0,
        reason: "A silent master should be available for the test",
      );
      final clip = StudioClip(
        id: "tone",
        track: ClipTrack.music,
        key: StudioClip.fixed,
        sound: TalkSound(tone),
        fadeIn: 2.seconds,
        fadeOut: 1.seconds,
      );
      final placed = PlacedClip(clip, tone, StudioClip.fixed, -1.seconds);
      await mixFilm(
        target,
        [placed],
        folders: AudioFolders(talk: talk.path, library: talk.path),
        length: 4.seconds,
      );

      double near(Duration at) =>
          target.loudnessNear(440, from: at - 50.ms, to: at + 50.ms);
      final full = near(1500.ms);
      for (final at in [250.ms, 500.ms, 2500.ms, 2750.ms]) {
        final share = placed.levelAt(at + 1.seconds);
        expect(
          near(at) - full,
          closeTo(20 * log(share) / ln10, 0.6),
          reason: "at $at the clip should play at $share of its volume",
        );
      }
      expect(
        near(3500.ms),
        lessThan(full - 60),
        reason: "the clip should be silent once it faded out",
      );
    },
  );

  test(
    "music another piece takes over while it fades out keeps fading",
    () async {
      final tone = talk.sound("tone", hertz: 440, length: 4.seconds);
      final target = File("${talk.path}/over.mkv");
      final video = await Process.run("ffmpeg", [
        ...["-loglevel", "error", "-f", "lavfi", "-i", "color=s=16x16:r=1:d=4"],
        ...["-c:v", "ffv1", target.path],
      ]);
      expect(video.exitCode, 0, reason: "the test needs a silent film");
      final placed = PlacedClip(
        StudioClip(
          id: "tone",
          track: ClipTrack.music,
          key: StudioClip.fixed,
          sound: TalkSound(tone),
          fadeOut: 2.seconds,
          handover: 2.seconds,
        ),
        tone,
        StudioClip.fixed,
        Duration.zero,
        until: 3.seconds,
      );
      await mixFilm(
        target,
        [placed],
        folders: AudioFolders(talk: talk.path, library: talk.path),
        length: 4.seconds,
      );

      double near(Duration at) =>
          target.loudnessNear(440, from: at - 50.ms, to: at + 50.ms);
      final full = near(1.seconds);
      for (final at in [2500.ms, 2900.ms, 3100.ms, 3500.ms]) {
        expect(
          near(at) - full,
          closeTo(20 * log(placed.levelAt(at)) / ln10, 0.6),
          reason: "at $at the film should be as loud as the studio plays it",
        );
      }
    },
  );

  testWidgets("deck film collects sound events with key time and loop round", (
    tester,
  ) async {
    voiceAndTicks();

    final report = await film(tester, "events.mp4");

    final events = ((report["audio"]! as Map)["events"]! as List)
        .cast<Map<String, Object?>>();
    expect(
      events.first,
      allOf(
        containsPair("clip", "Launch/intro"),
        containsPair("key", "Launch/intro"),
        containsPair("track", "voice"),
        containsPair("atMs", 0),
        containsPair("startMs", 200),
      ),
      reason: "the voice should start with its stage, 200 ms later",
    );
    final ticks = events.where((event) => event["clip"] == "tick").toList();
    expect(
      ticks.first,
      allOf(
        containsPair("key", "Launch/fall/bounce#1/drop"),
        containsPair("round", 1),
      ),
      reason: "each event should name its key with the loop's round",
    );
    expect(
      (ticks.first["atMs"]! as int) - 800,
      inInclusiveRange(0, _frame.inMilliseconds),
      reason: "the fall should start once the voice ended, 800 ms in",
    );
  });

  testWidgets("a talk that waits for its world films on time at $_fps fps", (
    tester,
  ) async {
    final tick = talk.sound("tick", hertz: 1000, length: 20.ms);
    StudioStore.create(studio)
      ..apply(
        StudioChange([
          RowEdit.clip(
            "tick",
            StudioClip(
              id: "tick",
              track: ClipTrack.sound,
              key: "Relay/hops/hop/hop",
              sound: TalkSound(tick),
            ),
          ),
        ]),
      )
      ..close();
    final report = await film(
      tester,
      "relay.mp4",
      of: Deck(
        title: "Relay",
        slides: const [_Relay()],
        designSize: const Size(160, 90),
      ),
    );
    expect(
      (report["audio"]! as Map)["events"],
      hasLength(12),
      reason:
          "the film should play every hop where the timeline has it, and "
          "fails when one is late",
    );
  });

  testWidgets("every loop round of a beat plays its sound", (tester) async {
    voiceAndTicks();

    final report = await film(tester, "rounds.mp4");

    final ticks = [
      for (final event
          in ((report["audio"]! as Map)["events"]! as List)
              .cast<Map<String, Object?>>())
        if (event["clip"] == "tick") event,
    ];
    expect(
      [for (final tick in ticks) tick["round"]],
      [1, 2, 3, 4, 5],
      reason: "a 1.5 s hold of a 300 ms loop should play five rounds",
    );
    for (final (index, tick) in ticks.indexed) {
      expect(
        (tick["startMs"]! as int) - (tick["atMs"]! as int),
        100,
        reason: "the nudge should move round ${index + 1} along",
      );
    }
    expect(
      [
        for (var round = 1; round < ticks.length; round++)
          (ticks[round]["atMs"]! as int) - (ticks[round - 1]["atMs"]! as int),
      ],
      [300, 300, 300, 300],
      reason: "each round, round 2 too, should start one beat after the last",
    );
  });

  testWidgets("film mixes voice and sounds with onsets within one frame", (
    tester,
  ) async {
    voiceAndTicks();

    final report = await film(tester, "mixed.mp4");

    final mp4 = File("${talk.path}/mixed.mp4");
    expect(
      mp4.streams,
      containsAll(["video", "audio"]),
      reason: "the film should carry the mixed audio next to its video",
    );
    final audio = report["audio"]! as Map;
    final expected = [
      for (final event in (audio["events"]! as List).cast<Map>())
        (event["startMs"]! as int).ms,
    ];
    final end = ((report["seconds"]! as num) * 1000).ms;
    final heard = [
      for (final onset in mp4.onsets)
        if (end - onset > _frame) onset,
    ];
    expect(
      heard.length,
      expected.length,
      reason: "every clip placed should be heard once: $heard vs $expected",
    );
    for (final (index, onset) in heard.indexed) {
      expect(
        (onset - expected[index]).abs(),
        lessThanOrEqualTo(_frame),
        reason: "clip ${index + 1} should start within one frame of its time",
      );
    }
    expect(
      audio["cut"],
      isEmpty,
      reason: "no clip runs past the end of this film",
    );
  });

  testWidgets("film mixes a short tone wav that ffmpeg 9 guesses as mpegts", (
    tester,
  ) async {
    final misread = talk.sound(
      "misread",
      hertz: 2000,
      length: 60.ms,
      volume: 0.5,
    );
    StudioStore.create(studio)
      ..apply(
        StudioChange([
          RowEdit.clip(
            "misread",
            StudioClip(
              id: "misread",
              track: ClipTrack.sound,
              key: "Launch/intro",
              sound: TalkSound(misread),
              offset: 200.ms,
            ),
          ),
        ]),
      )
      ..close();

    await film(tester, "misread.mp4");

    final mp4 = File("${talk.path}/misread.mp4");
    expect(
      mp4.streams,
      containsAll(["video", "audio"]),
      reason:
          "the film should mix the wav read as a wav, never by ffmpeg's "
          "guess, which ffmpeg 9.0.2 takes for mpegts on this tone",
    );
    expect(
      mp4.loudnessNear(2000, from: 200.ms, to: 260.ms),
      greaterThan(-40),
      reason: "the tone should be heard where its clip starts",
    );
  });

  testWidgets("film plays a stretched WAV of a compressed kind", (
    tester,
  ) async {
    final slow = talk.sound(
      "slow",
      hertz: 2000,
      length: 200.ms,
      volume: 0.5,
      codec: "pcm_mulaw",
    );
    StudioStore.create(studio)
      ..apply(
        StudioChange([
          RowEdit.clip(
            "slow",
            StudioClip(
              id: "slow",
              track: ClipTrack.sound,
              key: "Launch/intro",
              sound: TalkSound(slow),
              offset: 200.ms,
              fit: ClipFit.stretch,
              length: 400.ms,
            ),
          ),
        ]),
      )
      ..close();

    await film(tester, "slow.mp4");

    expect(
      File(
        "${talk.path}/slow.mp4",
      ).loudnessNear(2000, from: 450.ms, to: 550.ms),
      greaterThan(-40),
      reason: "the tone should still be heard past its own 200 ms",
    );
  });

  testWidgets("a film whose sound fails leaves the last good one", (
    tester,
  ) async {
    voiceAndTicks();
    final good = File("${talk.path}/talk.mp4")
      ..writeAsStringSync("the last good film");
    for (final sound in Directory("${talk.path}/audio").listSync()) {
      File(sound.path).writeAsStringSync("not a sound");
    }
    final before = talk.listSync().map((entry) => entry.path).toSet();

    Object? failure;
    try {
      await film(tester, "talk.mp4");
    } on StateError catch (error) {
      failure = error;
    }
    expect(
      "$failure",
      contains("ffmpeg could not mix the film"),
      reason: "A film without its sound is no film",
    );
    expect(
      good.readAsStringSync(),
      "the last good film",
      reason: "The film that was there should stay until a whole one is done",
    );
    expect(
      talk
          .listSync()
          .map((entry) => entry.path)
          .where((path) => !path.endsWith("out_talk.mp4"))
          .toSet(),
      before,
      reason: "Nothing of the failed film should be left next to it",
    );
  });

  testWidgets("film without clips stays silent and unchanged", (tester) async {
    final plain = await film(tester, "plain.mp4", withStudio: false);
    StudioStore.create(studio).close();
    final empty = await film(tester, "empty.mp4");

    expect(File("${talk.path}/plain.mp4").streams, [
      "video",
    ], reason: "a film without clips should carry no audio");
    expect(
      plain.containsKey("audio"),
      isFalse,
      reason: "a film without clips should report no audio",
    );
    expect(
      File("${talk.path}/empty.mp4").readAsBytesSync(),
      File("${talk.path}/plain.mp4").readAsBytesSync(),
      reason: "a studio file without clips should film the same bytes",
    );
    expect(
      empty.keys.toSet(),
      plain.keys.toSet(),
      reason: "a studio file without clips should report the same things",
    );
  });

  testWidgets("the film names a clip wholly before it as never heard", (
    tester,
  ) async {
    voiceAndTicks(
      extra: (tick) => [
        StudioClip(
          id: "early",
          track: ClipTrack.sound,
          key: "Launch/intro",
          sound: TalkSound(tick),
          offset: -1.seconds,
        ),
      ],
    );

    final report = await film(tester, "early.mp4");

    final cuts = ((report["audio"]! as Map)["cut"]! as List).cast<Map>();
    expect(
      cuts.where((cut) => cut["clip"] == "early"),
      [
        {"clip": "early", "key": "Launch/intro", "cutMs": 50, "where": "all"},
      ],
      reason:
          "a clip that ends a second before the film should be reported as "
          "never heard, all of it cut",
    );
  });

  group("the film checks its clips against the cues it saw", () {
    final tick = StudioSound(
      hash: "b" * 64,
      name: "tick",
      format: "wav",
      length: 50.ms,
    );
    final clip = StudioClip(
      id: "tick",
      track: ClipTrack.sound,
      key: "Launch/intro",
      sound: TalkSound(tick),
    );
    StudioCue cue(Duration at) =>
        (key: "Launch/intro", kind: StudioKind.stage, at: at);

    test(
      "a partial film keeps fixed audio and descendants crossing its start",
      () {
        final absolute = clip.copyWith(key: StudioClip.fixed, offset: 980.ms);
        final echo = clip.copyWith(
          id: "echo",
          key: StudioClip.attachedTo("tick"),
          offset: 200.ms,
        );
        final rows = [absolute, echo];
        final mixed = filmedClips(
          placeClips([], rows),
          start: 1.seconds,
          length: 1.seconds,
        );
        expect(mixed.map((p) => p.start), [
          -20.ms,
          180.ms,
        ], reason: "only the film origin shifts the chain");
        expect(
          () => checkFilmCues(
            mixed,
            [],
            rows,
            start: 1.seconds,
            length: 1.seconds,
            tolerance: _frame,
          ),
          returnsNormally,
          reason: "the independent cue check uses the same absolute origin",
        );
      },
    );

    test("clips within a frame of the cues pass", () {
      expect(
        () => checkFilmCues(
          [PlacedClip(clip, tick, "Launch/intro", 1.seconds)],
          [cue(1.seconds + 20.ms)],
          [clip],
          length: 5.seconds,
          tolerance: _frame,
        ),
        returnsNormally,
        reason: "a clip 20 ms from its cue is within a frame at 30 fps",
      );
    });

    test("a clip further than a frame from its cue fails the film", () {
      expect(
        () => checkFilmCues(
          [PlacedClip(clip, tick, "Launch/intro", 1.seconds)],
          [cue(1.seconds + 100.ms)],
          [clip],
          length: 5.seconds,
          tolerance: _frame,
        ),
        throwsStateError,
        reason: "the film should fail when the timeline and the deck disagree",
      );
    });

    test("a clip the film never cued fails the film", () {
      expect(
        () => checkFilmCues(
          [PlacedClip(clip, tick, "Launch/intro", 1.seconds)],
          const [],
          [clip],
          length: 5.seconds,
          tolerance: _frame,
        ),
        throwsStateError,
        reason: "a clip only the timeline places should fail the film",
      );
    });

    test("the film check compares the picked sound", () {
      final pop = StudioSound(
        hash: "d" * 64,
        name: "pop_a",
        format: "wav",
        length: 50.ms,
        loudness: -18,
        peak: -10,
      );
      final other = StudioSound(
        hash: "e" * 64,
        name: "pop_b",
        format: "wav",
        length: 50.ms,
        loudness: -18,
        peak: -10,
      );
      final library = SoundLibrary(
        {pop.hash: pop},
        {
          "pop": [pop.hash],
        },
      );
      const kinds = {"Launch/intro": SoundKind("pop")};
      final pick = StudioClip(
        track: ClipTrack.pick,
        key: "Launch/intro",
        sound: const AutoSound(),
      );
      void check(StudioSound mixed) => checkFilmCues(
        [
          PlacedClip(
            pick,
            mixed,
            "Launch/intro",
            1.seconds,
            kind: kinds.values.single,
          ),
        ],
        [cue(1.seconds)],
        const [],
        kinds: kinds,
        library: library,
        length: 5.seconds,
        tolerance: _frame,
      );
      expect(
        () => check(pop),
        returnsNormally,
        reason: "a film mixing the pick the cue places should pass",
      );
      expect(
        () => check(other),
        throwsStateError,
        reason: "a film mixing another sound on the pick's cue should fail",
      );
    });
  });

  testWidgets("one clip placement shared by timeline and film", (tester) async {
    voiceAndTicks(
      extra: (tick) => [
        StudioClip(
          id: "late",
          track: ClipTrack.sound,
          key: "Launch/fall/bounce#2/drop",
          sound: TalkSound(tick),
          offset: -40.ms,
        ),
      ],
    );
    final filmed = await film(tester, "shared.mp4");
    final out = "${talk.path}/out_timeline";
    final request = DeckRequest.parse([
      "timeline",
      "launch",
    ]).forRun(deck: "launch", out: out, studioFile: studio);
    await runDeckRequest(tester, {"launch": deck}, request);
    final timeline =
        jsonDecode(File("$out/report.json").readAsStringSync())
            as Map<String, Object?>;

    final length = ((filmed["seconds"]! as num) * 1000).round();
    final clips = [
      for (final slide in (timeline["slides"]! as List).cast<Map>())
        for (final stage in (slide["stages"]! as List).cast<Map>()) ...[
          ...(stage["clips"]! as List).cast<Map>(),
          for (final beat in (stage["beats"]! as List).cast<Map>())
            ...(beat["clips"]! as List).cast<Map>(),
        ],
    ];
    final placed = [
      for (final clip in clips)
        if ((clip["atMs"]! as int) < length)
          (clip["clip"], clip["key"], clip["startMs"]),
    ]..sort((a, b) => (a.$3! as int).compareTo(b.$3! as int));
    final heard = [
      for (final event
          in ((filmed["audio"]! as Map)["events"]! as List).cast<Map>())
        (event["clip"], event["key"], event["startMs"]),
    ];

    expect(
      heard,
      placed,
      reason:
          "the film should place every clip where the timeline shows it, "
          "loop rounds too, up to the end of the film",
    );
  });

  testWidgets("deck timeline paces stages as the film does", (tester) async {
    final filmed = await film(tester, "paced.mp4", withStudio: false);
    final out = "${talk.path}/out_paced";
    final request = DeckRequest.parse([
      "timeline",
      "launch",
    ]).forRun(deck: "launch", out: out);
    await runDeckRequest(tester, {"launch": deck}, request);
    final timeline =
        jsonDecode(File("$out/report.json").readAsStringSync())
            as Map<String, Object?>;

    final shown = {
      for (final slide in (timeline["slides"]! as List).cast<Map>())
        for (final stage in (slide["stages"]! as List).cast<Map>())
          (slide["slide"], stage["stage"]): stage["startMs"]! as int,
    };
    final steps = (filmed["steps"]! as List).cast<Map>();
    expect(
      steps,
      hasLength(shown.length),
      reason: "the film should show every stage the timeline lists",
    );
    for (final step in steps) {
      final at = ((step["seconds"]! as num) * 1000).round();
      final start = shown[(step["slide"], step["stage"])]!;
      expect(
        (at - start).abs(),
        lessThanOrEqualTo(_frame.inMilliseconds + 1),
        reason:
            "stage ${step["stage"]} without a hold should start at ${at}ms "
            "as the film starts it, not at ${start}ms",
      );
    }
  });

  testWidgets("music starts once and plays on until the next takes over", (
    tester,
  ) async {
    final bed = talk.sound("bed", hertz: 440, length: 8.seconds);
    final theme = talk.sound("theme", hertz: 880, length: 8.seconds);
    StudioStore.create(studio)
      ..apply(
        StudioChange([
          for (final clip in [
            StudioClip(
              id: "bed",
              track: ClipTrack.music,
              key: "Launch/intro",
              sound: TalkSound(bed),
            ),
            StudioClip(
              id: "theme",
              track: ClipTrack.music,
              key: "Launch/fall/bounce/drop",
              sound: TalkSound(theme),
              gain: -6,
            ),
          ])
            RowEdit.clip(clip.id, clip),
        ]),
      )
      ..apply(
        StudioChange([
          RowEdit.cell(StudioSetting.hold.on("Launch/fall"), 1500.ms),
        ]),
      )
      ..close();

    final report = await film(tester, "music.mp4");

    final events = ((report["audio"]! as Map)["events"]! as List)
        .cast<Map<String, Object?>>();
    expect(
      [for (final event in events) (event["clip"], event["key"])],
      [("bed", "Launch/intro"), ("theme", "Launch/fall/bounce#1/drop")],
      reason:
          "each piece should start once, the theme on the first round of "
          "its loop only",
    );
    final (first, next) = (events.first, events.last);
    final handover = (next["startMs"]! as int).ms;
    expect(
      (first["fadeAtMs"], first["playsMs"]),
      (handover.inMilliseconds, (handover + 300.ms).inMilliseconds),
      reason: "the bed should play across the stage and fade out at the theme",
    );
    expect(
      next.containsKey("fadeAtMs"),
      isFalse,
      reason: "the last piece should play on to the end of the film",
    );

    final mp4 = File("${talk.path}/music.mp4");
    final end = ((report["seconds"]! as num) * 1000).ms;
    final faded = handover + 300.ms + 100.ms;
    final bedBefore = mp4.loudnessNear(440, from: 50.ms, to: handover);
    final bedAfter = mp4.loudnessNear(440, from: faded, to: end);
    final themeBefore = mp4.loudnessNear(880, from: 50.ms, to: handover);
    final themeAfter = mp4.loudnessNear(880, from: faded, to: end);
    expect(
      bedBefore - bedAfter,
      greaterThan(20),
      reason:
          "the bed should be heard until the theme and gone after its fade: "
          "$bedBefore dB before, $bedAfter dB after",
    );
    expect(
      themeAfter - themeBefore,
      greaterThan(20),
      reason:
          "the theme should be heard from its start on, not before: "
          "$themeBefore dB before, $themeAfter dB after",
    );
    expect(
      bedBefore - themeAfter,
      closeTo(6, 1.5),
      reason: "the theme should be mixed at its gain, 6 dB under the bed",
    );
  });
}
