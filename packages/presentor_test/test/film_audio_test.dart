import "dart:convert";
import "dart:io";

import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_cli/presentor_cli.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_test/presentor_test.dart";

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
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("intro", (ref) sync* {
      yield* ref.beat("rise", 400.ms, (time) => _height(1.0, time));
    });
    yield* ref.stage("fall", (ref) sync* {
      yield ref.loopScript("bounce", (ref) sync* {
        yield* ref.beat("drop", 300.ms, (time) => _height(0.0, time));
      });
    });
  }
}

List<StudioClip> _none(StudioSound tick) => const [];

const _fps = 30;
final _frame = (1000 / _fps).ms;

/// The tones a test films with, made by ffmpeg into this folder.
extension on Directory {
  /// A sine tone of [hertz] that lasts [length], as a wav file [name].
  File tone(String name, {required int hertz, required Duration length}) {
    final file = File("$path/$name");
    final result = Process.runSync("ffmpeg", [
      ...["-y", "-loglevel", "error", "-f", "lavfi"],
      "-i",
      "sine=frequency=$hertz:sample_rate=48000:"
          "duration=${length.inMicroseconds / 1000000}",
      file.path,
    ]);
    if (result.exitCode != 0) throw StateError("ffmpeg: ${result.stderr}");
    return file;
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
  }) async {
    final out = "${talk.path}/out_$name";
    final request = DeckRequest.parse([
      ...["film", "launch", "--fps", "$_fps"],
      ...["--output", "${talk.path}/$name"],
    ]).forRun(deck: "launch", out: out, studioFile: withStudio ? studio : null);
    await runDeckRequest(tester, {"launch": deck}, request);
    return jsonDecode(File("$out/report.json").readAsStringSync())
        as Map<String, Object?>;
  }

  /// Writes the voice on the intro, ending 800 ms in, a tick on every
  /// round of the bounce 100 ms late, a hold on the fall, and [extra]
  /// clips of the tick's sound.
  void voiceAndTicks({
    List<StudioClip> Function(StudioSound tick) extra = _none,
  }) {
    Directory("${talk.path}/audio")
      ..tone("intro.wav", hertz: 440, length: 600.ms)
      ..tone("tick.wav", hertz: 1000, length: 50.ms);
    final intro = StudioSound(file: "audio/intro.wav", length: 600.ms);
    final tick = StudioSound(file: "audio/tick.wav", length: 50.ms);
    StudioStore.create(studio)
      ..putClips(
        [
          StudioClip(
            track: ClipTrack.voice,
            key: "Launch/intro",
            sound: intro,
            offset: 200.ms,
          ),
          StudioClip(
            id: "tick",
            track: ClipTrack.sound,
            key: "Launch/fall/bounce/drop",
            sound: tick,
            offset: 100.ms,
          ),
          ...extra(tick),
        ],
        sounds: [intro, tick],
      )
      ..write({StudioSetting.hold.on("Launch/fall"): 1500.ms})
      ..close();
  }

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

  testWidgets("one clip placement shared by timeline and film", (tester) async {
    voiceAndTicks(
      extra: (tick) => [
        StudioClip(
          id: "late",
          track: ClipTrack.sound,
          key: "Launch/fall/bounce#2/drop",
          sound: tick,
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

  testWidgets("music left out said in the film report", (tester) async {
    voiceAndTicks(
      extra: (tick) => [
        StudioClip(
          id: "bed",
          track: ClipTrack.music,
          key: "Launch/intro",
          sound: tick,
        ),
      ],
    );

    final report = await film(tester, "music.mp4");

    expect(
      [for (final clip in report["leftOut"]! as List) (clip as Map)["clip"]],
      ["bed"],
      reason: "the report should list the music a film does not mix",
    );
    expect(
      File("${talk.path}/out_music.mp4/report.txt").readAsStringSync(),
      contains("left out: 1 music clips (bed)"),
      reason: "the text report should say the music was left out",
    );
    expect(
      [
        for (final event in ((report["audio"]! as Map)["events"]! as List))
          (event as Map)["clip"],
      ],
      isNot(contains("bed")),
      reason: "the music should not be mixed",
    );
  });
}
