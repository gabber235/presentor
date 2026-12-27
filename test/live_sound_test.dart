import "package:flutter/gestures.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/quiz.dart";

class _Slide extends Slide with QuestionSlide {
  const _Slide({this.question});

  @override
  final Question? question;

  @override
  String get id => "_Slide";

  @override
  Widget build(BuildContext context) => const Secret(child: Text("slide"));

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {});
  }
}

class _Memory extends LiveSoundMemory {
  LiveSoundChoice? saved;

  @override
  LiveSoundChoice? read() => saved;

  @override
  void write(LiveSoundChoice choice) => saved = choice;
}

class _Sound extends LiveSound {
  @override
  final setting = LiveSoundSetting();

  @override
  final ValueNotifier<Set<LiveSoundPart>> offers = ValueNotifier(const {
    LiveSoundPart.effects,
    LiveSoundPart.music,
  });

  int followed = 0;

  @override
  VoidCallback follow(Presentor presentor) {
    followed++;
    return () => followed--;
  }
}

void main() {
  test("a choice reads back from its text", () {
    for (final choice in const [
      LiveSoundChoice(),
      LiveSoundChoice(on: true, parts: {LiveSoundPart.voice}),
      LiveSoundChoice(on: true, parts: {}),
    ]) {
      expect(
        LiveSoundChoice.parse("$choice"),
        choice,
        reason: "$choice should be remembered as it was",
      );
    }
    expect(
      LiveSoundChoice.parse("loud"),
      isNull,
      reason: "a text that is no choice should not be read as one",
    );
  });

  test("the mix survives muting, an old setting and a restart", () {
    const music = LiveSoundPart.music;
    final old = LiveSoundChoice.parse("on effects music")!;
    expect(
      old.volumeOf(music),
      100,
      reason: "existing talks keep their original volume",
    );
    final mix = old.withVolume(music, 48).withVolume(LiveSoundPart.voice, 130);
    final saved = mix.toggledPart(music).toggled();
    expect(
      LiveSoundChoice.parse("$saved")!.toggled().toggledPart(music),
      mix,
      reason: "muting should preserve every slider",
    );
    final memory = _Memory();
    LiveSoundSetting(memory: memory)
      ..adjustVolume(music, 73)
      ..dispose();
    expect(
      memory.saved?.volumeOf(music),
      73,
      reason: "closing during a drag should save the last volume",
    );
  });

  test("the setting is off at first and remembers what is chosen", () {
    final memory = _Memory();
    final setting = LiveSoundSetting(memory: memory);
    addTearDown(setting.dispose);

    expect(setting.value.on, isFalse, reason: "a talk should start silent");

    setting.value = setting.value.toggled();
    expect(
      LiveSoundSetting(memory: memory).value.on,
      isTrue,
      reason: "the next run should start with the sound on",
    );
  });

  testWidgets("Tab reaches the mixer and Escape gives control back", (
    tester,
  ) async {
    final sound = _Sound();
    await tester.pumpWidget(
      LiveSoundScope(
        sound: sound,
        child: MaterialApp(
          home: Builder(
            builder: (context) => const Deck(
              title: "Talk",
              slides: [_Slide()],
              designSize: Size(320, 180),
            ).build(context),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pump();
    final sliders = find.byType(Slider);
    for (var i = 0; i < 30 && sliders.evaluate().isEmpty; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.pump();
    }
    expect(
      sliders,
      findsNWidgets(3),
      reason: "Tab to the speaker opens the channels",
    );
    await tester.pump(4.seconds);
    for (var i = 0; i < 5; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final focus = FocusManager.instance.primaryFocus?.context;
      if (focus?.findAncestorWidgetOfExactType<Slider>() ==
          tester.widget<Slider>(sliders.first)) {
        break;
      }
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(
      sound.setting.value.volumeOf(LiveSoundPart.effects),
      lessThan(100),
      reason: "Left adjusts the focused volume",
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(sliders, findsNothing, reason: "Escape dismisses the mixer");
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pump();
    expect(
      sound.setting.value.on,
      isFalse,
      reason: "The presentation still receives shortcuts",
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("keys and dock buttons choose what plays", (tester) async {
    final sound = _Sound();
    await tester.pumpWidget(
      LiveSoundScope(
        sound: sound,
        child: MaterialApp(
          home: Builder(
            builder: (context) => const Deck(
              title: "Talk",
              slides: [_Slide()],
              designSize: Size(320, 180),
            ).build(context),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(sound.followed, 1, reason: "the presentation should be followed");

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(const Offset(400, 590));
    await tester.pump();
    await tester.pump(250.ms);
    final at = tester.getCenter(find.byIcon(Icons.volume_off_rounded));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pump();
    expect(sound.setting.value.on, isTrue, reason: "A should turn sound on");
    expect(
      tester.getCenter(find.byIcon(Icons.volume_up_rounded)),
      at,
      reason: "the speaker must not move when the sound comes on",
    );
    final effects = find.byIcon(Icons.graphic_eq_rounded);
    expect(
      effects,
      findsNothing,
      reason: "the main bar only needs the speaker",
    );
    await mouse.moveTo(at);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pump();
    await tester.pump(300.ms);
    expect(
      effects,
      findsOneWidget,
      reason: "The hovered speaker stays open across a quick off and on",
    );
    final panel = find
        .ancestor(of: effects, matching: find.byType(ChromeSurface))
        .first;
    expect(
      tester.getRect(panel).contains(at.translate(0, -60)),
      isTrue,
      reason: "the mixer should open directly above the speaker",
    );
    for (final icon in [
      Icons.graphic_eq_rounded,
      Icons.music_note_rounded,
      Icons.mic_none_rounded,
    ]) {
      final center = tester.getCenter(find.byIcon(icon));
      expect(
        center.dy,
        lessThan(at.dy - 48),
        reason: "the switches should sit outside the bar",
      );
    }
    await mouse.moveTo(at.translate(0, -30));
    await tester.pump(300.ms);
    await mouse.moveTo(tester.getCenter(effects));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pump();
    expect(
      effects,
      findsNothing,
      reason: "Switching off hides the hovered panel",
    );
    await tester.pump(50.ms);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pump();
    await tester.pump(3.seconds);
    expect(
      effects,
      findsOneWidget,
      reason: "The old timer cannot close a reopened panel under the pointer",
    );
    expect(
      tester
          .widget<AnimatedOpacity>(find.byKey(const ValueKey("presenter_dock")))
          .opacity,
      1,
      reason: "hovering over a switch must hold the dock open",
    );

    final sliders = find.descendant(of: panel, matching: find.byType(Slider));
    expect(sliders, findsNWidgets(3), reason: "each part gets a slider");
    expect(
      tester.widget<Slider>(sliders.last).onChanged,
      isNull,
      reason: "an unlinked voice cannot be adjusted",
    );
    await mouse.moveTo(tester.getCenter(sliders.at(1)));
    await mouse.down(tester.getCenter(sliders.at(1)));
    await tester.pump();
    expect(
      sound.setting.value.volumeOf(LiveSoundPart.music),
      75,
      reason: "the middle of the slider is 75 percent",
    );
    await mouse.moveTo(const Offset(799, 200));
    await tester.pump(3.seconds);
    expect(
      sliders,
      findsNWidgets(3),
      reason: "dragging past the edge must keep the mixer open",
    );
    await mouse.moveTo(tester.getCenter(sliders.at(1)));
    await mouse.up();
    await tester.pump();
    expect(
      sound.setting.value.volumeOf(LiveSoundPart.effects),
      100,
      reason: "the music slider leaves effects alone",
    );
    await tester.tap(find.text("75%"));
    await tester.pump();
    expect(
      sound.setting.value.volumeOf(LiveSoundPart.music),
      100,
      reason: "the percentage restores the original level",
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.keyU);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
    await tester.pump();
    expect(sound.setting.value.parts, {
      LiveSoundPart.effects,
      LiveSoundPart.voice,
    }, reason: "U should stop the music, and V do nothing without a voice");

    await tester.tap(effects);
    await tester.pump();
    expect(sound.setting.value.parts, {
      LiveSoundPart.voice,
    }, reason: "the dock's button should turn the effects off");
    sound.offers.value = const {LiveSoundPart.music};
    await tester.pump();
    await tester.tap(effects);
    await tester.pump();
    expect(sound.setting.value.parts, {
      LiveSoundPart.voice,
    }, reason: "an unlinked part must stay off");
    await mouse.moveTo(Offset.zero);
    await tester.pump(300.ms);
    expect(
      effects,
      findsNothing,
      reason: "leaving the controls should close the flyout",
    );
    await tester.pump(3.seconds);
    expect(
      tester
          .widget<AnimatedOpacity>(find.byKey(const ValueKey("presenter_dock")))
          .opacity,
      0,
      reason: "the dock should hide again after leaving the switches",
    );

    await tester.pumpWidget(const SizedBox());
    expect(sound.followed, 0, reason: "a closed talk should be let go of");
  });

  testWidgets("touch keeps the mixer open while a slider is held", (
    tester,
  ) async {
    final sound = _Sound();
    const deck = Deck(
      title: "Talk",
      slides: [_Slide()],
      designSize: Size(320, 180),
    );
    await tester.pumpWidget(
      LiveSoundScope(
        sound: sound,
        child: MaterialApp(home: Builder(builder: deck.build)),
      ),
    );
    await tester.pump();
    await tester.tapAt(const Offset(400, 590));
    await tester.pump();
    await tester.pump(250.ms);
    await tester.tap(find.byIcon(Icons.volume_off_rounded));
    await tester.pump();
    final music = find.byType(Slider).at(1);
    final drag = await tester.startGesture(tester.getCenter(music));
    await tester.pump(3.seconds);
    expect(
      music,
      findsOneWidget,
      reason: "a held slider should outlast the dock timer",
    );
    await drag.moveBy(const Offset(-25, 0));
    await drag.up();
    await tester.pump();
    expect(
      sound.setting.value.volumeOf(LiveSoundPart.music),
      lessThan(75),
      reason: "touch should keep adjusting after the timeout",
    );
    await tester.pump(2100.ms);
    expect(
      find.byType(Slider),
      findsNothing,
      reason: "the touch mixer should close after release",
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("a quiz keeps its marks and sound through a reveal", (
    tester,
  ) async {
    const player = Player("blue", color: Color(0xFF3E63DD));
    const deck = Deck(
      title: "Quiz",
      slides: [_Slide(question: Question())],
      extensions: [
        Quiz(players: [player]),
      ],
      secrets: true,
    );
    final hidden = find.byKey(const ValueKey("secret_block"));
    final sound = _Sound();
    await tester.pumpWidget(
      LiveSoundScope(
        sound: sound,
        child: MaterialApp(home: Builder(builder: deck.build)),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.pump();

    Future<void> reveal() async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump(16.ms);
    }

    await reveal();
    expect(
      hidden,
      findsOneWidget,
      reason: "sound and scoring should leave the reveal unconfirmed",
    );
    await reveal();
    expect(
      hidden,
      findsNothing,
      reason: "the second press should reveal the slide",
    );
    expect(
      find.text("slide"),
      findsOneWidget,
      reason: "the revealed slide should show its content",
    );
    final scores = tester.widget<ScoresScope>(find.byType(ScoresScope).first);
    expect(
      scores.scores.totalOf(player),
      1,
      reason: "the point should survive the reveal",
    );
    expect(
      sound.setting.value.on,
      isTrue,
      reason: "revealing the slide should leave sound on",
    );
    expect(sound.followed, 1, reason: "only one player should follow the deck");
    await tester.pumpWidget(const SizedBox());
  });
}
