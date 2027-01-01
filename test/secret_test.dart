import "dart:math" as math;

import "package:flutter/rendering.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/quiz.dart";
import "package:presentor_test/presentor_test.dart";

/// A slide with an answer kept secret, a picture kept secret and a text of
/// its own that says whether the secrets are hidden.
class _Quiz extends Slide {
  const _Quiz();

  @override
  String get id => "quiz";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {}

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

/// A picture of black and white squares, some of them small.
class _Checks extends CustomPainter {
  const _Checks();

  @override
  void paint(Canvas canvas, Size size) {
    const side = 25.0;
    for (var y = 0; y * side < size.height; y++) {
      for (var x = 0; x * side < size.width; x++) {
        canvas.drawRect(
          Offset(x * side, y * side) & const Size.square(side),
          Paint()
            ..color = (x + y).isEven
                ? const Color(0xFF000000)
                : const Color(0xFFFFFFFF),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Checks oldDelegate) => false;
}

extension on Color {
  double distanceTo(Color other) => [
    (r - other.r).abs(),
    (g - other.g).abs(),
    (b - other.b).abs(),
  ].reduce(math.max);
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
          extensions: [Quiz(players: const [], memory: ScoreMemory.none)],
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

  /// The colours at a grid of spots on a hidden picture that is turned and
  /// shifted on the page, each spot fixed to the picture.
  Future<List<Color>> colorsOfMoved({
    required double turn,
    required double shift,
  }) async {
    const page = ValueKey("page");
    const size = Size(300, 200);
    final move = Matrix4.translationValues(80 + shift, 90, 0)..rotateZ(turn);
    await pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(
          key: page,
          child: Align(
            alignment: Alignment.topLeft,
            child: Transform(
              transform: move,
              child: const SecretMode(
                hidden: true,
                child: Secret.blurred(
                  child: CustomPaint(size: size, painter: _Checks()),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final boundary = renderObject<RenderRepaintBoundary>(find.byKey(page));
    return (await runAsync(() async {
      final image = await boundary.toImage();
      final bytes = (await image.toByteData())!;
      final width = image.width;
      image.dispose();
      return [
        for (final x in const [4.0, 60.0, 110.0, 190.0, 240.0, 296.0])
          for (final y in const [4.0, 50.0, 150.0, 196.0])
            () {
              final at = MatrixUtils.transformPoint(move, Offset(x, y));
              final pixel = (at.dy.round() * width + at.dx.round()) * 4;
              return Color.fromARGB(
                bytes.getUint8(pixel + 3),
                bytes.getUint8(pixel),
                bytes.getUint8(pixel + 1),
                bytes.getUint8(pixel + 2),
              );
            }(),
      ];
    }))!;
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
  setUpAll(loadAppFonts);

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

    test("stands in for a text with as many words of the same length", () {
      const answer = 'The "Eiffel Tower", PARIS, is 330 m high!';
      final standIn = answer.standIn;
      List<int> lengths(String text) => [
        for (final word in text.split(" ")) word.length,
      ];
      expect(
        lengths(standIn),
        equals(lengths(answer)),
        reason: "the slide should look as full as with the answer",
      );
      expect(
        standIn,
        allOf(contains(" 000 "), endsWith("!"), startsWith("S")),
        reason: "numbers, capitals and punctuation should keep their shape",
      );
      expect(
        ["Eiffel", "Tower", "PARIS", "330", "high"].where(standIn.contains),
        isEmpty,
        reason: "no word of the answer may be left",
      );
      expect(
        "Paris \u{1F5FC}".standIn,
        isNot(contains("\u{1F5FC}")),
        reason: "an emoji can give the answer away too",
      );
    });

    testWidgets("a text shows neutral words of the same size", (tester) async {
      Future<List<int>> pixels({
        required bool hidden,
        Color color = const Color(0xFF000000),
      }) async {
        await tester.show(
          RepaintBoundary(
            key: const ValueKey("page"),
            child: Secret.text(
              "Paris by night",
              style: TextStyle(fontFamily: ibmPlexSansFamily, color: color),
            ),
          ),
          hidden: hidden,
        );
        final page = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey("page")),
        );
        return (await tester.runAsync(() async {
          final image = await page.toImage();
          final bytes = await image.toByteData();
          image.dispose();
          return bytes!.buffer.asUint8List();
        }))!;
      }

      final real = await pixels(hidden: false);
      final size = tester.getSize(find.byType(Secret));
      expect(
        find.semantics.byLabel("Paris by night"),
        findsOneWidget,
        reason: "a shown text should be read out",
      );
      final neutral = await pixels(hidden: true);
      expect(
        tester.getSize(find.byType(Secret)),
        equals(size),
        reason: "the reveal should move nothing",
      );
      expect(
        neutral.any((channel) => channel != 0),
        isTrue,
        reason: "words should stand in for the answer",
      );
      expect(neutral, isNot(equals(real)), reason: "and not the real ones");
      expect(_block, findsNothing, reason: "words need no block over them");
      expect(
        await pixels(hidden: true, color: const Color(0xFF3E63DD)),
        isNot(equals(neutral)),
        reason: "the words should follow the colour of the text",
      );
      expect(
        find.semantics.byLabel("Paris by night"),
        findsNothing,
        reason: "a screen reader should not read a hidden answer out",
      );
    });

    testWidgets("has no cover before its content comes up", (tester) async {
      double strengthOf(Finder cover) => tester
          .widget<Opacity>(
            find.ancestor(of: cover, matching: find.byType(Opacity)).first,
          )
          .opacity;
      for (final (shown, strength) in [(0.0, 0.0), (0.5, 0.5), (1.0, 1.0)]) {
        await tester.show(
          Secret(shown: shown, child: const Text("Paris")),
          hidden: true,
        );
        expect(
          strengthOf(_block),
          equals(strength),
          reason: "the block should come up with the answer, now at $shown",
        );
      }
      await tester.show(
        const Secret(shown: 0, child: SizedBox(width: 9, height: 9)),
        hidden: true,
      );
      expect(
        find.bySemanticsLabel("Hidden"),
        findsNothing,
        reason: "nothing is on the slide yet to read out",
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
        find.text("answer shown"),
        findsOneWidget,
        reason: "a slide should hear that its secrets are shown",
      );
    });

    testWidgets("keeps its colours still while a hidden picture moves", (
      tester,
    ) async {
      final before = await tester.colorsOfMoved(turn: 0.02, shift: 0);
      expect(
        tester.layers.whereType<ImageFilterLayer>(),
        isEmpty,
        reason: "a blur worked out on the screen changes with every move",
      );
      for (final (turn, shift) in [(0.023, 0.4), (0.031, 3.7), (0.05, 11.2)]) {
        final after = await tester.colorsOfMoved(turn: turn, shift: shift);
        for (final (index, color) in after.indexed) {
          expect(
            color.distanceTo(before[index]),
            lessThan(0.02),
            reason:
                "spot $index should not flicker as the picture turns to $turn",
          );
        }
      }
    });

    testWidgets("leaves no shape of a hidden picture", (tester) async {
      final colors = await tester.colorsOfMoved(turn: 0, shift: 0);

      for (final color in colors) {
        expect(
          color.distanceTo(colors.first),
          lessThan(0.25),
          reason: "a black and white picture should melt into greys",
        );
      }
    });

    testWidgets("follows a hidden video and rests once it is revealed", (
      tester,
    ) async {
      const video = Secret.blurred(
        child: SizedBox(width: 160, height: 90, child: Texture(textureId: 7)),
      );
      await tester.show(video, hidden: true);
      await tester.pump(16.ms);

      expect(
        tester.binding.transientCallbackCount,
        equals(1),
        reason: "a video draws new frames without a repaint of its own",
      );

      await tester.show(video, hidden: false);

      expect(
        tester.binding.transientCallbackCount,
        isZero,
        reason: "a shown video should need no redraw from the blur",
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
                audience: AudienceView(
                  asking: PendingConfirmation(
                    operation: "reveal_secrets",
                    question: "Reveal every secret?",
                    publicQuestion: "Reveal every secret?",
                    keys: const ["Shift", "H"],
                    again: "again to reveal",
                    presentor: presentor,
                    onConfirmed: secrets.reveal,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(
      find.text("Reveal every secret?"),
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
