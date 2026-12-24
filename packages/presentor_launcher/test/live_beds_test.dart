import "dart:async";

import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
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
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("arrive", (ref) sync* {
      ref
        ..set(SoundLane.ambience, _fire)
        ..set(SoundLane.music, _carols);
      yield* ref.beat("move", 200.ms, (time) => _height(1, time));
    });
    yield* ref.stage("quiz", (ref) sync* {
      ref.set(SoundLane.music, _quiz);
      yield* ref.beat("move", 200.ms, (time) => _height(0, time));
    });
    yield* ref.stage("tense", (ref) sync* {
      ref.set(_intensity, 1.0);
      yield* ref.beat("move", 200.ms, (time) => _height(1, time));
    });
    yield* ref.stage("song", (ref) sync* {
      ref.set(SoundLane.music, _song);
      yield* ref.beat("move", 200.ms, (time) => _height(0, time));
    });
    yield* ref.stage("end", (ref) sync* {
      ref.set(SoundLane.music, null);
      yield* ref.beat("move", 200.ms, (time) => _height(1, time));
    });
  }
}

class _BedVoice implements LiveBedVoice {
  _BedVoice(this.mix, this.at) : level = mix.startsAt;

  final ClipMix mix;
  final Duration at;
  final levels = <double>[];
  double level;
  bool stopped = false;

  String get name => mix.placed.sound.name;

  @override
  void fadeTo(double level, {required Duration over}) =>
      levels.add(this.level = level);

  @override
  void stop({Duration fade = Duration.zero}) => stopped = true;
}

class _Voice implements LiveVoice {
  _Voice(this.clip);

  final PlacedClip clip;

  @override
  bool started = true;

  @override
  bool ended = false;

  @override
  void pause({Duration fade = Duration.zero}) {}

  @override
  void resume() {}

  @override
  void stop({Duration fade = Duration.zero}) => ended = true;
}

class _Output implements LiveSoundOutput, LiveBedOutput {
  _Output(this._time);

  final DateTime Function() _time;
  late final DateTime _began = _time();
  final beds = <_BedVoice>[];
  final hits = <_Voice>[];

  /// The sounds whose file is not there, and those that do not load.
  final absent = <String>{};
  final broken = <String>{};

  /// What holds up the loading of a sound.
  final slow = <String, Completer<void>>{};

  @override
  Duration get now => _time().difference(_began);

  Map<String, double> get heard => {
    for (final voice in beds)
      if (!voice.stopped && voice.at <= now && voice.at + voice.mix.plays > now)
        voice.name: double.parse(voice.level.toStringAsFixed(2)),
  };

  _BedVoice operator [](String name) =>
      beds.lastWhere((voice) => voice.name == name);

  @override
  bool has(PlacedClip clip) => !absent.contains(clip.sound.name);

  @override
  Future<bool> load(PlacedClip clip) async {
    await slow[clip.sound.name]?.future;
    return !broken.contains(clip.sound.name);
  }

  @override
  LiveBedVoice playBed(ClipMix mix, {required Duration at}) {
    final voice = _BedVoice(mix, at);
    beds.add(voice);
    return voice;
  }

  @override
  Future<void> prepare(Iterable<PlacedClip> clips) async {}

  @override
  LiveVoice start(
    PlacedClip clip, {
    required Duration delay,
    bool loop = false,
  }) {
    final voice = _Voice(clip);
    hits.add(voice);
    return voice;
  }

  @override
  Future<void> dispose() async {}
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

  testWidgets("a review holds every lane and the return goes on in it", (
    tester,
  ) async {
    final show = _Show(tester);
    await show.run(2.seconds);
    await show.next();
    await show.run(300.ms);
    final before = show.output.heard;
    final live = {for (final name in before.keys) name: show.output[name]};
    final parkedAt = show.output.now;
    final count = show.output.beds.length;
    expect(
      before[_first],
      inExclusiveRange(0, 1),
      reason: "the carol should be fading",
    );

    show.presentor.previousStage();
    expect(show.output.heard, isEmpty, reason: "a review should be silent");
    await show.run(7.seconds);
    expect(
      show.output.beds,
      hasLength(count),
      reason: "the beds of the reviewed place should not start",
    );

    final away = show.output.now - parkedAt;
    show.presentor.returnToLive();
    await show.run(80.ms);
    expect(
      show.output.heard.keys,
      unorderedEquals(before.keys),
      reason: "what sounded should be back",
    );
    for (final MapEntry(key: name, value: voice) in live.entries) {
      final back = show.output[name];
      expect(
        back.mix.seek - (back.at - away),
        voice.mix.seek - voice.at,
        reason: "$name should be where it would be without the review",
      );
    }
    expect(
      show.output[_first].mix.startsAt,
      closeTo(before[_first]!, .1),
      reason: "the fade should go on from where it was",
    );
    await show.run(4.seconds);
    expect(show.output.heard, {
      "fire": 1.0,
      "calm": 1.0,
      "tense": 0.0,
    }, reason: "the fade should come to its end");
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
      {for (final voice in show.output.beds.skip(count)) voice.name},
      {"fire", "song"},
      reason: "the parked music should not be heard on its way out",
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

    show.output.hits.single.ended = true;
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
      show.output.hits.where((voice) => !voice.ended),
      isEmpty,
      reason: "two pieces of music should not play at once",
    );

    show.presentor.jumpTo(const PresentationPosition(0, 4));
    await show.run(500.ms);
    expect(
      show.output.hits.where((voice) => !voice.ended),
      hasLength(1),
      reason: "the studio's piece should take over when the lane is empty",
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
