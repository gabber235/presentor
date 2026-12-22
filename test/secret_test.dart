import "package:flutter/rendering.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A slide with an answer kept secret, a picture kept secret and a text of
/// its own that says whether the secrets are hidden.
class _Quiz extends Slide {
  const _Quiz();

  @override
  String get id => "quiz";

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {}

  @override
  Widget build(BuildContext context) => const _QuizPage();
}

class _QuizPage extends StatelessWidget {
  const _QuizPage();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Secret(child: Text("Paris")),
        const Secret.blurred(
          child: SizedBox(
            key: ValueKey("photo"),
            width: 300,
            height: 200,
            child: ColoredBox(color: Color(0xFF2B7A4B)),
          ),
        ),
        Text(SecretMode.hiddenOf(context) ? "answer hidden" : "answer shown"),
      ],
    );
  }
}

/// Counts its taps, to tell whether it kept its state.
class _Counter extends StatefulWidget {
  const _Counter();

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  var _count = 0;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: () => setState(() => _count++),
    child: Text("count $_count"),
  );
}

final _block = find.byKey(const ValueKey("secret_block"));
final _badge = find.byKey(const ValueKey("secret_blur"));
final _prompt = find.byKey(const ValueKey("reveal_secrets"));
final _lock = find.byKey(const ValueKey("secrets"), skipOffstage: false);

extension on WidgetTester {
  Future<void> present({bool secrets = true}) async {
    await pumpWidget(
      MaterialApp(
        home: Presentation(
          slides: const [_Quiz()],
          secrets: secrets,
          positionMemory: PositionMemory.none,
          scoreMemory: ScoreMemory.none,
        ),
      ),
    );
    await pump();
  }

  Future<void> pressShiftH() async {
    await sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await sendKeyEvent(LogicalKeyboardKey.keyH);
    await sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await pump(16.ms);
  }

  bool get blurred => any(
    find.descendant(
      of: find.ancestor(
        of: find.byKey(const ValueKey("photo")),
        matching: find.byType(Secret),
      ),
      matching: _badge,
    ),
  );

  Future<void> show(Widget child, {bool? hidden}) => pumpWidget(
    MaterialApp(
      home: Center(
        child: hidden == null
            ? child
            : SecretMode(hidden: hidden, child: child),
      ),
    ),
  );
}

void main() {
  group("a secret", () {
    testWidgets("is hidden without a secret mode around it", (tester) async {
      await tester.show(const Secret(child: Text("Paris")));

      expect(
        _block,
        findsOneWidget,
        reason: "a secret should be safe by default, as in a still",
      );
      expect(
        find.bySemanticsLabel("Paris"),
        findsNothing,
        reason: "a screen reader should not read a hidden answer out",
      );
    });

    testWidgets("shows its content where secrets are shown", (tester) async {
      await tester.show(const Secret(child: Text("Paris")), hidden: false);

      expect(
        _block,
        findsNothing,
        reason: "a shown secret should have no stand-in",
      );
      expect(
        find.text("Paris"),
        findsOneWidget,
        reason: "a shown secret should show its content",
      );
    });

    testWidgets("keeps the size of its content while hidden", (tester) async {
      const answer = Text("Paris", key: ValueKey("answer"));
      await tester.show(const Secret(child: answer), hidden: false);
      final shown = tester.getSize(find.byType(Secret));
      await tester.show(const Secret(child: answer), hidden: true);

      expect(
        tester.getSize(find.byType(Secret)),
        equals(shown),
        reason: "hiding an answer should not move the rest of the slide",
      );
      expect(
        tester.getSize(_block),
        equals(shown),
        reason: "the block should cover the answer exactly",
      );
    });

    testWidgets("blurs a picture with a lock mark while hidden", (
      tester,
    ) async {
      await tester.show(const _QuizPage(), hidden: true);

      expect(
        tester.blurred,
        isTrue,
        reason: "a hidden picture should be blurred",
      );
      expect(
        _badge,
        findsOneWidget,
        reason: "a hidden picture should carry a lock mark",
      );
      expect(
        tester.layers.whereType<ImageFilterLayer>(),
        isNotEmpty,
        reason: "a hidden picture should be drawn through a blur",
      );
      expect(
        find.text("answer hidden"),
        findsOneWidget,
        reason: "a slide should read whether its secrets are hidden",
      );

      await tester.show(const _QuizPage(), hidden: false);

      expect(
        tester.blurred,
        isFalse,
        reason: "a shown picture should be sharp",
      );
      expect(
        tester.layers.whereType<ImageFilterLayer>(),
        isEmpty,
        reason: "a shown picture should be drawn as it is",
      );
      expect(
        find.text("answer shown"),
        findsOneWidget,
        reason: "a slide should hear that its secrets are shown",
      );
    });

    testWidgets("keeps the state of its content when revealed", (tester) async {
      await tester.show(const Secret.blurred(child: _Counter()), hidden: true);
      await tester.show(const Secret.blurred(child: _Counter()), hidden: false);
      await tester.tap(find.byType(_Counter));
      await tester.pump();
      await tester.show(const Secret.blurred(child: _Counter()), hidden: true);
      await tester.show(const Secret.blurred(child: _Counter()), hidden: false);

      expect(
        find.text("count 1"),
        findsOneWidget,
        reason: "a video behind a secret should play on when it is revealed",
      );
    });

    testWidgets("blurs the face of a player", (tester) async {
      await tester.show(
        const PlayerFace(
          player: Player(
            "red",
            color: Color(0xFFE5484D),
            faces: [AssetImage("faces/red.png")],
          ),
          size: 320,
        ),
        hidden: true,
      );

      expect(
        _badge,
        findsOneWidget,
        reason: "a face is a secret like any picture",
      );
    });
  });

  group("a deck with secrets", () {
    testWidgets("hides them when it starts", (tester) async {
      await tester.present();

      expect(_block, findsOneWidget, reason: "the answer should start hidden");
      expect(tester.blurred, isTrue, reason: "the photo should start blurred");
      expect(
        tester.widget<DockButton>(_lock).active,
        isTrue,
        reason: "the dock should show a lit lock while secrets are hidden",
      );
    });

    testWidgets("reveals them on a second Shift + H", (tester) async {
      await tester.present();

      await tester.pressShiftH();

      expect(
        _prompt,
        findsOneWidget,
        reason: "the first press should ask to press again",
      );
      expect(_block, findsOneWidget, reason: "one press should reveal nothing");

      await tester.pressShiftH();

      expect(_prompt, findsNothing, reason: "the question should be answered");
      expect(_block, findsNothing, reason: "the answer should show");
      expect(tester.blurred, isFalse, reason: "the photo should be sharp");
      expect(
        tester.widget<DockButton>(_lock).active,
        isFalse,
        reason: "the lock should go out once the secrets show",
      );

      await tester.pressShiftH();

      expect(
        _block,
        findsOneWidget,
        reason: "one press should hide the secrets again",
      );
    });

    testWidgets("forgets a single press after a few seconds", (tester) async {
      await tester.present();

      await tester.pressShiftH();
      await tester.pump(4.seconds);
      await tester.pressShiftH();

      expect(
        _block,
        findsOneWidget,
        reason: "two presses far apart should not reveal the secrets",
      );
      expect(
        _prompt,
        findsOneWidget,
        reason: "the late press should ask again",
      );
    });

    testWidgets("keeps them hidden in the overview once revealed", (
      tester,
    ) async {
      await tester.present();
      await tester.pressShiftH();
      await tester.pressShiftH();

      await tester.sendKeyEvent(LogicalKeyboardKey.keyO);
      await tester.pump(1.seconds);

      expect(
        find.descendant(of: find.byType(SlidePicture), matching: _block),
        findsOneWidget,
        reason: "the overview shows slides the room has not reached yet",
      );
    });

    testWidgets("keeps the signal values away while hidden", (tester) async {
      await tester.present();

      await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
      await tester.pump(1.seconds);

      expect(
        find.byType(DebugHud),
        findsNothing,
        reason: "a signal can hold an answer, and H is one Shift away",
      );
    });

    testWidgets("draws them hidden in a still", (tester) async {
      const deck = Deck(title: "Quiz", slides: [_Quiz()], secrets: true);
      await tester.pumpWidget(
        MaterialApp(home: Builder(builder: (c) => deck.buildSlide(c, 0))),
      );

      expect(_block, findsOneWidget, reason: "a still should keep secrets");

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) => deck.copyWith(secrets: false).buildSlide(c, 0),
          ),
        ),
      );

      expect(
        _block,
        findsNothing,
        reason: "the deck with its secrets off should draw them as they are",
      );
    });
  });

  group("a deck without secrets", () {
    testWidgets("shows them and ignores Shift + H", (tester) async {
      await tester.present(secrets: false);

      expect(_block, findsNothing, reason: "the answer should show");
      expect(tester.blurred, isFalse, reason: "the photo should be sharp");
      expect(_lock, findsNothing, reason: "the dock should show no lock");

      await tester.pressShiftH();

      expect(_prompt, findsNothing, reason: "there is nothing to reveal");
    });

    testWidgets("shows them in a still", (tester) async {
      const deck = Deck(title: "Quiz", slides: [_Quiz()]);
      await tester.pumpWidget(
        MaterialApp(home: Builder(builder: (c) => deck.buildSlide(c, 0))),
      );

      expect(_block, findsNothing, reason: "a deck without secrets has none");
    });
  });

  testWidgets("the presenter view shows a lock while secrets are hidden", (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1440, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final presentor = Presentor(signals: Signals(), slides: const [_Quiz()]);
    addTearDown(presentor.dispose);
    final secrets = SecretSwitch();
    addTearDown(secrets.dispose);
    var asked = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: SecretMode(
          hidden: true,
          control: secrets,
          child: Actions(
            actions: {
              ToggleSecrets: CallbackAction<ToggleSecrets>(
                onInvoke: (intent) => asked++,
              ),
            },
            child: PresentationData(
              presentor: presentor,
              signals: presentor.signals,
              child: PresenterView(
                presentor: presentor,
                canvasSize: const Size(1920, 1080),
                audience: const AudienceView(
                  asking: "Press Shift + H again to reveal every secret",
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(
      find.text("Press Shift + H again to reveal every secret"),
      findsOneWidget,
      reason: "the presenter should see what a second press does",
    );
    await tester.tap(find.byKey(const ValueKey("secrets_hidden")));
    expect(
      asked,
      equals(1),
      reason: "a click on the lock should ask to reveal, as Shift + H does",
    );

    secrets.reveal();
    await tester.pump();

    expect(
      find.byKey(const ValueKey("secrets_hidden")),
      findsNothing,
      reason: "the lock should go once the secrets show",
    );
  });
}
