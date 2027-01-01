import "package:clock/clock.dart";
import "package:flutter/gestures.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

class _TwoStepSlide extends Slide {
  const _TwoStepSlide();

  @override
  String get id => "_TwoStepSlide";

  @override
  String get label => "Switch";

  @override
  Widget build(BuildContext context) => const Center(child: Text("switch"));

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("frame_starts_left", (ref) sync* {
      ref.say("A frame starts at the left computer.");
    });
    yield ref.stage("switch_reads_mac", (ref) sync* {
      ref.say("The switch reads the MAC address.");
    });
  }
}

class _QuietSlide extends Slide {
  const _QuietSlide();

  @override
  String get id => "_QuietSlide";

  @override
  String get label => "Router";

  @override
  Widget build(BuildContext context) => const Center(child: Text("router"));

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {});
  }
}

final _progress = Signal.constant(0.0, debugLabel: "progress");

class _MovingSlide extends Slide {
  const _MovingSlide();

  @override
  String get id => "_MovingSlide";

  @override
  Widget build(BuildContext context) => const Center(child: _Progress());

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {});
    yield ref.stage("two", (ref) sync* {
      yield _progress(10.0, 1000.ms);
    });
  }
}

final _roomSlot = Slot("copies room");
final _room = BoxActor("copies room", _roomSlot, (context) => const SizedBox());
final _anchor = BoxActor(
  "anchor",
  const Place.align(Alignment.center),
  (context) => const SizedBox(width: 300, height: 20),
  parent: _room,
);
final _note = BoxActor(
  "note",
  Place.beside(_anchor),
  (context) => const Text("note"),
  parent: _room,
);

/// A slide whose actors stand in a room on its page, one beside another.
class _RoomSlide extends Slide {
  const _RoomSlide();

  @override
  String get id => "_RoomSlide";

  @override
  Widget build(BuildContext context) => SlotBox(_roomSlot);

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {
      yield [
        _room.to(_roomSlot.inside(ref.page), Duration.zero),
        for (final actor in [_room, _anchor, _note])
          actor.fadeIn(duration: Duration.zero),
      ].all();
    });
  }
}

class _TimedSlide extends Slide {
  const _TimedSlide();

  @override
  String get id => "_TimedSlide";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {});
    yield ref.stage("frame_leaves_computer", (ref) sync* {
      ref.say("A frame leaves the computer.");
      yield wait(2.seconds);
      ref.say("It reaches the switch.");
      yield wait(1.seconds);
    });
  }
}

class _PlannedSlide extends Slide {
  const _PlannedSlide();

  @override
  String get id => "_PlannedSlide";

  @override
  String get label => "Planned";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {
      ref.plan(10.seconds);
    });
    yield ref.stage("two", (ref) sync* {
      ref.plan(20.seconds);
    });
  }
}

class _HistoryLog implements RehearsalLog {
  _HistoryLog(this.history);

  final RehearsalHistory history;

  @override
  Future<RehearsalHistory> load() async => history;

  @override
  Future<void> save(RehearsalHistory history) async {}
}

class _NoLog implements RehearsalLog {
  @override
  Future<RehearsalHistory> load() async => throw const FormatException("Lost");

  @override
  Future<void> save(RehearsalHistory history) async {}
}

class _Progress extends ConsumerWidget {
  const _Progress();

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      Text("progress ${ref.watch(_progress).round()}");
}

class _AnswerSlide extends Slide {
  const _AnswerSlide();

  @override
  String get id => "_AnswerSlide";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("question", (ref) sync* {
      ref.say("Where was this?");
    });
    yield ref.stage("answer", (ref) sync* {
      ref.say("It was Paris!", secret: true);
    });
  }
}

/// The intents the presenter view sent to the presentation around it.
typedef _Sent = List<Intent>;

extension on WidgetTester {
  Future<(Presentor, _Sent)> pumpPresenterView({
    AudienceView audience = const AudienceView(),
    List<Slide> slides = const [_TwoStepSlide(), _QuietSlide()],
    SlideInk? ink,
    TalkTiming Function(Presentor presentor)? timing,
    Clock? clock,
    bool hidden = false,
    Size canvasSize = const Size(1920, 1080),
  }) async {
    final presentor = Presentor(
      signals: Signals(),
      slides: slides,
      clock: clock,
    );
    addTearDown(presentor.dispose);
    presentor.tick(Duration.zero);
    final sent = <Intent>[];
    Action<T> record<T extends Intent>(void Function() also) =>
        CallbackAction<T>(
          onInvoke: (intent) {
            sent.add(intent);
            also();
            return null;
          },
        );
    await pumpWidget(
      MaterialApp(
        home: Actions(
          actions: {
            NextStage: record<NextStage>(presentor.nextStage),
            PreviousStage: record<PreviousStage>(presentor.previousStage),
            BlankScreen: record<BlankScreen>(() {}),
            ShowSlides: record<ShowSlides>(() {}),
            GoToSlide: record<GoToSlide>(() {}),
            ToggleTool: record<ToggleTool>(() {}),
            ClearInk: record<ClearInk>(() {}),
            ToggleFullscreen: record<ToggleFullscreen>(() {}),
            SwapScreens: record<SwapScreens>(() {}),
          },
          child: PresentationData(
            presentor: presentor,
            signals: presentor.signals,
            talkTiming: timing?.call(presentor),
            child: SecretMode(
              hidden: hidden,
              child: PresenterView(
                presentor: presentor,
                canvasSize: canvasSize,
                audience: audience,
                ink: ink,
              ),
            ),
          ),
        ),
      ),
    );
    await pump();
    await pump();
    return (presentor, sent);
  }

  /// Presses next in the presentation and lets the view catch up.
  Future<void> next(Presentor presentor) async {
    presentor.nextStage();
    await pump();
    await pump();
  }

  /// The size [text] is drawn at, with the style it inherits.
  double fontSizeOf(String text) => widget<RichText>(
    find.text(text, findRichText: true),
  ).text.style!.fontSize!;
}

void main() {
  setUp(() {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.platformDispatcher.views.first
      ..physicalSize = const Size(1440, 900)
      ..devicePixelRatio = 1;
    addTearDown(binding.platformDispatcher.views.first.reset);
  });

  testWidgets("shows the script of the whole slide, the current step large", (
    tester,
  ) async {
    await tester.pumpPresenterView();

    expect(
      find.text("A frame starts at the left computer."),
      findsOneWidget,
      reason: "The presenter should read what to say at this step",
    );
    expect(
      find.text("The switch reads the MAC address."),
      findsOneWidget,
      reason: "The steps still to come should be in the script too",
    );
    expect(
      tester.fontSizeOf("A frame starts at the left computer."),
      greaterThan(tester.fontSizeOf("The switch reads the MAC address.")),
      reason: "The current step should stand out from the ones to come",
    );
  });

  testWidgets("follows the presentation", (tester) async {
    final (presentor, _) = await tester.pumpPresenterView();
    expect(
      find.text("1 / 2", findRichText: true),
      findsOneWidget,
      reason: "The view should say which slide is shown",
    );
    expect(
      find.text("Step 1 of 2"),
      findsOneWidget,
      reason: "The script should say which step is shown",
    );

    await tester.next(presentor);
    expect(
      tester.fontSizeOf("The switch reads the MAC address."),
      greaterThan(tester.fontSizeOf("A frame starts at the left computer.")),
      reason: "Pressing next should make the next step the current one",
    );
    expect(
      find.text("Next slide"),
      findsOneWidget,
      reason: "At the last step the preview should show the next slide",
    );

    await tester.next(presentor);
    expect(
      find.text("2 / 2", findRichText: true),
      findsOneWidget,
      reason: "Leaving the last step should move the view to the next slide",
    );
    expect(
      find.text("No notes for this step"),
      findsOneWidget,
      reason: "A step without notes should say so instead of showing nothing",
    );
    expect(
      find.text("End of the presentation"),
      findsWidgets,
      reason: "There is nothing to preview after the last step",
    );
  });

  testWidgets("shows the slide live, halfway through its animation", (
    tester,
  ) async {
    final (presentor, _) = await tester.pumpPresenterView(
      slides: const [_MovingSlide()],
    );

    presentor
      ..nextStage()
      ..tick(const Duration(seconds: 1))
      ..tick(const Duration(milliseconds: 1500));
    await tester.pump();
    expect(
      find.text("progress 5"),
      findsOneWidget,
      reason:
          "The picture of the current step should move with the "
          "presentation, not wait for the step to finish",
    );
  });

  testWidgets("shows a slide of actors live next to the audience's copy", (
    tester,
  ) async {
    final presentor = Presentor(
      signals: Signals(),
      slides: const [_RoomSlide()],
    );
    addTearDown(presentor.dispose);
    presentor.tick(Duration.zero);
    await tester.pumpWidget(
      MaterialApp(
        home: PresentationData(
          presentor: presentor,
          signals: presentor.signals,
          child: Column(
            children: [
              SizedBox(
                height: 100,
                child: DesignCanvas(
                  designSize: const Size(1920, 1080),
                  child: PresentedSlides(presentor: presentor),
                ),
              ),
              Expanded(
                child: PresenterView(
                  presentor: presentor,
                  canvasSize: const Size(1920, 1080),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    presentor.tick(16.ms);

    expect(
      tester.takeException(),
      isNull,
      reason:
          "Both copies lay the world out for themselves; neither writes "
          "into the signals they share",
    );
    expect(
      find.text("note", skipOffstage: false),
      findsAtLeast(2),
      reason: "The live copy should show the slide next to the audience's",
    );
  });

  testWidgets("draws in the live picture on the audience's slide", (
    tester,
  ) async {
    final ink = SlideInk();
    addTearDown(ink.dispose);
    await tester.pumpPresenterView(
      audience: const AudienceView(tool: PresenterTool.pen),
      ink: ink,
    );

    await tester.drag(find.byType(InkLayer), const Offset(60, 20));
    await tester.pump();
    expect(
      ink.strokesOf(0),
      hasLength(1),
      reason:
          "Drawing in the live picture should draw in the ink the slides "
          "show, so the audience sees it too",
    );
  });

  testWidgets("points the laser in the live picture for the audience", (
    tester,
  ) async {
    final ink = SlideInk();
    addTearDown(ink.dispose);
    await tester.pumpPresenterView(
      audience: const AudienceView(tool: PresenterTool.laser),
      ink: ink,
    );

    final finger = await tester.startGesture(
      tester.getCenter(find.byType(InkLayer)),
      kind: PointerDeviceKind.touch,
    );
    await tester.pump();
    expect(
      ink.laserPoint,
      isNotNull,
      reason:
          "The laser dot should live in the shared ink, so the slides show "
          "it where the presenter points in the live picture",
    );
    await finger.up();
  });

  testWidgets("shows a blank screen in the live picture, tap to lift it", (
    tester,
  ) async {
    final (_, sent) = await tester.pumpPresenterView(
      audience: const AudienceView(blank: Colors.black),
      ink: SlideInk(),
    );
    final cover = find.byKey(const ValueKey("presenter_blank"));
    expect(
      cover,
      findsOneWidget,
      reason: "The live picture should show what the audience sees",
    );

    await tester.tap(cover);
    await tester.pump();
    expect(
      sent.last,
      isA<ShowSlides>(),
      reason: "Tapping the blank picture should work like tapping the screen",
    );
  });

  testWidgets("the card after the last step has the shape of the slides", (
    tester,
  ) async {
    final (presentor, _) = await tester.pumpPresenterView(
      slides: const [_QuietSlide()],
      canvasSize: const Size(2100, 900),
    );
    await tester.next(presentor);
    final card = tester.getSize(
      find
          .ancestor(
            of: find.byIcon(Icons.flag_rounded),
            matching: find.byType(AspectRatio),
          )
          .first,
    );
    expect(
      card.aspectRatio,
      closeTo(21 / 9, .01),
      reason: "It stands where the next picture was",
    );
  });

  for (final (shape, size, width) in [
    ("wide", const Size(1920, 1080), closeTo(115, .1)),
    ("square", const Size(1200, 900), inExclusiveRange(80, 115)),
  ]) {
    testWidgets("the row of slides has room for the names of $shape ones", (
      tester,
    ) async {
      await tester.pumpPresenterView(canvasSize: size);
      final strip = find.byType(PresenterSlideStrip);
      final picture = tester.getSize(
        find.descendant(of: strip, matching: find.byType(AspectRatio)).first,
      );
      expect(
        picture.width,
        width,
        reason: "Only slides that are too high for the row should be narrower",
      );
      expect(
        picture.aspectRatio,
        closeTo(size.aspectRatio, .01),
        reason: "A small slide should keep the shape of the slides",
      );
      final name = tester.getRect(
        find.descendant(of: strip, matching: find.textContaining("1")).first,
      );
      expect(
        name.bottom,
        lessThanOrEqualTo(tester.getRect(strip).bottom),
        reason: "The name should fit under its picture",
      );
    });
  }

  testWidgets("its toolbar has the presenter's tools", (tester) async {
    final (_, sent) = await tester.pumpPresenterView(
      audience: const AudienceView(tool: PresenterTool.pen),
      ink: SlideInk(),
    );

    await tester.tap(find.tooltip("Black or white screen (B W)"));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel("White screen"));
    await tester.pump();
    expect(
      sent.last,
      isA<BlankScreen>().having(
        (intent) => intent.color,
        "color",
        Colors.white,
      ),
      reason: "The screen button should offer a white screen, like W",
    );

    for (final (tooltip, intent) in [
      ("Laser (L)", isA<ToggleTool>()),
      ("Clear drawing (C)", isA<ClearInk>()),
      ("Slides fullscreen (F)", isA<ToggleFullscreen>()),
    ]) {
      await tester.tap(find.tooltip(tooltip));
      await tester.pump();
      expect(sent.last, intent, reason: "$tooltip should do what its key does");
    }
  });

  testWidgets("offers to swap screens only while on two screens", (
    tester,
  ) async {
    await tester.pumpPresenterView();
    expect(
      find.tooltip("Swap screens (X)"),
      findsNothing,
      reason: "With the slides on this screen there is nothing to swap",
    );

    final (_, sent) = await tester.pumpPresenterView(
      audience: const AudienceView(onOtherScreen: true),
    );
    await tester.tap(find.tooltip("Swap screens (X)"));
    await tester.pump();
    expect(
      sent.last,
      isA<SwapScreens>(),
      reason: "The swap button should do what X does",
    );
  });

  testWidgets("counts down before the next note said while animating", (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final (presentor, _) = await tester.pumpPresenterView(
      slides: const [_TimedSlide()],
    );
    presentor
      ..nextStage()
      ..tick(const Duration(seconds: 1))
      ..tick(const Duration(milliseconds: 1500));
    await tester.pump();
    expect(
      find.bySemanticsLabel("Next note in 2 seconds"),
      findsOneWidget,
      reason:
          "The next note should show before it how long until it is due, "
          "where the eye lands after the current note",
    );

    presentor.tick(const Duration(milliseconds: 3700));
    await tester.pump();
    expect(
      find.bySemanticsLabel(RegExp("Next note in")),
      findsNothing,
      reason: "Once the step reaches a note it is due and needs no countdown",
    );
    semantics.dispose();
  });

  testWidgets("after the end the last step stays, fully played", (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final (presentor, _) = await tester.pumpPresenterView(
      slides: const [_TwoStepSlide(), _TimedSlide()],
    );
    presentor.jumpTo(const PresentationPosition(1, 1));
    await tester.next(presentor);
    expect(presentor.hasEnded, isTrue, reason: "Setup: it should be over");
    expect(
      find.byIcon(Icons.flag_rounded),
      findsOneWidget,
      reason: "Nothing comes after the end",
    );
    expect(
      tester.fontSizeOf("It reaches the switch."),
      greaterThan(tester.fontSizeOf("No notes")),
      reason: "The notes should stay at the last step",
    );
    expect(
      find.bySemanticsLabel(RegExp("Next note in")),
      findsNothing,
      reason: "Every note was due",
    );
    expect(
      find.bySemanticsLabel(RegExp("Step has played")),
      findsOneWidget,
      reason: "The last step does not play again",
    );
    semantics.dispose();
  });

  testWidgets("a finished note fades slowly", (tester) async {
    final (presentor, _) = await tester.pumpPresenterView(
      slides: const [_TimedSlide()],
    );
    Color colorOfFirst() => tester
        .widget<RichText>(
          find.text("A frame leaves the computer.", findRichText: true),
        )
        .text
        .style!
        .color!;

    presentor
      ..nextStage()
      ..tick(const Duration(seconds: 1))
      ..tick(const Duration(milliseconds: 3500));
    await tester.pump();
    final justDone = colorOfFirst();

    presentor.tick(const Duration(seconds: 12));
    await tester.pump();
    final longDone = colorOfFirst();

    expect(
      justDone.computeLuminance(),
      greaterThan(longDone.computeLuminance()),
      reason:
          "A note just finished should still read well, and fade further "
          "the longer the next note has been due",
    );
  });

  testWidgets("says how far behind the plan the talk is", (tester) async {
    final semantics = tester.ensureSemantics();
    var now = DateTime(2026, 11, 16, 20);
    final (presentor, _) = await tester.pumpPresenterView(
      slides: const [_PlannedSlide()],
      timing: (presentor) => TalkTiming(presentor: presentor),
      clock: Clock(() => now),
    );
    now = now.add(const Duration(minutes: 5));
    await tester.pump();
    expect(
      find.bySemanticsLabel(RegExp("behind")),
      findsNothing,
      reason: "Waiting before the talk starts should not count",
    );

    await tester.next(presentor);
    now = now.add(const Duration(seconds: 45));
    await tester.pump();
    expect(
      find.text("\u22120:25"),
      findsOneWidget,
      reason:
          "The second step starts ten seconds into the plan and ends at "
          "thirty, so 45 seconds on it is 25 seconds behind",
    );
    expect(find.bySemanticsLabel(RegExp("0:25 behind")), findsOneWidget);

    presentor.talkClock.pause();
    now = now.add(const Duration(minutes: 5));
    await tester.pump();
    expect(
      find.text("\u22120:25"),
      findsOneWidget,
      reason: "A paused clock should not fall further behind",
    );
    semantics.dispose();
  });

  testWidgets("shows the plan of the step and the time usually spent", (
    tester,
  ) async {
    final (_, _) = await tester.pumpPresenterView(
      slides: const [_PlannedSlide()],
      timing: (presentor) => TalkTiming(
        presentor: presentor,
        log: _HistoryLog(
          RehearsalHistory(
            runs: [
              RehearsalRun(
                started: DateTime(2026),
                steps: {"_PlannedSlide/one": const Duration(seconds: 14)},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(
      find.textContaining("of 0:10 planned, usually 0:14", findRichText: true),
      findsOneWidget,
      reason:
          "The presenter should see the plan of the step next to what "
          "rehearsals took",
    );
  });

  testWidgets("says when a rehearsal is not saved", (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpPresenterView(
      slides: const [_PlannedSlide()],
      timing: (presentor) => TalkTiming(presentor: presentor, log: _NoLog()),
    );
    await tester.pump();
    expect(
      find.bySemanticsLabel(RegExp("Rehearsals are not saved")),
      findsOneWidget,
      reason: "The presenter should see it without opening the clock",
    );
    semantics.dispose();
  });

  testWidgets("says what the audience sees", (tester) async {
    await tester.pumpPresenterView();
    expect(
      find.text("audience sees the slide"),
      findsOneWidget,
      reason: "Normally the audience sees the slide",
    );

    await tester.pumpPresenterView(
      audience: const AudienceView(blank: Colors.black),
    );
    expect(
      find.text("audience sees a black screen"),
      findsOneWidget,
      reason: "A blanked screen is easy to forget from the presenter's seat",
    );

    await tester.pumpPresenterView(
      audience: const AudienceView(tool: PresenterTool.pen),
    );
    expect(
      find.text("Pen is on"),
      findsOneWidget,
      reason: "The presenter should know the slide takes drawing",
    );
  });

  testWidgets("its buttons work like the presentation keys", (tester) async {
    final (presentor, sent) = await tester.pumpPresenterView();

    await tester.tap(find.tooltip("Next step (→)"));
    await tester.pump();
    expect(
      presentor.position.value,
      const PresentationPosition(0, 1),
      reason: "The next button should work without a keyboard",
    );

    await tester.tap(find.tooltip("Previous step (←)"));
    await tester.pump();
    expect(
      presentor.position.value,
      PresentationPosition.start,
      reason: "The previous button should go back a step",
    );

    await tester.tap(find.tooltip("Black or white screen (B W)"));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel("Black screen"));
    await tester.pump();
    expect(
      sent.last,
      isA<BlankScreen>(),
      reason: "The blank button should blank the audience's screen",
    );
  });

  testWidgets("shows the slides again from a blank screen", (tester) async {
    final (_, sent) = await tester.pumpPresenterView(
      audience: const AudienceView(blank: Colors.black),
    );

    await tester.tap(find.tooltip("Show the slides (B)"));
    await tester.pump();
    expect(
      sent.last,
      isA<ShowSlides>(),
      reason: "While blank, the same button should bring the slides back",
    );
  });

  testWidgets("jumps to a slide from the strip", (tester) async {
    final (_, sent) = await tester.pumpPresenterView();

    await tester.tap(find.text("2 Router"));
    await tester.pump();
    expect(
      sent.last,
      isA<GoToSlide>().having((intent) => intent.slide, "slide", 1),
      reason: "Clicking a slide in the strip should go to that slide",
    );
  });

  testWidgets("its text size buttons resize the script", (tester) async {
    await tester.pumpPresenterView();
    final before = tester.fontSizeOf("A frame starts at the left computer.");

    await tester.tap(find.tooltip("Larger text"));
    await tester.pump();
    await tester.pump(300.ms);
    expect(
      tester.fontSizeOf("A frame starts at the left computer."),
      greaterThan(before),
      reason: "The presenter should be able to read the script from afar",
    );
  });

  testWidgets("a secret note is covered while the secrets are hidden", (
    tester,
  ) async {
    final (presentor, _) = await tester.pumpPresenterView(
      slides: const [_AnswerSlide()],
      hidden: true,
    );
    await tester.next(presentor);

    expect(
      find.text("Where was this?"),
      findsOneWidget,
      reason: "a note that gives nothing away should stay readable",
    );
    expect(
      find.text("It was Paris!"),
      findsNothing,
      reason: "the answer should stay covered even on its own step",
    );
    expect(
      find.text("A secret note"),
      findsOneWidget,
      reason: "the presenter should see that there is something to say",
    );
  });

  testWidgets("a revealed secret note waits for its step", (tester) async {
    final (presentor, _) = await tester.pumpPresenterView(
      slides: const [_AnswerSlide()],
    );

    expect(
      find.text("It was Paris!"),
      findsNothing,
      reason: "a presenter who plays along should not read the answer early",
    );

    await tester.next(presentor);

    expect(
      find.text("It was Paris!"),
      findsOneWidget,
      reason: "the note should show once its step is reached",
    );
  });
}
