import "dart:async";

import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/recording_output.dart";
import "package:presentor_launcher/src/studio/live_beds.dart";
import "package:presentor_launcher/src/studio/live_sound_player.dart";

final _intensity = Signal.constant(0.0, debugLabel: "intensity");
final _height = Signal.constant(0.0, debugLabel: "height");

final _fire = SoundBed.loop(const SoundTrack("fire"));
final _carols = SoundBed.shuffle(const [
  SoundTrack("one"),
  SoundTrack("two"),
  SoundTrack("three"),
], seed: 7);
final _quiz = SoundBed.stems([
  const SoundTrack("calm"),
  SoundTrack("tense", level: _intensity),
]);
final _song = SoundBed.once(const SoundTrack("song"));

/// A fire that burns under carols, a quiz whose stems follow its intensity,
/// a song, and silence.
class _Evening extends Slide {
  const _Evening();

  @override
  String get id => "Evening";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("arrive", (ref) sync* {
      ref
        ..set(SoundLane.ambience, _fire)
        ..set(SoundLane.music, _carols);
      yield ref.beat("move", 200.ms, (time) => _height(1, time));
    });
    yield ref.stage("quiz", (ref) sync* {
      ref.set(SoundLane.music, _quiz);
      yield ref.beat("move", 200.ms, (time) => _height(0, time));
    });
    yield ref.stage("tense", (ref) sync* {
      ref.set(_intensity, 1.0);
      yield ref.beat("move", 200.ms, (time) => _height(1, time));
    });
    yield ref.stage("song", (ref) sync* {
      ref.set(SoundLane.music, _song);
      yield ref.beat("move", 200.ms, (time) => _height(0, time));
    });
    yield ref.stage("end", (ref) sync* {
      ref.set(SoundLane.music, null);
      yield ref.beat("move", 200.ms, (time) => _height(1, time));
    });
  }
}

class _Output extends RecordingOutput {
  _Output(super.clock);

  /// The sounds whose file is not there, and those that do not load.
  final absent = <String>{};
  final broken = <String>{};

  /// What holds up the loading of a sound.
  final slow = <String, Completer<void>>{};

  Map<String, double> get heard => {
    for (final voice in beds)
      if (!voice.stopped && voice.at <= now && voice.at + voice.mix.plays > now)
        voice.name: double.parse(voice.level.toStringAsFixed(2)),
  };

  RecordedBed operator [](String name) =>
      beds.lastWhere((voice) => voice.name == name);

  @override
  bool has(PlacedClip clip) => !absent.contains(clip.sound.name);

  @override
  Future<bool> load(PlacedClip clip) async {
    await slow[clip.sound.name]?.future;
    return !broken.contains(clip.sound.name);
  }
}

StudioSound _sound(String name, Duration length) => StudioSound(
  hash: name.codeUnits
      .map((unit) => unit.toRadixString(16))
      .join()
      .padRight(64, "0"),
  name: name,
  format: "wav",
  length: length,
);

final _library = SoundLibrary({
  for (final sound in [
    for (final name in ["one", "two", "three", "calm", "tense", "song"])
      _sound(name, 1.minutes),
    _sound("fire", 5.seconds),
  ])
    sound.hash: sound,
}, const {});

const _on = LiveSoundChoice(
  on: true,
  parts: {LiveSoundPart.effects, LiveSoundPart.music, LiveSoundPart.voice},
);

class _Show {
  _Show(
    this.tester, {
    List<StudioClip> clips = const [],
    LiveSoundChoice choice = _on,
    void Function(_Output output)? prepare,
  }) : setting = LiveSoundSetting()..value = choice,
       layer = ValueNotifier(StudioLayer(Overrides.none, clips)),
       library = ValueNotifier(_library) {
    output = _Output(tester.binding.clock.now);
    prepare?.call(output);
    player = LiveSoundPlayer(
      layer: layer,
      library: library,
      open: () => output,
      setting: setting,
    );
    presentor.playthrough.playAhead(() => true);
    unfollow = player.follow(presentor);
    addTearDown(() async {
      unfollow();
      await player.dispose();
      presentor.dispose();
      setting.dispose();
      layer.dispose();
      library.dispose();
    });
  }

  final WidgetTester tester;
  final LiveSoundSetting setting;
  final ValueNotifier<StudioLayer> layer;
  final ValueNotifier<SoundLibrary> library;
  final presentor = Presentor(signals: Signals(), slides: const [_Evening()]);
  late final _Output output;
  late final LiveSoundPlayer player;
  late final VoidCallback unfollow;
  Duration _now = Duration.zero;

  Future<void> run(Duration time) async {
    for (final end = _now + time; _now < end; _now += 10.ms) {
      presentor.tick(_now);
      await tester.pump(10.ms);
    }
  }

  Future<void> next() async {
    presentor.nextStage();
    await run(100.ms);
  }
}

String get _first => BedProgram.shuffle([
  for (final name in ["one", "two", "three"])
    BedSource(_sound(name, 1.minutes)),
], seed: 7).layersOf(0).map((index) => ["one", "two", "three"][index]).single;

void main() {
  setUp(Playthrough.forgetShared);

  testWidgets("private speech reveals at its clock and relocks immediately", (
    tester,
  ) async {
    final output = _Output(tester.binding.clock.now);
    final signals = Signals();
    final speech = SoundBed.once(
      const SoundTrack("song"),
      secret: true,
      fade: Duration.zero,
      syncTo: (_) => output.now,
    );
    signals.set(SoundLane.voice, speech);
    final beds = LiveBeds(output: output, voices: () => []);
    addTearDown(beds.dispose);
    beds
      ..hear((_) => true)
      ..follow(signals, SoundBook(StudioLayer.none.withLibrary(_library)));
    await tester.pump(4.seconds);
    expect(
      output.beds,
      isEmpty,
      reason: "Locked speech must never reach the decoder output",
    );
    beds.secretsHidden(false);
    await tester.pump(100.ms);
    expect(
      output.routes["song"],
      LiveSoundPart.voice,
      reason: "Speech belongs to the voice mixer",
    );
    expect(
      output["song"].mix.seek,
      4060.ms,
      reason:
          "Unlocking joins the current word without replaying the beginning",
    );
    expect(
      output["song"].stopped,
      isFalse,
      reason: "The scheduled speech must survive its short opening ramp",
    );
    beds.secretsHidden(true);
    expect(
      output["song"].stopped,
      isTrue,
      reason: "Relocking releases speech in the same call",
    );
    await tester.pump(3.seconds);
    beds.secretsHidden(false);
    await tester.pump(100.ms);
    expect(
      output["song"].mix.seek,
      7160.ms,
      reason: "The second reveal follows the same continuing clock",
    );
    signals.set(SoundLane.voice, null);
    await tester.pump(100.ms);
    expect(
      output["song"].stopped,
      isTrue,
      reason: "A bounded authored ending leaves no decoder playing",
    );
  });

  testWidgets("a single song rejoins a live recording after review", (
    tester,
  ) async {
    final output = _Output(tester.binding.clock.now);
    final signals = Signals();
    var position = 12.seconds;
    final song = SoundBed.once(
      SoundTrack("song", from: 2.seconds),
      syncTo: (_) => position,
    );
    final beds = LiveBeds(output: output, voices: () => []);
    addTearDown(beds.dispose);
    signals.set(SoundLane.music, song);
    beds.follow(signals, SoundBook(StudioLayer.none.withLibrary(_library)));
    await tester.pump(300.ms);
    expect(
      output["song"].mix.seek,
      14060.ms,
      reason:
          "a late start includes the trim, elapsed voice time and scheduling lead",
    );
    signals.set(SoundLane.music, null);
    await tester.pump(2.seconds);
    position = 34.seconds;
    signals.set(SoundLane.music, song);
    await tester.pump(300.ms);
    expect(
      output["song"].mix.seek,
      36060.ms,
      reason: "review time must not change the saved position",
    );
  });

  testWidgets("a pending private load cannot play after relock", (
    tester,
  ) async {
    final output = _Output(tester.binding.clock.now);
    final loading = Completer<void>();
    output.slow["song"] = loading;
    final signals = Signals();
    final beds = LiveBeds(output: output, voices: () => []);
    addTearDown(beds.dispose);
    signals.set(
      SoundLane.voice,
      SoundBed.once(
        const SoundTrack("song"),
        secret: true,
        fade: Duration.zero,
      ),
    );
    beds
      ..secretsHidden(false)
      ..follow(signals, SoundBook(StudioLayer.none.withLibrary(_library)));
    await tester.pump(100.ms);
    beds.secretsHidden(true);
    loading.complete();
    await tester.pump(100.ms);
    expect(
      output.beds,
      isEmpty,
      reason: "A stale load completion must not start a private voice",
    );
  });

  testWidgets("speech that is held back does not turn the music down", (
    tester,
  ) async {
    final output = _Output(tester.binding.clock.now);
    final signals = Signals();
    final beds = LiveBeds(output: output, voices: () => []);
    addTearDown(beds.dispose);
    signals.set(SoundLane.music, _fire);
    beds.follow(signals, SoundBook(StudioLayer.none.withLibrary(_library)));
    await tester.pump(1.seconds);
    await tester.pump(1.seconds);
    final alone = output.heard["fire"]!;
    signals.set(
      SoundLane.voice,
      SoundBed.once(
        const SoundTrack("song"),
        secret: true,
        fade: Duration.zero,
      ),
    );
    await tester.pump(1.seconds);
    await tester.pump(1.seconds);
    expect(output.heard, {
      "fire": alone,
    }, reason: "Music that dips would give away the speech nobody may hear");
    beds.secretsHidden(false);
    await tester.pump(1.seconds);
    await tester.pump(1.seconds);
    expect(
      output.heard["fire"],
      lessThan(alone),
      reason: "The music makes room once the speech may be heard",
    );
    beds.secretsHidden(true);
    await tester.pump(1.seconds);
    await tester.pump(1.seconds);
    expect(output.heard, {
      "fire": alone,
    }, reason: "The music comes back once the speech is held back again");
  });

  testWidgets(
    "music can change level without restarting the fire or the song",
    (tester) async {
      final show = _Show(
        tester,
        choice: _on.withVolume(LiveSoundPart.music, 65),
      );
      await show.run(2.seconds);
      expect(show.output.routes, {
        "fire": LiveSoundPart.effects,
        _first: LiveSoundPart.music,
      }, reason: "each bed follows its lane's mixer channel");
      expect(
        show.output.levels[LiveSoundPart.music],
        .65,
        reason: "the first song uses the saved level",
      );
      final playing = List.of(show.output.beds);
      show.setting
        ..adjustVolume(LiveSoundPart.music, 0)
        ..adjustVolume(LiveSoundPart.music, 123);
      await show.run(300.ms);
      expect(
        show.output.levels[LiveSoundPart.music],
        1.23,
        reason: "the live music gain should change",
      );
      expect(
        show.output.levels[LiveSoundPart.effects],
        1,
        reason: "the fire level should stay unchanged",
      );
      expect(
        show.output.beds,
        playing,
        reason: "volume changes should keep the original playheads",
      );
    },
  );

  testWidgets("a fire burns on under music that changes", (tester) async {
    final show = _Show(tester);
    await show.run(2.seconds);
    expect(show.output.heard, {
      "fire": 1.0,
      _first: 1.0,
    }, reason: "the fire and the first carol should sound together");
    expect(show.player.offers.value, {
      LiveSoundPart.effects,
      LiveSoundPart.music,
    }, reason: "the presenter should get a switch for each lane");

    await show.next();
    await show.run(2.seconds);
    expect(show.output.heard, {
      "fire": 1.0,
      "calm": 1.0,
      "tense": 0.0,
    }, reason: "only the music should change");
    expect(
      show.output["calm"].at,
      show.output["tense"].at,
      reason: "the stems should start on one sample",
    );
    expect(
      show.output["calm"].mix.seek,
      show.output["tense"].mix.seek,
      reason: "the stems should start at one place",
    );

    final fires = show.output.beds.where((voice) => voice.name == "fire");
    await show.run(8.seconds);
    expect(fires.map((voice) => voice.at - fires.first.at).take(3), [
      Duration.zero,
      5.seconds,
      10.seconds,
    ], reason: "each round of the fire should start as the last one ends");
  });

  testWidgets("a stem follows its signal without starting again", (
    tester,
  ) async {
    final show = _Show(tester);
    await show.run(1.seconds);
    await show.next();
    await show.run(2.seconds);
    final stems = show.output.beds.length;
    await show.next();
    await show.run(50.ms);
    expect(
      show.output["tense"].level,
      inExclusiveRange(0, 1),
      reason: "the stem should rise gradually",
    );
    await show.run(500.ms);
    expect(
      show.output.heard["tense"],
      1.0,
      reason: "the stem should get where its signal is",
    );
    expect(
      show.output.beds.skip(stems).map((voice) => voice.name),
      everyElement("fire"),
      reason: "a level should start no file",
    );
  });

  testWidgets("a jump lands on the music of that place, where it would be", (
    tester,
  ) async {
    final show = _Show(tester);
    await show.run(3.seconds);
    final began = show.output[_first].at;
    show.presentor.jumpTo(const PresentationPosition(0, 3));
    await show.run(5.seconds);
    expect(show.output.heard, {
      "fire": 1.0,
      "song": 1.0,
    }, reason: "the jump should land on the song");

    show.presentor.jumpTo(PresentationPosition.start);
    await show.run(2.seconds);
    final back = show.output[_first];
    expect(
      back.mix.seek - (back.at - began),
      Duration.zero,
      reason: "the carol should be where it would have been",
    );
    expect(
      {for (final voice in show.output.beds) voice.name},
      isNot(contains("calm")),
      reason: "what a jump passes should not sound",
    );
  });

  testWidgets("Back reverses a crossfade and keeps the shared ambience", (
    tester,
  ) async {
    final show = _Show(tester);
    await show.run(1300.ms);
    final fire = show.output["fire"];
    final carol = show.output[_first];
    await show.next();
    await show.run(300.ms);
    final before = show.output.heard[_first]!;
    expect(
      before,
      inExclusiveRange(0, 1),
      reason: "the carol should be fading",
    );
    show.presentor.previousStage();
    await show.run(600.ms);
    expect(
      show.output.heard[_first],
      greaterThan(before),
      reason: "Back should reverse the fade",
    );
    expect(
      show.output[_first],
      same(carol),
      reason: "the old track should keep its position",
    );
    await show.run(900.ms);
    expect(show.output.heard, {
      "fire": 1.0,
      _first: 1.0,
    }, reason: "only the reviewed music and fire should remain");
    show.presentor.returnToLive();
    await show.run(1500.ms);
    expect(
      fire.stopped,
      isFalse,
      reason: "the first five seconds of fire should play uninterrupted",
    );
    expect(show.output.heard, {
      "fire": 1.0,
      "calm": 1.0,
      "tense": 0.0,
    }, reason: "the live music should return");
  });

  testWidgets("a jump out of a review brings back only what plays there", (
    tester,
  ) async {
    final show = _Show(tester);
    await show.run(2.seconds);
    await show.next();
    await show.run(3.seconds);
    show.presentor.previousStage();
    await show.run(1.seconds);
    final count = show.output.beds.length;
    show.presentor.jumpTo(const PresentationPosition(0, 3));
    await show.run(3.seconds);
    expect(
      {
        for (final voice in show.output.beds.skip(count))
          if (voice.name != "fire") voice.name,
      },
      {"song"},
      reason: "only the new song should start alongside the looping fire",
    );
    expect(show.output.heard, {
      "fire": 1.0,
      "song": 1.0,
    }, reason: "the lanes should play what the new place holds");
  });

  testWidgets("lanes turned off in a review stay silent on return", (
    tester,
  ) async {
    final show = _Show(tester);
    await show.run(2.seconds);
    await show.next();
    show.presentor.previousStage();
    await show.run(500.ms);
    show.setting.value = _on.toggled();
    await show.run(300.ms);
    show.presentor.returnToLive();
    for (var step = 0; step < 50; step++) {
      await show.run(20.ms);
      expect(
        show.output.heard.values.where((level) => level > 0),
        isEmpty,
        reason: "nothing should be heard after step $step",
      );
    }
  });

  testWidgets("leaving the talk in a review keeps its lanes silent", (
    tester,
  ) async {
    final show = _Show(tester);
    await show.run(2.seconds);
    await show.next();
    show.presentor.previousStage();
    await show.run(500.ms);
    final count = show.output.beds.length;
    show.unfollow();
    await show.run(2.seconds);
    expect(
      show.output.beds,
      hasLength(count),
      reason: "no parked bed should start again",
    );
    expect(show.output.heard, isEmpty, reason: "every file should be stopped");
  });

  testWidgets("jumping back inside a fade turns it around", (tester) async {
    final show = _Show(tester);
    await show.run(2.seconds);
    final carol = show.output[_first];
    await show.next();
    await show.run(300.ms);
    expect(
      carol.level,
      inExclusiveRange(0, 1),
      reason: "the carol should be fading",
    );
    final low = carol.level;
    final before = carol.levels.length;
    show.presentor.jumpTo(PresentationPosition.start);
    await show.run(1500.ms);
    expect(show.output.heard, {
      "fire": 1.0,
      _first: 1.0,
    }, reason: "the carol should be all that is left");
    expect(
      show.output[_first],
      same(carol),
      reason: "the carol should go on rather than start again",
    );
    expect(
      carol.levels.skip(before).every((level) => level > low - .1),
      isTrue,
      reason: "it should rise from where the fade had got to",
    );
  });

  testWidgets("a voice turns the music down and not the fire", (tester) async {
    final show = _Show(tester);
    await show.run(2.seconds);
    show.layer.value = StudioLayer(Overrides.none, [
      StudioClip(
        key: "Evening/quiz",
        track: ClipTrack.voice,
        sound: TalkSound(_sound("words", 3.seconds)),
      ),
    ]);
    await show.next();
    await show.run(2.seconds);
    expect(show.output.heard, {
      "fire": 1.0,
      "calm": .25,
      "tense": 0.0,
    }, reason: "only the music should make room for the voice");

    show.output.voices.single.stop();
    await show.run(1.seconds);
    expect(
      show.output.heard["calm"],
      1.0,
      reason: "the music should come back after the voice",
    );
  });

  testWidgets("the presenter's switches keep the place of a lane", (
    tester,
  ) async {
    final show = _Show(tester);
    await show.run(2.seconds);
    final began = show.output[_first].at;
    show.setting.value = _on.toggledPart(LiveSoundPart.music);
    await show.run(1.seconds);
    expect(show.output.heard, {
      "fire": 1.0,
    }, reason: "the music switch should leave the fire");

    show.setting.value = _on;
    await show.run(1.seconds);
    final back = show.output[_first];
    expect(
      back.mix.seek,
      back.at - began,
      reason: "the music should have run on unheard",
    );

    show.setting.value = _on.toggled();
    await show.run(1.seconds);
    expect(show.output.heard, isEmpty, reason: "off should be silent");
  });

  testWidgets("a music bed covers a Studio change without losing it", (
    tester,
  ) async {
    final show = _Show(
      tester,
      clips: [
        for (final (name, delay) in [
          ("early", Duration.zero),
          ("later", 120.ms),
        ])
          StudioClip(
            id: name,
            key: "Evening/arrive",
            offset: delay,
            track: ClipTrack.music,
            sound: TalkSound(_sound(name, 1.minutes)),
          ),
      ],
    );
    await show.run(300.ms);
    expect(
      show.output.voices.where((voice) => !voice.ended),
      isEmpty,
      reason: "The Studio change stays silent under the bed",
    );
    show.presentor.signals.set(SoundLane.music, null);
    await show.run(2.seconds);
    expect(
      show.output.voices
          .where((voice) => !voice.ended)
          .map((voice) => voice.id),
      ["later"],
      reason: "Releasing the bed uncovers the latest Studio piece",
    );
  });

  testWidgets("a bed stands in for the music of the studio", (tester) async {
    final show = _Show(
      tester,
      clips: [
        StudioClip(
          id: "score",
          key: "Evening/arrive",
          track: ClipTrack.music,
          sound: TalkSound(_sound("score", 1.minutes)),
        ),
      ],
    );
    await show.run(1.seconds);
    expect(
      show.output.voices.where((voice) => !voice.ended),
      isEmpty,
      reason: "two pieces of music should not play at once",
    );

    show.presentor.jumpTo(const PresentationPosition(0, 4));
    await show.run(500.ms);
    expect(
      show.output.voices.where((voice) => !voice.ended),
      hasLength(1),
      reason: "the studio's piece should take over when the lane is empty",
    );
  });

  testWidgets("the lanes alone decide what the music is", (tester) async {
    final output = _Output(tester.binding.clock.now);
    final signals = Signals();
    final beds = LiveBeds(output: output, voices: () => []);
    addTearDown(beds.dispose);
    PlacedClip piece(String sound) {
      final clip = StudioClip(
        id: "score",
        key: "Evening/arrive",
        track: ClipTrack.music,
        sound: TalkSound(_sound(sound, 1.minutes)),
      );
      return PlacedClip(
        clip,
        _sound(sound, 1.minutes),
        clip.key,
        Duration.zero,
      );
    }

    List<String> playing() => [
      for (final voice in output.voices)
        if (!voice.ended) voice.clip.sound.name,
    ];

    beds
      ..follow(signals, SoundBook(StudioLayer.none.withLibrary(_library)))
      ..fill(piece("score"));
    await tester.pump(100.ms);
    expect(playing(), [
      "score",
    ], reason: "a piece should fill a lane that holds nothing");

    signals.set(SoundLane.music, _song);
    await tester.pump(100.ms);
    expect(playing(), isEmpty, reason: "a bed should take the piece's place");
    expect(
      output.voices.single.faded,
      piece("score").clip.handover,
      reason: "the piece should go over its own handover",
    );

    beds.fill(piece("score"));
    await tester.pump(100.ms);
    expect(playing(), isEmpty, reason: "a piece should wait under a bed");

    signals.set(SoundLane.music, null);
    await tester.pump(100.ms);
    expect(playing(), [
      "score",
    ], reason: "the piece should come back once the lane is empty");

    beds.fill(piece("rescored"));
    expect(playing(), [
      "rescored",
    ], reason: "a clip that got another sound should play that one");

    beds.hear((part) => part != LiveSoundPart.music);
    expect(
      playing(),
      isEmpty,
      reason: "the presenter's music switch should silence the piece too",
    );
  });

  testWidgets("what plays goes on until the next bed is loaded", (
    tester,
  ) async {
    final loading = Completer<void>();
    final show = _Show(
      tester,
      prepare: (output) => output.slow["calm"] = loading,
    );
    await show.run(2.seconds);
    await show.next();
    await show.run(2.seconds);
    expect(show.output.heard, {
      "fire": 1.0,
      _first: 1.0,
    }, reason: "the carol should play on while the stems load");

    show.presentor.jumpTo(PresentationPosition.start);
    await show.run(100.ms);
    loading.complete();
    await show.run(2.seconds);
    expect(show.output.heard, {
      "fire": 1.0,
      _first: 1.0,
    }, reason: "a bed that loads too late should not take over");
  });

  testWidgets("a file that is missing or broken leaves the rest to play", (
    tester,
  ) async {
    final show = _Show(
      tester,
      prepare: (output) {
        output.absent.addAll(["one", "two"]);
        output.broken.addAll(["calm", "song"]);
      },
    );
    await show.run(2.seconds);
    expect(show.output.heard, {
      "fire": 1.0,
      "three": 1.0,
    }, reason: "the one song that is there should play");

    await show.next();
    await show.run(2.seconds);
    expect(show.output.heard, {
      "fire": 1.0,
      "tense": 1.0,
    }, reason: "the stem that is left should carry the piece");

    show.presentor.jumpTo(const PresentationPosition(0, 3));
    await show.run(2.seconds);
    expect(show.output.heard, {
      "fire": 1.0,
    }, reason: "a bed with nothing to play should be silent");
  });

  testWidgets("leaving the talk lets go of every file and signal", (
    tester,
  ) async {
    final show = _Show(tester);
    final before = show.presentor.signals.subscriptionCount;
    await show.run(2.seconds);
    expect(before, greaterThan(0), reason: "the lanes should be followed");
    show.unfollow();
    expect(
      show.presentor.signals.subscriptionCount,
      0,
      reason: "nothing should be followed any more",
    );
    await show.run(2.seconds);
    expect(
      show.output.beds.where((voice) => !voice.stopped),
      isEmpty,
      reason: "every file should be stopped",
    );
  });
}
