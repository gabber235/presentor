import "dart:async";

import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/live_sound_output.dart";
import "package:presentor_launcher/src/studio/studio_audio_lane.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_screen.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio/talk_code.dart";

import "studio_fakes.dart";

final _height = Signal.constant(0.0, debugLabel: "height");

final _fire = SoundBed.loop(const SoundTrack("fire"));
final _carol = SoundBed.loop(const SoundTrack("carol"));

class _Evening extends Slide {
  const _Evening();

  @override
  String get id => "Evening";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("arrive", (ref) sync* {
      ref.set(SoundLane.ambience, _fire);
      yield ref.beat("move", 1.seconds, (time) => _height(1, time));
    });
    yield ref.stage("sing", (ref) sync* {
      ref.set(SoundLane.music, _carol);
      yield ref.beat("move", 1.seconds, (time) => _height(0, time));
    });
    yield ref.stage("hush", (ref) sync* {
      ref.set(SoundLane.music, null);
      yield ref.beat("move", 1.seconds, (time) => _height(1, time));
    });
  }
}

StudioSound _sound(String name) => StudioSound(
  hash: name.codeUnits
      .map((unit) => unit.toRadixString(16))
      .join()
      .padRight(64, "0"),
  name: name,
  format: "wav",
  length: 1.minutes,
);

class _File implements StudioFile {
  final _events = StreamController<StudioFileEvent>.broadcast(sync: true);

  @override
  StudioRows rows = StudioRows.of(_layer());

  static StudioLayer _layer({Duration? arrive}) => StudioLayer(
    Overrides({
      StudioSetting.hold.on("Evening/arrive"): arrive ?? 4.seconds,
      StudioSetting.hold.on("Evening/sing"): 4.seconds,
      StudioSetting.hold.on("Evening/hush"): 4.seconds,
    }),
    [
      StudioClip(
        id: "score",
        key: "Evening/arrive",
        track: ClipTrack.music,
        sound: TalkSound(_sound("score")),
      ),
      StudioClip(
        key: "Evening/sing",
        track: ClipTrack.voice,
        offset: 2.seconds,
        sound: TalkSound(_sound("words")),
        cutOut: 1.seconds,
      ),
    ],
  );

  /// Has the first stage last [arrive], as another process writes it.
  void change({required Duration arrive}) =>
      _events.add(StudioFileRead(StudioRows.of(_layer(arrive: arrive))));

  @override
  AudioFolders get folders => const AudioFolders(talk: "", library: "");

  @override
  SoundLibrary get library => SoundLibrary({
    for (final name in ["fire", "carol"]) _sound(name).hash: _sound(name),
  }, const {});

  @override
  Stream<StudioFileEvent> get events => _events.stream;

  @override
  StudioFileBroken? get broken => null;

  @override
  Future<void> close() => _events.close();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Audio that remembers what it was asked to play, without the files of
/// [absent].
class _Audio extends RecordingStudioAudio implements LiveSoundOutput {
  final absent = <String>{};

  @override
  bool has(PlacedClip clip) => !absent.contains(clip.sound.name);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  /// What sounds as the last mix starts, with where in it and how loud.
  Map<String, (Duration, double)> get heard => {
    for (final mix in played.last)
      if (mix.delay == Duration.zero)
        mix.placed.sound.name: (
          mix.seek,
          double.parse(mix.startsAt.toStringAsFixed(2)),
        ),
  };

  /// When every sound of the last mix starts.
  List<(String, Duration)> get starts => [
    for (final mix in played.last) (mix.placed.sound.name, mix.delay),
  ];
}

class _Code implements TalkCode {
  @override
  Future<CodeLine?> lineNaming(String name) async =>
      name == "carol" ? const CodeLine("lib/evening.dart", 7) : null;

  @override
  Future<bool> open(CodeLine line) async => false;
}

void main() {
  late _File file;
  late _Audio audio;
  late StudioController studio;

  void open({TalkCode? code}) {
    file = _File();
    audio = _Audio();
    studio = StudioController(
      deck: const Deck(title: "Evening", slides: [_Evening()]),
      session: StudioSession(
        file: file,
        audio: audio,
        recorder: const SilentRecorder(),
        code: code,
      ),
    );
    addTearDown(studio.dispose);
  }

  setUp(Playthrough.forgetShared);

  testWidgets("playing the timeline plays the beds in their place", (
    tester,
  ) async {
    open();
    studio.togglePlay();
    await tester.pump();
    expect(audio.starts, [
      ("score", Duration.zero),
      ("score", 8.seconds),
      ("words", 6.seconds),
      ("carol", 4.seconds),
      ("fire", Duration.zero),
    ], reason: "the bed should stand in for the score, which comes back after");
    expect(
      audio.played.last.first.fades.last.after,
      4.seconds,
      reason: "the score should fade as the bed takes over",
    );
    final carol = audio.played.last.singleWhere(
      (mix) => mix.placed.sound.name == "carol",
    );
    expect(
      [carol.levelAt(1500.ms), carol.levelAt(2500.ms), carol.levelAt(3900.ms)],
      [1, .25, 1],
      reason: "the bed should make room for the voice and come back",
    );
  });

  testWidgets("a seek while playing goes on inside the beds", (tester) async {
    open();
    studio
      ..togglePlay()
      ..seek(6500.ms);
    await tester.pump();
    expect(audio.heard, {
      "words": (500.ms, 1.0),
      "carol": (2500.ms, .25),
      "fire": (6500.ms, 1.0),
    }, reason: "each bed should be where playing up to there would have it");

    studio.seek(10.seconds);
    await tester.pump();
    expect(audio.heard, {
      "score": (2.seconds, 1.0),
      "fire": (10.seconds, 1.0),
    }, reason: "the score should be back since the lane fell silent");

    studio.seek(2.seconds);
    await tester.pump();
    expect(audio.heard, {
      "score": (2.seconds, 1.0),
      "fire": (2.seconds, 1.0),
    }, reason: "a seek back should hear what was there before");
  });

  testWidgets("a scrub sounds the beds under the playhead", (tester) async {
    open();
    studio.seek(5500.ms);
    await tester.pump();
    expect(
      [for (final mix in audio.played.last) mix.placed.sound.name],
      ["carol", "fire"],
      reason: "only what sounds there should be heard",
    );
    expect(
      audio.played.last.every((mix) => mix.plays == ClipMix.scrubLength),
      isTrue,
      reason: "a scrub should be short",
    );
  });

  testWidgets("the monitors choose the beds with their clips", (tester) async {
    open();
    studio
      ..seek(6500.ms)
      ..togglePlay()
      ..toggleMonitor(StudioAudioLane.voice);
    await tester.pump();
    expect(audio.heard, {
      "carol": (2500.ms, 1.0),
      "fire": (6500.ms, 1.0),
    }, reason: "a voice that is not heard should not turn the music down");

    studio.toggleMonitor(StudioAudioLane.sounds, solo: true);
    await tester.pump();
    expect(audio.heard.keys, [
      "fire",
    ], reason: "ambience should be heard with the sounds");
  });

  testWidgets("a changed hold moves the beds with the talk", (tester) async {
    open();
    studio
      ..seek(3.seconds)
      ..togglePlay();
    await tester.pump();
    file.change(arrive: 2.seconds);
    for (var frame = 0; frame < 50; frame++) {
      await tester.pump();
    }
    await tester.pump(500.ms);
    await tester.pump(500.ms);
    expect(audio.heard["carol"], (
      1.seconds,
      1.0,
    ), reason: "the carol should now have started a second before");
    await tester.pump(StudioController.toastTime);
  });

  testWidgets("a missing track is told once and holds its lane", (
    tester,
  ) async {
    open();
    audio.absent.add("carol");
    studio
      ..seek(5500.ms)
      ..togglePlay();
    await tester.pump();
    expect(
      studio.toast,
      contains("carol"),
      reason: "the presenter should learn which sound lacks",
    );
    expect(audio.heard.keys, [
      "fire",
    ], reason: "the rest should play, without the score under the bed");

    await tester.pump(StudioController.toastTime);
    studio.seek(5600.ms);
    await tester.pump();
    expect(studio.toast, isNull, reason: "it should be told once");

    audio.absent.clear();
    studio.seek(5700.ms);
    await tester.pump();
    expect(
      audio.heard.keys,
      contains("carol"),
      reason: "the track should play once its file is there",
    );
  });

  test("the timeline lists what the code plays, until it stops", () {
    open();
    expect(
      [
        for (final sound in studio.codeSounds)
          (sound.lane, sound.name, sound.start, sound.end, sound.isSilent),
      ],
      [
        (SoundLane.music, "Carol", 4.seconds, 8.seconds, false),
        (SoundLane.ambience, "Fire", Duration.zero, 12.seconds, false),
      ],
      reason: "each lane should show its sound from when it takes it",
    );
  });

  test("a sound of the code whose file is gone says so", () {
    open();
    audio.absent.add("carol");
    expect(
      [for (final sound in studio.codeSounds) (sound.name, sound.isSilent)],
      [("Carol", true), ("Fire", false)],
      reason: "the strip should stay, as a sound that cannot play",
    );
  });

  testWidgets("a strip shows what the code plays and leads to its line", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == "Clipboard.setData") {
          copied = (call.arguments as Map)["text"] as String;
        }
        return null;
      });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    open(code: _Code());
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: StudioScreen(controller: studio, onClose: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("code:music:0")));
    await tester.pumpAndSettle();
    expect(
      studio.selectedCodeSound?.name,
      "Carol",
      reason: "a click on the strip should select its sound",
    );
    await tester.tap(find.text("Open evening.dart, line 7"));
    await tester.pumpAndSettle();
    expect(
      copied,
      "lib/evening.dart:7",
      reason: "without an app for it the place should be copied",
    );
    expect(
      studio.toast,
      contains("lib/evening.dart:7"),
      reason: "the presenter should read what was copied",
    );
    await tester.pump(StudioController.toastTime);
  });
}
