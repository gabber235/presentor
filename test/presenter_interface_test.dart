import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/quiz.dart";

class _Page extends Slide {
  const _Page(this.id, {this.child = const SizedBox()});

  @override
  final String id;
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(child: child);

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {});
    yield ref.stage("two", (ref) sync* {});
  }
}

const _keyG = SingleActivator(LogicalKeyboardKey.keyG);

final _blank = find.byKey(const ValueKey("blank_screen"));

extension on WidgetTester {
  void _useWindow() {
    view
      ..physicalSize = const Size(1440, 900)
      ..devicePixelRatio = 1;
    addTearDown(view.reset);
  }

  /// Runs a presentation of [slides] with the tools of [interface].
  Future<Presentor> present(
    PresenterInterface interface, {
    List<Slide> slides = const [_Page("one"), _Page("two")],
  }) async {
    _useWindow();
    await pumpWidget(
      MaterialApp(
        home: PresenterInterfaceScope(
          interface: interface,
          child: Presentation(
            slides: slides,
            positionMemory: PositionMemory.none,
            extensions: [Quiz(players: const [], memory: ScoreMemory.none)],
          ),
        ),
      ),
    );
    await pump();
    return Presentation.maybePresentorOf(
      element(find.byType(PresentedSlides)),
    )!;
  }

  /// Shows the presenter view with the presentation's own handling of keys
  /// and buttons around it, as the presenter's window has.
  Future<void> openPresenterView(PresenterInterface interface) async {
    _useWindow();
    final presentor = Presentor(
      signals: Signals(),
      slides: const [_Page("one"), _Page("two")],
    );
    addTearDown(presentor.dispose);
    await pumpWidget(
      MaterialApp(
        home: PresenterInterfaceScope(
          interface: interface,
          child: PresentationData(
            presentor: presentor,
            signals: presentor.signals,
            child: Scaffold(
              body: Interaction(
                presentor: presentor,
                child: PresenterView(
                  presentor: presentor,
                  canvasSize: const Size(1920, 1080),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await pump();
  }

  /// Pumps a presenter view on its own that lays itself out with [layout]
  /// and asks the question it returns, keeping what the view answers.
  Future<PendingConfirmation> pumpView(
    WidgetBuilder layout, {
    List<Intent>? answers,
  }) async {
    _useWindow();
    final presentor = Presentor(
      signals: Signals(),
      slides: const [_Page("one"), _Page("two")],
    );
    addTearDown(presentor.dispose);
    final asking = PendingConfirmation(
      operation: "win",
      question: "Give red the win?",
      publicQuestion: "Are you sure?",
      keys: const [],
      again: "again to confirm",
      presentor: presentor,
      onConfirmed: () {},
    );
    await pumpWidget(
      MaterialApp(
        home: Actions(
          actions: {
            ConfirmPending: CallbackAction<ConfirmPending>(
              onInvoke: (intent) => answers?.add(intent),
            ),
          },
          child: PresentationData(
            presentor: presentor,
            signals: presentor.signals,
            child: PresenterInterfaceScope(
              interface: PresenterInterface(layout: layout),
              child: PresenterView(
                presentor: presentor,
                canvasSize: const Size(1920, 1080),
                audience: AudienceView(asking: asking),
              ),
            ),
          ),
        ),
      ),
    );
    await pump();
    return asking;
  }

  Future<void> pressKey(LogicalKeyboardKey key) async {
    await sendKeyEvent(key);
    await pump(16.ms);
    await pump(16.ms);
  }
}

PresenterAction _action({
  required void Function(Presentor) onInvoke,
  String id = "spin",
  List<SingleActivator> shortcuts = const [_keyG],
  bool Function(Presentor)? isAvailable,
  String? confirmation,
}) => PresenterAction(
  id: id,
  label: "Spin the wheel",
  icon: Icons.casino_rounded,
  shortcuts: shortcuts,
  isAvailable: isAvailable ?? (_) => true,
  confirmation: confirmation,
  onInvoke: onInvoke,
);

void main() {
  group("a presenter action", () {
    testWidgets("gets the running presentor from its shortcut", (tester) async {
      final calls = <Presentor>[];
      final presentor = await tester.present(
        PresenterInterface(actions: [_action(onInvoke: calls.add)]),
      );

      await tester.pressKey(LogicalKeyboardKey.keyG);

      expect(
        calls,
        equals([presentor]),
        reason: "one press should do the action once, on this presentation",
      );
    });

    testWidgets("does the same from its button", (tester) async {
      var calls = 0;
      await tester.openPresenterView(
        PresenterInterface(actions: [_action(onInvoke: (_) => calls++)]),
      );

      expect(
        find.widgetWithText(PresenterActionButton, "G"),
        findsOneWidget,
        reason: "the button should show its key",
      );
      await tester.tap(find.text("Spin the wheel"));

      expect(calls, equals(1), reason: "a click should do what the key does");
    });

    testWidgets("rests while it is not available", (tester) async {
      var calls = 0;
      var open = false;
      await tester.openPresenterView(
        PresenterInterface(
          actions: [
            _action(onInvoke: (_) => calls++, isAvailable: (_) => open),
          ],
        ),
      );

      await tester.pressKey(LogicalKeyboardKey.keyG);
      await tester.tap(find.text("Spin the wheel"), warnIfMissed: false);
      expect(calls, isZero, reason: "a closed round should take no action");

      open = true;
      await tester.pump(16.ms);
      await tester.pump(16.ms);
      await tester.tap(find.text("Spin the wheel"));
      expect(
        calls,
        equals(1),
        reason: "the button should wake by itself once the round opens",
      );
    });

    testWidgets("is checked when it is accepted, not when it was drawn", (
      tester,
    ) async {
      var calls = 0;
      var open = true;
      await tester.openPresenterView(
        PresenterInterface(
          actions: [
            _action(onInvoke: (_) => calls++, isAvailable: (_) => open),
          ],
        ),
      );

      open = false;
      await tester.tap(find.text("Spin the wheel"));

      expect(calls, isZero, reason: "a stale button should do nothing");
    });

    testWidgets("only lifts a blank screen while one is up", (tester) async {
      var calls = 0;
      await tester.present(
        PresenterInterface(actions: [_action(onInvoke: (_) => calls++)]),
      );
      await tester.pressKey(LogicalKeyboardKey.keyB);
      await tester.pressKey(LogicalKeyboardKey.keyG);

      expect(_blank, findsNothing, reason: "any key should show the slides");
      expect(calls, isZero, reason: "that key should do nothing else");
    });

    testWidgets("takes a digit only while it is available", (tester) async {
      var calls = 0;
      var open = true;
      await tester.present(
        PresenterInterface(
          actions: [
            _action(
              onInvoke: (_) => calls++,
              shortcuts: const [SingleActivator(LogicalKeyboardKey.digit1)],
              isAvailable: (_) => open,
            ),
          ],
        ),
      );

      await tester.pressKey(LogicalKeyboardKey.digit1);
      expect(calls, equals(1), reason: "the digit should do the action");
      expect(
        find.byKey(const ValueKey("slide_number")),
        findsNothing,
        reason: "a digit that was used should type no slide number",
      );

      open = false;
      await tester.pressKey(LogicalKeyboardKey.digit1);
      expect(
        find.byKey(const ValueKey("slide_number")),
        findsOneWidget,
        reason: "the digit should type a slide number again",
      );
      await tester.pressKey(LogicalKeyboardKey.escape);
    });

    testWidgets("cannot take a key of the presentation", (tester) async {
      var calls = 0;
      final presentor = await tester.present(
        PresenterInterface(
          actions: [
            _action(
              onInvoke: (_) => calls++,
              shortcuts: const [SingleActivator(LogicalKeyboardKey.space)],
            ),
          ],
        ),
      );
      expect(
        tester.takeException().toString(),
        contains("Space"),
        reason: "the author should hear which key is taken",
      );

      await tester.pressKey(LogicalKeyboardKey.space);
      expect(calls, isZero, reason: "Space belongs to the clicker");
      expect(
        presentor.position.value,
        equals(const PresentationPosition(0, 1)),
        reason: "Space should still move on",
      );
    });
  });

  test("the first of two actions keeps a key both want", () {
    final first = _action(onInvoke: (_) {});
    final second = _action(id: "second", onInvoke: (_) {});
    final interface = PresenterInterface(actions: [first, second]);

    expect(
      interface.shortcutsOf(first),
      equals([_keyG]),
      reason: "the first action should get its key",
    );
    expect(
      interface.shortcutsOf(second),
      isEmpty,
      reason: "one press should never do two things",
    );
    expect(
      interface.conflicts,
      hasLength(1),
      reason: "the second action should be reported",
    );
  });

  group("an action that asks first", () {
    late int calls;
    late bool open;
    late PresenterInterface interface;
    final confirm = find.text("Confirm");

    setUp(() {
      calls = 0;
      open = true;
      interface = PresenterInterface(
        actions: [
          _action(
            onInvoke: (_) => calls++,
            isAvailable: (_) => open,
            confirmation: "Give red the win?",
          ),
        ],
      );
    });

    testWidgets("waits for a second press and hides what it is about", (
      tester,
    ) async {
      await tester.present(interface);
      await tester.pressKey(LogicalKeyboardKey.keyG);

      expect(calls, isZero, reason: "one press should only ask");
      expect(
        find.text("Are you sure?"),
        findsOneWidget,
        reason: "the screen should ask without giving the question away",
      );
      expect(
        find.text("Give red the win?"),
        findsNothing,
        reason: "the audience may read along on a single screen",
      );

      await tester.pressKey(LogicalKeyboardKey.keyG);
      expect(calls, equals(1), reason: "the second press should do it once");
      expect(confirm, findsNothing, reason: "the question should be gone");
    });

    testWidgets("can be answered or cancelled with its buttons", (
      tester,
    ) async {
      await tester.present(interface);
      await tester.pressKey(LogicalKeyboardKey.keyG);
      await tester.pump(300.ms);
      await tester.tap(find.text("Cancel"));
      await tester.pump();
      expect(confirm, findsNothing, reason: "Cancel should take it away");

      await tester.pressKey(LogicalKeyboardKey.keyG);
      await tester.pressKey(LogicalKeyboardKey.escape);
      expect(confirm, findsNothing, reason: "Escape should take it away too");
      expect(calls, isZero, reason: "a cancelled question should do nothing");

      await tester.pressKey(LogicalKeyboardKey.keyG);
      await tester.pump(300.ms);
      await tester.tap(confirm);
      expect(calls, equals(1), reason: "Confirm should do it");
    });

    testWidgets("forgets the question on another step", (tester) async {
      await tester.present(interface);
      await tester.pressKey(LogicalKeyboardKey.keyG);
      await tester.pressKey(LogicalKeyboardKey.arrowRight);
      await tester.pressKey(LogicalKeyboardKey.keyG);

      expect(
        calls,
        isZero,
        reason: "a press on a new step should not answer the old question",
      );
      expect(confirm, findsOneWidget, reason: "it should ask anew");
    });

    testWidgets("checks again when it is confirmed", (tester) async {
      await tester.present(interface);
      await tester.pressKey(LogicalKeyboardKey.keyG);
      open = false;
      await tester.pump(300.ms);
      await tester.tap(confirm);

      expect(calls, isZero, reason: "the round closed while it was asked");
    });

    testWidgets("cannot be confirmed by the reply to an older question", (
      tester,
    ) async {
      await tester.present(interface);
      await tester.pressKey(LogicalKeyboardKey.keyG);
      final old = tester
          .widget<ConfirmationPrompt>(find.byType(ConfirmationPrompt))
          .pending;
      await tester.pressKey(LogicalKeyboardKey.escape);
      await tester.pressKey(LogicalKeyboardKey.keyG);

      Actions.invoke(
        tester.element(find.byType(ConfirmationPrompt)),
        ConfirmPending(old),
      );

      expect(calls, isZero, reason: "a late reply answers its own question");
    });
  });

  group("the presenter view", () {
    testWidgets("shows the panels of the deck and nothing on the dock", (
      tester,
    ) async {
      final interface = PresenterInterface(
        actions: [_action(onInvoke: (_) {})],
        panels: [
          PresenterPanel(
            title: "Standings",
            builder: (context) =>
                Text("slide ${PresenterScene.of(context).slide}"),
          ),
        ],
      );
      await tester.openPresenterView(interface);

      expect(
        find.text("Standings"),
        findsOneWidget,
        reason: "the panel should have its title",
      );
      expect(
        find.text("slide 0"),
        findsOneWidget,
        reason: "a panel should read the presentation",
      );
      expect(
        find.byType(PresenterNotes),
        findsOneWidget,
        reason: "panels should add to the view, not replace it",
      );

      await tester.present(interface);
      expect(
        find.text("Spin the wheel", skipOffstage: false),
        findsNothing,
        reason: "the audience should not see the presenter's actions",
      );
    });

    testWidgets("offers the way back from a review", (tester) async {
      await tester.openPresenterView(PresenterInterface.standard);
      final presentor = tester
          .widget<PresenterView>(find.byType(PresenterView))
          .presentor;
      await tester.pressKey(LogicalKeyboardKey.arrowRight);
      await tester.pressKey(LogicalKeyboardKey.arrowRight);
      final back = find.byKey(const ValueKey("return_to_live"));
      expect(back, findsNothing, reason: "the talk is live");

      await tester.pressKey(LogicalKeyboardKey.arrowLeft);
      expect(
        find.text("Reviewing. Return to slide 2, step 1"),
        findsOneWidget,
        reason: "the presenter should see where the talk was left",
      );
      await tester.tap(back);
      await tester.pump(16.ms);
      expect(
        presentor.position.value,
        equals(const PresentationPosition(1)),
        reason: "the pill should return to the live step",
      );

      await tester.pressKey(LogicalKeyboardKey.arrowLeft);
      await tester.pressKey(LogicalKeyboardKey.keyR);
      expect(
        presentor.position.value,
        equals(const PresentationPosition(1)),
        reason: "R should do what the pill does",
      );
      expect(back, findsNothing, reason: "the review is over");
    });

    testWidgets("plays a step again and leaves the live place", (tester) async {
      await tester.openPresenterView(PresenterInterface.standard);
      final presentor = tester
          .widget<PresenterView>(find.byType(PresenterView))
          .presentor;
      await tester.pressKey(LogicalKeyboardKey.arrowRight);
      await tester.pressKey(LogicalKeyboardKey.arrowLeft);
      await tester.tap(
        find.descendant(
          of: find.byType(PresenterToolbar),
          matching: find.byIcon(Icons.replay_rounded),
        ),
      );
      await tester.pump(16.ms);

      expect(
        presentor.position.value,
        equals(PresentationPosition.start),
        reason: "the step shown should play again",
      );
      expect(
        presentor.parked.value,
        isNull,
        reason: "the talk should go on from the step played again",
      );
    });

    testWidgets("keeps the question over a layout of its own", (tester) async {
      final answers = <Intent>[];
      final asking = await tester.pumpView(
        (context) => const Center(child: Text("My layout")),
        answers: answers,
      );

      expect(
        find.byType(DefaultPresenterLayout),
        findsNothing,
        reason: "the layout of the deck should take the whole view",
      );
      expect(
        find.text("My layout"),
        findsOneWidget,
        reason: "the layout of the deck should show",
      );
      await tester.tap(find.text("Confirm"));
      expect(
        answers.single,
        isA<ConfirmPending>().having(
          (intent) => intent.pending,
          "pending",
          same(asking),
        ),
        reason: "a layout without a dock should still get to answer",
      );
    });

    testWidgets("lets a layout place the parts of the default one", (
      tester,
    ) async {
      await tester.pumpView(
        (context) => const Column(
          children: [
            Row(children: [PresenterClock(), Spacer(), PresenterToolbar()]),
            Row(
              children: [
                SizedBox(width: 400, child: PresenterLivePicture()),
                SizedBox(width: 200, child: PresenterNextPicture()),
              ],
            ),
            PresenterSlideStrip(),
            Expanded(child: PresenterNotes()),
          ],
        ),
      );

      expect(
        find.byType(SlidePicture),
        findsNWidgets(3),
        reason: "the next step and both slides should show anywhere",
      );
      expect(
        find.text("Step 1 of 2"),
        findsOneWidget,
        reason: "the notes should follow the presentation in any layout",
      );
    });
  });

  group("a text field", () {
    late int calls;
    late TextEditingController text;

    Future<Presentor> type(WidgetTester tester) async {
      calls = 0;
      text = TextEditingController(text: "ab");
      addTearDown(text.dispose);
      final presentor = await tester.present(
        PresenterInterface(actions: [_action(onInvoke: (_) => calls++)]),
        slides: [
          _Page(
            "form",
            child: Center(
              child: SizedBox(width: 300, child: TextField(controller: text)),
            ),
          ),
        ],
      );
      await tester.tap(find.byType(TextField));
      await tester.pump();
      return presentor;
    }

    testWidgets("keeps its keys to itself", (tester) async {
      final presentor = await type(tester);
      for (final key in [
        LogicalKeyboardKey.keyB,
        LogicalKeyboardKey.keyG,
        LogicalKeyboardKey.digit1,
        LogicalKeyboardKey.space,
      ]) {
        await tester.pressKey(key);
      }

      expect(_blank, findsNothing, reason: "typing a B should blank nothing");
      expect(calls, isZero, reason: "typing a G should do no action");
      expect(
        find.byKey(const ValueKey("slide_number")),
        findsNothing,
        reason: "typing a digit should go to no slide",
      );
      expect(
        presentor.position.value,
        equals(PresentationPosition.start),
        reason: "typing a space should not move on",
      );
    });

    testWidgets("still deletes and moves its cursor", (tester) async {
      await type(tester);
      text.selection = const TextSelection.collapsed(offset: 2);
      await tester.pressKey(LogicalKeyboardKey.backspace);

      expect(text.text, equals("a"), reason: "Backspace should edit the text");
    });

    testWidgets("lets a clicker move on", (tester) async {
      final presentor = await type(tester);
      await tester.pressKey(LogicalKeyboardKey.pageDown);

      expect(
        presentor.position.value,
        equals(const PresentationPosition(0, 1)),
        reason: "Page Down comes from the clicker, not from typing",
      );
    });

    testWidgets("lets go on Escape, after which the keys work", (tester) async {
      await type(tester);
      await tester.pressKey(LogicalKeyboardKey.escape);
      await tester.pressKey(LogicalKeyboardKey.keyG);

      expect(calls, equals(1), reason: "the shortcuts should be back");
    });
  });
}
