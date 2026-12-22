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
  _Voice(this.id, this.delay, {required this.loop});

  final String id;
  final Duration delay;
  final bool loop;
  Duration? faded;

  @override
  bool started = true;

  @override
  bool ended = false;

  @override
  void stop({Duration fade = Duration.zero}) {
    faded = fade;
    ended = true;
  }
}

class _Output implements LiveSoundOutput {
  final voices = <_Voice>[];
  bool disposed = false;

  List<String> get ids => [for (final voice in voices) voice.id];

  List<String> get playing => [
    for (final voice in voices)
      if (!voice.ended) voice.id,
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
    final voice = _Voice(clip.clip.id, delay, loop: loop);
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
  final output = _Output();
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
      show.output["two"].faded,
      LiveSoundPlayer.leave,
      reason: "the sound of the stage it left should fade",
    );

    show.presentor.jumpTo(const PresentationPosition(0, 3));
    await show.run(300.ms);
    expect(show.output.ids, [
      "one",
      "two",
    ], reason: "a jump should start no sound either");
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
    final output = _Output();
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
