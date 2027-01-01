import "package:flutter/services.dart";
import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/presentor_launcher.dart";
import "package:presentor_launcher/src/recording_output.dart";
import "package:presentor_launcher/src/studio/live_sound_player.dart";

final _height = Signal.constant(0.0, debugLabel: "height");

class _Talk extends Slide {
  const _Talk();

  @override
  String get id => "Talk";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    for (final name in ["one", "two", "three", "four"]) {
      yield ref.stage(name, (ref) sync* {
        yield ref.beat("move", 400.ms, (time) => _height(1, time));
        yield ref.beat("rest", 400.ms, (time) => _height(0, time));
      });
    }
  }
}

/// A slide whose stages are there at once, such as a title.
class _Still extends Slide {
  const _Still();

  @override
  String get id => "Still";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {});
    yield ref.stage("two", (ref) sync* {});
  }
}

/// A slide that takes a computer long to play to its end.
class _Long extends Slide {
  const _Long();

  @override
  String get id => "Long";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    for (var part = 0; part < 1000; part++) {
      yield ref.stage("part$part", (ref) sync* {
        yield _height(part.isEven ? 1 : 0, 9.minutes);
      });
    }
  }
}

const _deck = Deck(
  title: "Talk",
  slides: [_Talk()],
  designSize: Size(320, 180),
);

class _Output extends RecordingOutput {
  _Output(super.clock);

  List<String> get ids => [for (final voice in voices) voice.id];

  List<String> get playing => [
    for (final voice in voices)
      if (!voice.ended && !voice.paused) voice.id,
  ];

  RecordedVoice operator [](String id) =>
      voices.lastWhere((voice) => voice.id == id);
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

StudioClip _clip(
  String id,
  String key, {
  ClipTrack track = ClipTrack.sound,
  Duration length = const Duration(milliseconds: 200),
  Duration offset = Duration.zero,
  bool loop = false,
  String? until,
}) => StudioClip(
  id: id,
  key: key,
  track: track,
  sound: TalkSound(_sound(id, length)),
  offset: offset,
  loop: loop,
  until: until,
);

const _on = LiveSoundChoice(
  on: true,
  parts: {LiveSoundPart.effects, LiveSoundPart.music, LiveSoundPart.voice},
);

class _Show {
  _Show(
    this.tester,
    List<StudioClip> clips, {
    LiveSoundChoice choice = _on,
    List<Slide> slides = const [_Talk()],
    bool isPlayed = true,
  }) : presentor = Presentor(signals: Signals(), slides: slides),
       layer = ValueNotifier(StudioLayer(Overrides.none, clips)),
       setting = LiveSoundSetting()..value = choice {
    player = LiveSoundPlayer(
      layer: layer,
      open: () {
        opened++;
        return output;
      },
      setting: setting,
    );
    if (isPlayed) presentor.playthrough.playAhead(() => true);
    unfollow = player.follow(presentor);
    addTearDown(() async {
      unfollow();
      await player.dispose();
      presentor.dispose();
      setting.dispose();
      layer.dispose();
    });
  }

  final WidgetTester tester;
  final ValueNotifier<StudioLayer> layer;
  final LiveSoundSetting setting;
  late final output = _Output(tester.binding.clock.now);
  final Presentor presentor;
  late final LiveSoundPlayer player;
  late final VoidCallback unfollow;
  int opened = 0;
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

/// Something that takes its time before it can show itself.
class _Slow extends BoxActor {
  _Slow() : super("slow", Place.fill, _nothing);

  static Widget _nothing(BuildContext context) => const SizedBox();

  @override
  bool get takesTime => true;
}

/// A slide that opens with something slow and then moves.
class _Opens extends Slide {
  const _Opens();

  @override
  String get id => "Opens";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {
      yield _slow.fadeIn(duration: 0.ms);
      yield ref.beat("move", 400.ms, (time) => _height(1, time));
      yield ref.beat("rest", 400.ms, (time) => _height(0, time));
    });
  }
}

final _slow = _Slow();

void main() {
  group("while the talk waits for what it cannot show yet", () {
    final opening = [
      _clip("song", "Opens/one", track: ClipTrack.music, length: 1.minutes),
      _clip("Opens/one", "Opens/one", track: ClipTrack.voice),
      _clip("ring", "Opens/one/move", offset: 100.ms),
      _clip(
        "late",
        "Opens/one/rest",
        track: ClipTrack.music,
        length: 1.minutes,
      ),
    ];

    /// A talk that is seen, and what lets it go on.
    (_Show, VoidCallback) waiting(
      WidgetTester tester,
      List<StudioClip> clips, {
      List<Slide> slides = const [_Opens()],
      bool isPlayed = true,
    }) {
      final show = _Show(tester, clips, slides: slides, isPlayed: isPlayed);
      var isReady = false;
      addTearDown(show.presentor.watch());
      addTearDown(
        show.presentor.holdWhile(
          () =>
              !isReady &&
              show.presentor.signals.read(Cast.onStage).actors.contains(_slow),
        ),
      );
      return (show, () => isReady = true);
    }

    testWidgets("nothing of the first slide sounds", (tester) async {
      final (show, ready) = waiting(tester, opening, isPlayed: false);
      await show.run(3.seconds);
      expect(
        show.output.voices,
        isEmpty,
        reason: "The audience still looks at a picture that stands still",
      );
      ready();
      await show.run(30.ms);
      expect(
        show.output.playing,
        unorderedEquals(["song", "Opens/one", "ring"]),
        reason: "Everything starts with the movement",
      );
      await show.run(50.ms);
      expect(
        show.output["ring"].started,
        isFalse,
        reason: "The effect keeps its place in the stage",
      );
      await show.run(60.ms);
      expect(show.output["ring"].started, isTrue, reason: "It is its turn");
      await show.run(500.ms);
      expect(show.output.playing, ["late"], reason: "The beat changes it");
    });

    testWidgets("the music of the slide before plays on", (tester) async {
      final (show, ready) = waiting(
        tester,
        [
          ...opening,
          _clip("calm", "Still/one", track: ClipTrack.music, loop: true),
        ],
        slides: const [_Still(), _Opens()],
      );
      await show.run(200.ms);
      await show.next();
      await show.next();
      await show.run(2.seconds);
      expect(show.output.ids, ["calm"], reason: "The next slide waits");
      ready();
      await show.run(20.ms);
      expect(show.output.playing, contains("song"), reason: "It goes on");
      expect(show.output.ids, isNot(contains("late")), reason: "Not yet");
      await show.run(600.ms);
      expect(show.output.playing, ["late"], reason: "The beat changes it");
    });

    testWidgets("a jump starts no music before its slide", (tester) async {
      final (show, ready) = waiting(
        tester,
        opening,
        slides: const [_Still(), _Opens()],
      );
      await show.run(200.ms);
      show.presentor.jumpTo(const PresentationPosition(1));
      await show.run(1.seconds);
      expect(show.output.voices, isEmpty, reason: "The slide waits");
      ready();
      await show.run(100.ms);
      expect(show.output.playing, isNotEmpty, reason: "The slide is there");
    });

    testWidgets("a stage that stands still takes its voice along", (
      tester,
    ) async {
      final show = _Show(tester, [
        _clip(
          "Talk/one",
          "Talk/one",
          track: ClipTrack.voice,
          length: 5.seconds,
        ),
        _clip("ring", "Talk/one/rest"),
        _clip("song", "Talk/one", track: ClipTrack.music, length: 1.minutes),
        _clip("late", "Talk/one/rest", track: ClipTrack.music),
      ]);
      var isWaiting = false;
      addTearDown(show.presentor.holdWhile(() => isWaiting));
      await show.run(200.ms);
      isWaiting = true;
      await show.run(1.seconds);
      expect(show.output.playing, ["song"], reason: "Only the music goes on");
      expect(show.output["ring"].started, isFalse, reason: "Not its turn yet");
      isWaiting = false;
      await show.run(100.ms);
      expect(show.output.playing, contains("Talk/one"), reason: "It goes on");
      expect(show.output["ring"].started, isFalse, reason: "Not its turn yet");
      await show.run(150.ms);
      expect(show.output["ring"].started, isTrue, reason: "Now it is");
      expect(show.output.playing, contains("late"), reason: "With its beat");
    });
  });

  group("an edit while a later beat changes the music", () {
    final clips = [
      _clip("calm", "Talk/one", track: ClipTrack.music, length: 1.minutes),
      _clip(
        "bright",
        "Talk/two/rest",
        track: ClipTrack.music,
        length: 1.minutes,
      ),
    ];

    Future<_Show> onTheFirstBeat(WidgetTester tester) async {
      final show = _Show(tester, clips);
      await show.run(1.seconds);
      await show.next();
      expect(show.output.playing, [
        "calm",
      ], reason: "Setup: the beat that changes the music has not started");
      return show;
    }

    testWidgets("leaves that change where it is", (tester) async {
      final show = await onTheFirstBeat(tester);
      show.layer.value = StudioLayer(Overrides.none, [
        ...clips,
        _clip("ding", "Talk/four"),
      ]);
      expect(show.output.playing, [
        "calm",
      ], reason: "an effect of another stage has nothing to do with it");
      expect(
        show.output.ids.where((id) => id == "calm"),
        hasLength(1),
        reason: "the song that plays should play on",
      );
      await show.run(600.ms);
      expect(show.output.playing, [
        "bright",
      ], reason: "the change should still come with its beat");
    });

    testWidgets("after a hurry it keeps the music of the end", (tester) async {
      final show = await onTheFirstBeat(tester);
      show.presentor.nextStage();
      await show.run(50.ms);
      final before = show.output.playing;
      show.layer.value = StudioLayer(Overrides.none, [
        ...clips,
        _clip("ding", "Talk/four"),
      ]);
      await show.run(20.ms);
      expect(
        show.output.playing,
        before,
        reason: "an edit should not take the music back in time",
      );
    });

    testWidgets("plays the song that took the place of another", (
      tester,
    ) async {
      final show = await onTheFirstBeat(tester);
      final other = _clip("other", "Talk/one", track: ClipTrack.music);
      show.layer.value = StudioLayer(Overrides.none, [
        clips.first.copyWith(sound: other.sound),
        clips.last,
      ]);
      expect(
        show.output.voices.last.clip.sound.name,
        "other",
        reason: "the song that is heard should be the one that was chosen",
      );
    });
  });

  setUp(Playthrough.forgetShared);

  testWidgets("mixing updates the playing channels without another cue", (
    tester,
  ) async {
    final show = _Show(tester, [
      _clip("ring", "Talk/two/move", length: 5.seconds),
      _clip("Talk/two", "Talk/two", track: ClipTrack.voice, length: 5.seconds),
      _clip("song", "Talk/one", track: ClipTrack.music, length: 1.minutes),
    ]);
    await show.run(1.seconds);
    await show.next();
    expect(show.output.routes, {
      "ring": LiveSoundPart.effects,
      "Talk/two": LiveSoundPart.voice,
      "song": LiveSoundPart.music,
    }, reason: "clips should be sent to independent channels");
    final live = List.of(show.output.voices);
    show.setting
      ..adjustVolume(LiveSoundPart.effects, 34)
      ..adjustVolume(LiveSoundPart.voice, 128);
    expect(show.output.levels, {
      LiveSoundPart.effects: .34,
      LiveSoundPart.voice: 1.28,
      LiveSoundPart.music: 1.0,
    }, reason: "only the adjusted channels should change gain");
    expect(
      show.output.voices,
      live,
      reason: "changing a gain should replay nothing",
    );
    await show.run(250.ms);
  });

  testWidgets("music starts with a stage that does not move", (tester) async {
    final show = _Show(
      tester,
      [_clip("song", "Still/one", track: ClipTrack.music, loop: true)],
      slides: const [_Still()],
    );
    await show.run(1.seconds);
    expect(show.output.playing, ["song"], reason: "The title is up");
    await show.next();
    await show.run(1.seconds);
    expect(show.output.playing, ["song"], reason: "Nothing takes over");
  });

  group("two stages in a row that do not move", () {
    testWidgets("the music of the second waits for it", (tester) async {
      final show = _Show(
        tester,
        [_clip("song", "Still/two", track: ClipTrack.music, loop: true)],
        slides: const [_Still(), _Talk()],
      );
      await show.run(1.seconds);
      expect(
        show.output.playing,
        isEmpty,
        reason: "The first stage has no music",
      );
      await show.next();
      expect(show.output.playing, ["song"], reason: "Its own stage is up");
      show.presentor.previousStage();
      await show.run(2.seconds);
      expect(
        show.output.playing,
        isEmpty,
        reason: "Going back leaves the stage of the music",
      );
    });

    testWidgets("the second takes over from the first", (tester) async {
      final show = _Show(
        tester,
        [
          _clip("calm", "Still/one", track: ClipTrack.music, loop: true),
          _clip("bright", "Still/two", track: ClipTrack.music, loop: true),
        ],
        slides: const [_Still(), _Talk()],
      );
      await show.run(1.seconds);
      expect(show.output.playing, ["calm"], reason: "The first stage is up");
      await show.next();
      await show.run(2.seconds);
      expect(show.output.playing, ["bright"], reason: "The second is up");
    });

    testWidgets("music that stops at the second plays on the first", (
      tester,
    ) async {
      final show = _Show(
        tester,
        [
          _clip(
            "song",
            "Still/one",
            track: ClipTrack.music,
            loop: true,
            until: "Still/two",
          ),
        ],
        slides: const [_Still(), _Talk()],
      );
      await show.run(1.seconds);
      expect(show.output.playing, ["song"], reason: "Its own stage is up");
      await show.next();
      await show.run(2.seconds);
      expect(show.output.playing, isEmpty, reason: "The stage that stops it");
    });
  });

  testWidgets("a slide sounds before the rest of the talk is played", (
    tester,
  ) async {
    final show = _Show(
      tester,
      [
        _clip("song", "Talk/one", track: ClipTrack.music, loop: true),
        _clip("ring", "Talk/two/move"),
      ],
      slides: const [_Talk(), _Long()],
      isPlayed: false,
    );
    final play = show.presentor.playthrough;
    play.playAhead(() => play.played == 0);
    await show.run(1.seconds);
    expect(show.output.playing, ["song"], reason: "The first stage is up");
    await show.next();
    expect(show.output.playing, [
      "song",
      "ring",
    ], reason: "The next stage of a slide that is played sounds too");
    expect(
      play.isPlayed,
      isFalse,
      reason: "A long talk takes a slow computer half a minute to play",
    );
  });

  testWidgets("each audible script cue advances its own rotation", (
    tester,
  ) async {
    final show = _Show(tester, [
      _clip("bell", "Talk/four"),
      _clip("soft", "Talk/four"),
      _clip("turn", "Talk/four"),
    ]);
    await show.run(100.ms);
    final bell = cue(
      const SoundTrack("bell", pitchSpread: 30, alternatives: ["soft"]),
    );
    final turn = cue(const SoundTrack("turn", pitchSpread: 50));
    final scripts = show.presentor.scripts
      ..play(bell)
      ..play(turn);
    show.setting.value = _on.toggledPart(LiveSoundPart.effects);
    scripts.play(bell);
    show.setting.value = _on;
    scripts
      ..play(bell)
      ..play(bell)
      ..play(turn)
      ..play(bell)
      ..play(bell)
      ..play(bell);
    expect(
      [
        for (final voice in show.output.voices)
          (voice.clip.sound.name, voice.clip.cents),
      ],
      [
        ("bell", 0),
        ("turn", 0),
        ("soft", 15),
        ("bell", -15),
        ("turn", 25),
        ("soft", 30),
        ("bell", -30),
        ("soft", 0),
      ],
      reason:
          "muting skips a hit and other effects keep their own pitch sequence",
    );
  });

  testWidgets("script effects overlap and stop with their own play", (
    tester,
  ) async {
    final show = _Show(tester, [_clip("bell", "Talk/four")]);
    await show.run(100.ms);
    final bell = cue(const SoundTrack("bell"));
    final scripts = show.presentor.scripts;
    final first = scripts.play([bell, wait(2.seconds)].sequence());
    scripts
      ..play(bell)
      ..play(cue("bell"));
    expect(
      show.output.voices,
      hasLength(2),
      reason: "only typed sound cues play",
    );
    first.cancel();
    expect(
      show.output.voices.first.ended,
      isTrue,
      reason: "cancelling releases that sound",
    );
    expect(
      show.output.voices.last.ended,
      isFalse,
      reason: "a finished play lets its bell ring out",
    );
    show.setting.value = _on.toggledPart(LiveSoundPart.effects);
    scripts.play(bell);
    expect(
      show.output.playing,
      isEmpty,
      reason: "effects mute covers script sounds",
    );
    expect(
      show.output.voices,
      hasLength(2),
      reason: "a muted cue starts no voice",
    );
  });

  testWidgets("cancelling while parked releases only the owned voice", (
    tester,
  ) async {
    final show = _Show(tester, [_clip("bell", "Talk/four", length: 5.seconds)]);
    await show.run(1.seconds);
    await show.next();
    final ring = [cue(const SoundTrack("bell")), wait(2.seconds)].sequence();
    final first = show.presentor.scripts.play(ring);
    show.presentor.scripts.play(ring);
    show.presentor.previousStage();
    await show.run(100.ms);
    expect(
      show.output.playing,
      isEmpty,
      reason: "Back should pause both bells",
    );
    first.cancel();
    show.presentor.returnToLive();
    await show.run(100.ms);
    expect(
      show.output.voices.first.ended,
      isTrue,
      reason: "The cancelled bell should stop even in review",
    );
    expect(
      show.output.playing,
      hasLength(1),
      reason: "The independent bell should resume alone",
    );
  });

  testWidgets("script effects stay quiet in review and resume once", (
    tester,
  ) async {
    final show = _Show(tester, [_clip("bell", "Talk/four", length: 5.seconds)]);
    await show.run(1.seconds);
    await show.next();
    final bell = cue(const SoundTrack("bell"));
    show.presentor.scripts.play(bell);
    show.presentor.previousStage();
    await show.run(100.ms);
    show.presentor.scripts.play(bell);
    expect(show.output.playing, isEmpty, reason: "review stays quiet");
    show.presentor.returnToLive();
    await show.run(100.ms);
    expect(
      show.output.voices,
      hasLength(1),
      reason: "the review cue is discarded",
    );
    expect(
      show.output.playing,
      hasLength(1),
      reason: "the original voice resumes",
    );
  });

  testWidgets("nothing plays or opens until sound is turned on", (
    tester,
  ) async {
    final show = _Show(tester, [
      _clip("tick", "Talk/one/move"),
      _clip("song", "Talk/one", track: ClipTrack.music, length: 1.minutes),
    ], choice: const LiveSoundChoice());
    await show.run(300.ms);

    expect(show.opened, 0, reason: "a silent talk should open no audio");

    show.setting.value = _on;
    await show.run(50.ms);
    expect(show.output.ids, [
      "song",
    ], reason: "the music should start and the effect that passed should not");
  });

  testWidgets("only what is linked to the talk plays", (tester) async {
    final show = _Show(tester, [
      _clip("tick", "Talk/one/move"),
      _clip("loose", StudioClip.fixed),
    ]);
    await show.run(500.ms);

    expect(show.output.ids, [
      "tick",
    ], reason: "a clip at a fixed time of the film should stay silent");
    expect(show.player.offers.value, {
      LiveSoundPart.effects,
    }, reason: "only the part with a linked clip should be offered");
  });

  testWidgets("an effect lands on its beat and skips a run up it has no time "
      "for", (tester) async {
    final show = _Show(tester, [
      _clip("early", "Talk/two/move", offset: -150.ms, length: 400.ms),
      _clip("late", "Talk/two/rest", offset: -50.ms),
    ]);
    await show.run(1.seconds);
    await show.next();

    expect(
      show.output["early"].delay.inMilliseconds,
      closeTo(-150, 20),
      reason: "the part before the press should be skipped",
    );
    expect(
      show.output["late"].delay.inMilliseconds,
      closeTo(350, 20),
      reason: "the second beat's sound should wait for its moment",
    );
  });

  testWidgets("pressing on drops what did not start and keeps what rings", (
    tester,
  ) async {
    final show = _Show(tester, [
      _clip("ring", "Talk/one/move", length: 5.seconds),
      _clip("wait", "Talk/one/rest"),
      _clip("Talk/one", "Talk/one", track: ClipTrack.voice, length: 5.seconds),
    ]);
    await show.run(100.ms);
    expect(
      show.output["wait"].started,
      isFalse,
      reason: "The rest is still scheduled when Next is pressed",
    );
    await show.next();
    expect(
      show.output.playing,
      unorderedEquals(["ring", "Talk/one"]),
      reason: "a press that ends the movement should drop what was to come",
    );

    await show.next();
    expect(show.output.playing, [
      "ring",
    ], reason: "the voice should stop with its stage");
  });

  testWidgets("going back and jumping play no effect again", (tester) async {
    final show = _Show(tester, [
      _clip("one", "Talk/one/move"),
      _clip("two", "Talk/two/move", length: 5.seconds),
      _clip("four", "Talk/four/move"),
    ]);
    await show.run(1.seconds);
    await show.next();
    show.presentor.previousStage();
    await show.run(300.ms);

    expect(show.output.ids, [
      "one",
      "two",
    ], reason: "going back should start no sound");
    expect(
      show.output["two"].paused,
      isTrue,
      reason: "the sound of the stage it left should be held",
    );

    show.presentor.jumpTo(const PresentationPosition(0, 3));
    await show.run(300.ms);
    expect(
      show.output["two"].faded,
      LiveSoundPlayer.leave,
      reason: "the jump should let go of the sound that was held",
    );
    expect(show.output.ids, [
      "one",
      "two",
    ], reason: "a jump should start no sound either");
  });

  testWidgets("music continues while voice and effects wait for the return", (
    tester,
  ) async {
    final show = _Show(tester, [
      _clip("ring", "Talk/two/move", length: 5.seconds),
      _clip("wait", "Talk/two/rest"),
      _clip("Talk/two", "Talk/two", track: ClipTrack.voice, length: 5.seconds),
      _clip("song", "Talk/one", track: ClipTrack.music, length: 1.minutes),
    ]);
    await show.run(1.seconds);
    await show.next();
    final live = List.of(show.output.voices);
    final into = [for (final voice in live) voice.into];

    show.presentor.previousStage();
    expect(show.output.playing, ["song"], reason: "music should keep playing");
    await show.run(3.seconds);
    expect(show.output.playing, ["song"], reason: "speech should stay parked");

    show.presentor.nextStage();
    expect(
      show.output.voices,
      live,
      reason: "the return should start no sound again",
    );
    expect(
      show.output.playing,
      unorderedEquals(["ring", "wait", "Talk/two", "song"]),
      reason: "everything that was under way should go on",
    );
    expect(
      [for (final voice in live) voice.into],
      [
        for (final (i, voice) in live.indexed)
          into[i] + (voice.id == "song" ? 3.seconds : Duration.zero),
      ],
      reason: "only music should have moved on",
    );
    await show.run(1.seconds);
    expect(
      show.output.voices,
      live,
      reason: "the rest of the stage should play nothing again",
    );
  });

  testWidgets("a return from a second look back goes on just as well", (
    tester,
  ) async {
    final show = _Show(tester, [
      _clip("song", "Talk/one", track: ClipTrack.music, length: 1.minutes),
    ]);
    await show.run(1.seconds);
    await show.next();
    for (var look = 0; look < 2; look++) {
      final into = show.output["song"].into;
      show.presentor.previousStage();
      await show.run(1.seconds);
      show.presentor.returnToLive();
      expect(
        show.output["song"].into,
        into + 1.seconds,
        reason: "look $look should keep the song moving",
      );
      await show.run(200.ms);
    }
    expect(show.output.ids, ["song"], reason: "the song should start once");
  });

  testWidgets("review follows studio music and sounds only visible effects", (
    tester,
  ) async {
    final show = _Show(tester, [
      _clip("first", "Talk/one", track: ClipTrack.music, length: 1.minutes),
      _clip("second", "Talk/two", track: ClipTrack.music, length: 1.minutes),
      _clip("paper", "Talk/two/move"),
      _clip("Talk/two", "Talk/two", track: ClipTrack.voice),
      _clip("third", "Talk/three", track: ClipTrack.music, length: 1.minutes),
    ]);
    await show.run(1.seconds);
    show.presentor.jumpTo(const PresentationPosition(0, 2));
    await show.run(200.ms);
    show.presentor.previousStage();
    await show.run(200.ms);
    expect(
      show.output.playing,
      ["second"],
      reason:
          "Back should select music without replaying speech or past effects",
    );
    show.presentor.previousStage();
    await show.run(200.ms);
    expect(show.output.playing, [
      "first",
    ], reason: "another Back should follow the earlier stage");
    await show.next();
    expect(
      show.output.playing,
      unorderedEquals(["second", "paper"]),
      reason: "the visible movement has an effect, with speech still parked",
    );
    show.presentor.returnToLive();
    expect(show.output.playing, [
      "third",
    ], reason: "the live piece should return alone");
  });

  testWidgets("music that was still to change waits for the return", (
    tester,
  ) async {
    final show = _Show(tester, [
      _clip("calm", "Talk/one", track: ClipTrack.music, length: 1.minutes),
      _clip(
        "bright",
        "Talk/two/rest",
        track: ClipTrack.music,
        length: 1.minutes,
      ),
    ]);
    await show.run(1.seconds);
    await show.next();
    show.presentor.previousStage();
    await show.run(2.seconds);
    expect(show.output.ids, ["calm"], reason: "the change should wait");

    show.presentor.returnToLive();
    await show.run(200.ms);
    expect(show.output.playing, [
      "calm",
    ], reason: "the change should not come before its moment");
    await show.run(200.ms);
    expect(show.output.playing, [
      "bright",
    ], reason: "the change should come after what was left of the wait");
  });

  testWidgets("a jump out of a review gives the parked sound up", (
    tester,
  ) async {
    final show = _Show(tester, [
      _clip("two", "Talk/two/move", length: 5.seconds),
      _clip("calm", "Talk/one", track: ClipTrack.music, length: 1.minutes),
      _clip("bright", "Talk/four", track: ClipTrack.music, length: 1.minutes),
    ]);
    await show.run(1.seconds);
    await show.next();
    show.presentor.previousStage();
    await show.run(1.seconds);
    final into = show.output["calm"].into;
    show.presentor.jumpTo(const PresentationPosition(0, 2));
    expect(show.output.playing, [
      "calm",
    ], reason: "only the music that plays there too should go on");
    expect(
      show.output["calm"].into,
      into,
      reason: "it should go on from where it was",
    );

    show.presentor.previousStage();
    await show.run(1.seconds);
    show.presentor.jumpTo(const PresentationPosition(0, 3));
    await show.run(200.ms);
    expect(show.output.playing, [
      "bright",
    ], reason: "the music of the new place should play");
    expect(show.output.ids, [
      "calm",
      "two",
      "bright",
    ], reason: "no effect should play again");
  });

  testWidgets("a jump to the reviewed or the parked place is no return", (
    tester,
  ) async {
    for (final stage in [0, 1]) {
      Playthrough.forgetShared();
      final show = _Show(tester, [
        _clip("two", "Talk/two/move", length: 5.seconds),
        _clip("song", "Talk/one", track: ClipTrack.music, length: 1.minutes),
      ]);
      await show.run(1.seconds);
      await show.next();
      show.presentor.previousStage();
      await show.run(1.seconds);
      show.presentor.jumpTo(PresentationPosition(0, stage));
      await show.run(200.ms);
      expect(show.output.playing, [
        "song",
      ], reason: "a jump to stage $stage should leave the effect behind");
    }
  });

  testWidgets("playing a reviewed stage again sounds it anew", (tester) async {
    final show = _Show(tester, [
      _clip("one", "Talk/one/move", length: 5.seconds),
      _clip("two", "Talk/two/move", length: 5.seconds),
      _clip("song", "Talk/one", track: ClipTrack.music, length: 1.minutes),
    ]);
    await show.run(1.seconds);
    await show.next();
    show.presentor.previousStage();
    await show.run(1.seconds);
    show.presentor.restartStage();
    await show.run(200.ms);
    expect(
      show.output.playing,
      unorderedEquals(["one", "song"]),
      reason: "the stage should sound without what was parked",
    );
    expect(
      show.output.ids.where((id) => id == "one"),
      hasLength(2),
      reason: "its effect should play once more",
    );
  });

  testWidgets("sound turned off in a review stays off on return", (
    tester,
  ) async {
    final show = _Show(tester, [
      _clip("two", "Talk/two/move", length: 5.seconds),
      _clip("song", "Talk/one", track: ClipTrack.music, length: 1.minutes),
    ]);
    await show.run(1.seconds);
    await show.next();
    show.presentor.previousStage();
    await show.run(500.ms);
    show.setting.value = _on.toggledPart(LiveSoundPart.effects);
    show.presentor.returnToLive();
    await show.run(200.ms);
    expect(show.output.playing, [
      "song",
    ], reason: "only the part left on should come back");

    show.presentor.previousStage();
    show.setting.value = _on.toggled();
    await show.run(500.ms);
    show.presentor.returnToLive();
    await show.run(200.ms);
    expect(show.output.playing, isEmpty, reason: "off should stay silent");
  });

  testWidgets("turning sound on during review starts music immediately", (
    tester,
  ) async {
    final show = _Show(tester, [
      _clip("one", "Talk/one/move"),
      _clip("move", "Talk/two/move"),
      _clip("rest", "Talk/two/rest"),
      _clip("song", "Talk/one", track: ClipTrack.music, length: 1.minutes),
    ], choice: _on.toggled());
    await show.run(1.seconds);
    await show.next();
    await show.run(200.ms);
    show.presentor.previousStage();
    await show.run(500.ms);
    show.setting.value = _on;
    await show.run(500.ms);
    expect(show.output.ids, ["song"], reason: "only the music should join");

    show.presentor.returnToLive();
    expect(
      show.output.ids,
      unorderedEquals(["rest", "song"]),
      reason: "only what is still to come should play",
    );
    expect(
      show.output["rest"].delay.inMilliseconds,
      closeTo(100, 20),
      reason: "the review should not count for the wait",
    );
  });

  testWidgets("leaving the talk in a review lets go of what was parked", (
    tester,
  ) async {
    final show = _Show(tester, [
      _clip("two", "Talk/two/move", length: 5.seconds),
      _clip("song", "Talk/one", track: ClipTrack.music, length: 1.minutes),
    ]);
    await show.run(1.seconds);
    await show.next();
    show.presentor.previousStage();
    await show.run(100.ms);
    show.unfollow();
    show.presentor.returnToLive();
    await show.run(500.ms);
    expect(
      show.output.voices.every((voice) => voice.ended),
      isTrue,
      reason: "no parked sound should be left or come back",
    );
  });

  testWidgets("music follows where the talk is", (tester) async {
    final show = _Show(tester, [
      _clip(
        "calm",
        "Talk/one",
        track: ClipTrack.music,
        length: 1.minutes,
        loop: true,
      ),
      _clip(
        "bright",
        "Talk/three",
        track: ClipTrack.music,
        length: 1.minutes,
        until: "Talk/four",
      ),
    ]);
    await show.run(1.seconds);
    await show.next();
    await show.run(1.seconds);
    expect(show.output.ids, [
      "calm",
    ], reason: "a piece should play on through the stages");
    expect(
      show.output["calm"].loop,
      isTrue,
      reason: "a piece set to loop should loop",
    );

    await show.next();
    expect(show.output.playing, [
      "bright",
    ], reason: "the next piece should take over");
    expect(
      show.output["calm"].faded,
      300.ms,
      reason: "the first piece should fade over its own time",
    );

    await show.run(1.seconds);
    await show.next();
    expect(
      show.output.playing,
      isEmpty,
      reason: "the music should stop where it was told to",
    );

    show.presentor.jumpTo(const PresentationPosition(0, 1));
    await show.run(200.ms);
    expect(show.output.playing, [
      "calm",
    ], reason: "a jump back should bring that place's music back");
  });

  testWidgets("mixing during a movement keeps the pending Studio switch", (
    tester,
  ) async {
    final show = _Show(tester, [
      _clip("calm", "Talk/one", track: ClipTrack.music, length: 1.minutes),
      _clip(
        "bright",
        "Talk/two/rest",
        track: ClipTrack.music,
        length: 1.minutes,
      ),
    ]);
    await show.run(1.seconds);
    await show.next();
    show.setting.value = _on.toggledPart(LiveSoundPart.effects);
    expect(show.output.ids, [
      "calm",
    ], reason: "Changing effects must not skip to the final music");
    show.setting.value = _on.toggledPart(LiveSoundPart.music);
    await show.run(500.ms);
    expect(
      show.output.playing,
      isEmpty,
      reason: "The switch cannot unmute music",
    );
    show.setting.value = _on;
    expect(show.output.ids, [
      "calm",
      "bright",
    ], reason: "Only the new piece should come back after the switch");
  });

  testWidgets("a part turned off goes quiet and music comes back", (
    tester,
  ) async {
    final show = _Show(tester, [
      _clip("hum", "Talk/one/move", length: 5.seconds),
      _clip("song", "Talk/one", track: ClipTrack.music, length: 1.minutes),
    ]);
    await show.run(200.ms);
    show.setting.value = _on.toggledPart(LiveSoundPart.music);
    expect(show.output.playing, ["hum"], reason: "only the music should stop");

    show.setting.value = _on.toggledPart(LiveSoundPart.effects);
    expect(show.output.playing, [
      "song",
    ], reason: "the effect should stop and the music start again");

    show.setting.value = show.setting.value.toggled();
    expect(show.output.playing, isEmpty, reason: "off should be silent");
  });

  testWidgets("the talk's keys and dock turn its sound on", (tester) async {
    final output = _Output(tester.binding.clock.now);
    final layer = ValueNotifier(
      StudioLayer(Overrides.none, [_clip("tick", "Talk/two/move")]),
    );
    addTearDown(layer.dispose);
    await tester.pumpWidget(
      TalkApp(
        deck: _deck,
        themeMemory: ThemeModeMemory.none,
        studio: TalkStudio(layer, openSound: () => output),
      ),
    );
    await tester.pump(1.seconds);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pump(1.seconds);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    for (var frame = 0; frame < 10; frame++) {
      await tester.pump(20.ms);
    }

    expect(output.ids, ["tick"], reason: "A should have turned the sound on");

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(
      output.disposed,
      isTrue,
      reason: "leaving the talk should let go of its audio",
    );
  });
}
