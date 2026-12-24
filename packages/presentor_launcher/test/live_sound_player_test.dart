import "package:flutter/services.dart";
import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/presentor_launcher.dart";
import "package:presentor_launcher/src/studio/live_sound_player.dart";

final _height = Signal.constant(0.0, debugLabel: "height");

class _Talk extends Slide {
  const _Talk();

  @override
  String get id => "Talk";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    for (final name in ["one", "two", "three", "four"]) {
      yield* ref.stage(name, (ref) sync* {
        yield* ref.beat("move", 400.ms, (time) => _height(1, time));
        yield* ref.beat("rest", 400.ms, (time) => _height(0, time));
      });
    }
  }
}

const _deck = Deck(
  title: "Talk",
  slides: [_Talk()],
  designSize: Size(320, 180),
);

class _Voice implements LiveVoice {
  _Voice(this.id, this.delay, this._time, {required this.loop});

  final String id;
  final Duration delay;
  final bool loop;
  final DateTime Function() _time;
  late DateTime _since = _time();
  Duration _before = Duration.zero;
  Duration? faded;
  bool paused = false;

  /// How far into its sound it is, below zero while it still waits.
  Duration get into =>
      _before - delay + (paused ? Duration.zero : _time().difference(_since));

  @override
  bool started = true;

  @override
  bool ended = false;

  @override
  void pause({Duration fade = Duration.zero}) {
    if (paused) return;
    _before += _time().difference(_since);
    paused = true;
  }

  @override
  void resume() {
    if (!paused) return;
    _since = _time();
    paused = false;
  }

  @override
  void stop({Duration fade = Duration.zero}) {
    faded = fade;
    ended = true;
  }
}

class _Output implements LiveSoundOutput {
  _Output(this._time);

  final DateTime Function() _time;
  final voices = <_Voice>[];
  bool disposed = false;

  List<String> get ids => [for (final voice in voices) voice.id];

  List<String> get playing => [
    for (final voice in voices)
      if (!voice.ended && !voice.paused) voice.id,
  ];

  _Voice operator [](String id) => voices.lastWhere((voice) => voice.id == id);

  @override
  Future<void> prepare(Iterable<PlacedClip> clips) async {}

  @override
  LiveVoice start(
    PlacedClip clip, {
    required Duration delay,
    bool loop = false,
  }) {
    final voice = _Voice(clip.clip.id, delay, _time, loop: loop);
    voices.add(voice);
    return voice;
  }

  @override
  Future<void> dispose() async => disposed = true;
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
  _Show(this.tester, List<StudioClip> clips, {LiveSoundChoice choice = _on})
    : layer = ValueNotifier(StudioLayer(Overrides.none, clips)),
      setting = LiveSoundSetting()..value = choice {
    player = LiveSoundPlayer(
      layer: layer,
      open: () {
        opened++;
        return output;
      },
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
    });
  }

  final WidgetTester tester;
  final ValueNotifier<StudioLayer> layer;
  final LiveSoundSetting setting;
  late final output = _Output(tester.binding.clock.now);
  final presentor = Presentor(signals: Signals(), slides: const [_Talk()]);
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

void main() {
  setUp(Playthrough.forgetShared);

  testWidgets("script effects overlap and stop with their own play", (
    tester,
  ) async {
    final show = _Show(tester, [_clip("bell", "Talk/four")]);
    await show.run(100.ms);
    final bell = cue(const SoundTrack("bell"));
    final scripts = show.presentor.scripts;
    final first = scripts.play(sequence([bell, wait(2.seconds)]));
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
    show.output["wait"].started = false;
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

  testWidgets("a review is silent and the return goes on from where every "
      "sound was", (tester) async {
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
    expect(show.output.playing, isEmpty, reason: "a review should be silent");
    await show.run(3.seconds);
    expect(show.output.playing, isEmpty, reason: "it should stay silent");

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
      into,
      reason: "every sound and wait should go on from where it was",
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
        into,
        reason: "look $look should not move the song on",
      );
      await show.run(200.ms);
    }
    expect(show.output.ids, ["song"], reason: "the song should start once");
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

  testWidgets("sound turned on in a review waits for the return", (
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
    expect(show.output.ids, isEmpty, reason: "a review should be silent");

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
