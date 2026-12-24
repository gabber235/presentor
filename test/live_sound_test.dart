import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

class _Slide extends Slide {
  const _Slide({this.question});

  @override
  final Question? question;

  @override
  String get id => "_Slide";

  @override
  Widget build(BuildContext context) => const Secret(child: Text("slide"));

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {});
  }
}

class _Memory extends LiveSoundMemory {
  LiveSoundChoice? saved;

  @override
  LiveSoundChoice? read() => saved;

  @override
  void write(LiveSoundChoice choice) => saved = choice;
}

class _Sound implements LiveSound {
  @override
  final setting = LiveSoundSetting();

  @override
  final offers = ValueNotifier(const {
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

    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pump();
    expect(sound.setting.value.on, isTrue, reason: "A should turn sound on");

    await tester.sendKeyEvent(LogicalKeyboardKey.keyU);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
    await tester.pump();
    expect(sound.setting.value.parts, {
      LiveSoundPart.effects,
    }, reason: "U should stop the music, and V do nothing without a voice");

    await tester.tap(find.byIcon(Icons.graphic_eq_rounded));
    await tester.pump();
    expect(
      sound.setting.value.parts,
      isEmpty,
      reason: "the dock's button should turn the effects off",
    );

    await tester.pumpWidget(const SizedBox());
    expect(sound.followed, 0, reason: "a closed talk should be let go of");
  });

  testWidgets("a quiz keeps its marks and sound through a reveal", (
    tester,
  ) async {
    const player = Player("blue", color: Color(0xFF3E63DD));
    const deck = Deck(
      title: "Quiz",
      slides: [_Slide(question: Question())],
      players: [player],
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
