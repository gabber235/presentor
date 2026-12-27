import "dart:convert";

import "package:flutter/gestures.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/quiz.dart";
import "package:presentor/src/platform/browser.dart";
import "package:presentor/src/presentation/browser_window.dart";

class _Tab implements BrowserTab {
  @override
  String fragment = "";

  @override
  bool canFullscreen = true;

  @override
  bool isTouchOnly = false;

  @override
  bool isPresenter = false;

  int opened = 0;
  bool isClosed = false;
  final _followers = <VoidCallback>[];
  final channels = <_Channel>[];

  @override
  final ValueNotifier<bool> fullscreen = ValueNotifier(false);

  @override
  String get linkId => "link";

  @override
  bool get canOpenPresenter => !isTouchOnly;

  @override
  void replaceFragment(String fragment) => this.fragment = fragment;

  void follow(String link) {
    fragment = link;
    for (final follower in [..._followers]) {
      follower();
    }
  }

  @override
  VoidCallback onFragment(VoidCallback listener) {
    _followers.add(listener);
    return () => _followers.remove(listener);
  }

  @override
  Future<void> setFullscreen({required bool on}) async => fullscreen.value = on;

  @override
  void openPresenter({required int width, required int height}) => opened++;

  @override
  void close() => isClosed = true;

  @override
  TabChannel openChannel(String name) {
    final channel = _Channel(name);
    channels.add(channel);
    return channel;
  }

  @override
  VoidCallback onLeave(VoidCallback listener) => () {};
}

extension on _Tab {
  /// Has the other tab of the talk send [kind] with [state].
  void hear(String kind, [Map<String, Object?> state = const {}]) =>
      channels.last.onMessage!(
        jsonEncode({
          "kind": kind,
          "from": "other",
          "presenter": !isPresenter,
          "count": 100,
          "state": state,
        }),
      );

  /// What this page told the other tab of [name], the oldest first.
  List<Object?> told(String name) => [
    for (final message in channels.last.sent)
      if (jsonDecode(message) case {
        "kind": "change",
        "state": final Map<String, Object?> state,
      } when state.containsKey(name))
        state[name],
  ];
}

class _Channel implements TabChannel {
  _Channel(this.name);

  final String name;

  @override
  void Function(String message)? onMessage;

  /// What this page told the other tabs.
  final sent = <String>[];

  @override
  void send(String message) => sent.add(message);

  @override
  void close() {}
}

class _Steps extends Slide {
  const _Steps(this.id, {this.onTap});

  @override
  final String id;

  final VoidCallback? onTap;

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {});
    yield ref.stage("two", (ref) sync* {});
  }

  @override
  Widget build(BuildContext context) => onTap == null
      ? Text(id)
      : Align(
          alignment: Alignment.centerRight,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: const SizedBox(width: 60, height: 60, child: Placeholder()),
          ),
        );
}

class _Asked extends Slide with QuestionSlide {
  const _Asked(this.id);

  @override
  final String id;

  @override
  Question get question => const Question();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {}

  @override
  Widget build(BuildContext context) => Text(id);
}

const _players = [
  Player("Ann", color: Color(0xFF0000FF)),
  Player("Bo", color: Color(0xFFFF0000)),
];

final _dock = find.byKey(const ValueKey("presenter_dock"));

extension on WidgetTester {
  Future<Presentor> present({
    bool Function({required bool skipSlide})? canAdvance,
    String? talk,
    VoidCallback? onTap,
    int? initialSlide,
  }) async {
    final presentation = Presentation(
      slides: [
        _Steps("one", onTap: onTap),
        const _Steps("two"),
      ],
      initialSlide: initialSlide,
      title: "Talk",
    );
    await pumpWidget(
      MaterialApp(
        home: PresentationContributions(
          canAdvance: canAdvance,
          child: talk == null
              ? presentation
              : SlideLinkScope(talk: talk, child: presentation),
        ),
      ),
    );
    await pump(1.seconds);
    return widget<PresentationData>(
      find.byType(PresentationData).first,
    ).presentor;
  }

  Future<Presentor> presentQuiz({int start = 0}) async {
    view
      ..physicalSize = const Size(1280, 800)
      ..devicePixelRatio = 1;
    addTearDown(view.reset);
    await pumpWidget(
      MaterialApp(
        home: Presentation(
          slides: const [_Asked("one"), _Asked("two"), _Asked("three")],
          extensions: const [Quiz(players: _players, memory: ScoreMemory.none)],
          positionMemory: PositionMemory.none,
          initialSlide: start,
          secrets: true,
          title: "Quiz",
        ),
      ),
    );
    await pump(1.seconds);
    return widget<PresentationData>(
      find.byType(PresentationData).first,
    ).presentor;
  }

  Future<void> pressShifted(LogicalKeyboardKey key) async {
    await sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await sendKeyEvent(key);
    await sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await pump();
  }

  Future<void> tapShare(Offset share, PointerDeviceKind kind) async {
    final size = view.physicalSize / view.devicePixelRatio;
    await tapAt(
      Offset(size.width * share.dx, size.height * share.dy),
      kind: kind,
    );
    await pump(300.ms);
  }

  double get dockOpacity => widget<AnimatedOpacity>(_dock).opacity;
}

void main() {
  late _Tab tab;

  void inBrowser() {
    tab = _Tab();
    debugBrowserTab = tab;
    addTearDown(() => debugBrowserTab = null);
  }

  testWidgets("a touch link clears the dock after opening and reloading", (
    tester,
  ) async {
    inBrowser();
    tab
      ..isTouchOnly = true
      ..fragment = "2";
    for (var load = 0; load < 2; load++) {
      final show = await tester.present();
      expect(
        show.currentSlideIndex,
        1,
        reason: "The link opens the second slide",
      );
      await tester.pump(6.seconds);
      expect(
        tester.dockOpacity,
        0,
        reason: "Slide controls must be reachable before moving",
      );
      await tester.tapShare(const Offset(.5, .99), PointerDeviceKind.touch);
      expect(
        tester.dockOpacity,
        1,
        reason: "Touching the bottom still brings back Next",
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets("every live Next asks before moving", (tester) async {
    inBrowser();
    final requests = <bool>[];
    var allowed = false;
    final show = await tester.present(
      canAdvance: ({required skipSlide}) {
        requests.add(skipSlide);
        return allowed;
      },
    );
    for (final key in [
      LogicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.space,
      LogicalKeyboardKey.pageDown,
    ]) {
      await tester.sendKeyEvent(key);
    }
    await tester.tap(find.byIcon(Icons.arrow_forward_rounded));
    await tester.tapShare(const Offset(.9, .5), PointerDeviceKind.mouse);
    await tester.tapShare(const Offset(.9, .5), PointerDeviceKind.touch);
    await tester.flingFrom(const Offset(600, 300), const Offset(-300, 0), 900);
    await tester.pressShifted(LogicalKeyboardKey.pageDown);
    await tester.pressShifted(LogicalKeyboardKey.arrowRight);
    expect(requests, [
      ...List.filled(7, false),
      true,
      true,
    ], reason: "Keys, dock, click, tap, swipe and skips each ask once");
    expect(
      show.position.value,
      PresentationPosition.start,
      reason: "No request was allowed",
    );
    allowed = true;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump(300.ms);
    expect(
      show.position.value,
      const PresentationPosition(0, 1),
      reason: "The decision is made afresh on each input",
    );
  });

  testWidgets("the presenter sends Next to the live slide for a decision", (
    tester,
  ) async {
    inBrowser();
    tester.view
      ..physicalSize = const Size(1280, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tab.isPresenter = true;
    final notes = await tester.present();
    tab.hear("here");
    await tester.pump();
    await tester.tap(
      find.byIcon(Icons.arrow_forward_rounded).hitTestable().first,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
    await tester.pressShifted(LogicalKeyboardKey.arrowRight);
    final requests = tab.told("advance");
    expect(requests, [
      false,
      false,
      true,
    ], reason: "Toolbar, clicker and skip go to the slide tab");
    expect(
      notes.position.value,
      PresentationPosition.start,
      reason: "The presenter waits for the slides",
    );
    await tester.pumpWidget(const SizedBox());
    tab.isPresenter = false;
    var allowed = false;
    final slides = await tester.present(
      canAdvance: ({required skipSlide}) => allowed,
    );
    tab.hear("hello");
    for (final request in requests) {
      tab.hear("change", {"advance": request});
    }
    expect(
      slides.position.value,
      PresentationPosition.start,
      reason: "The slide can veto every presenter request",
    );
    allowed = true;
    tab.hear("change", {"advance": requests.first});
    await tester.pump(300.ms);
    expect(
      slides.position.value,
      const PresentationPosition(0, 1),
      reason: "An accepted request moves the slides",
    );
    expect(
      tab.told("moves"),
      hasLength(1),
      reason: "Only the accepted move goes back to the presenter",
    );
  });

  testWidgets("a finger moves the talk by tapping an edge", (tester) async {
    final presentor = await tester.present();
    await tester.tapShare(const Offset(0.9, 0.5), PointerDeviceKind.touch);
    expect(
      presentor.position.value,
      const PresentationPosition(0, 1),
      reason: "The right edge goes on",
    );
    await tester.tapShare(const Offset(0.5, 0.5), PointerDeviceKind.touch);
    expect(
      presentor.position.value,
      const PresentationPosition(0, 1),
      reason: "The middle does nothing",
    );
    await tester.tapShare(const Offset(0.1, 0.5), PointerDeviceKind.touch);
    expect(
      presentor.position.value,
      PresentationPosition.start,
      reason: "The left edge goes back",
    );
    await tester.tapShare(const Offset(0.9, 0.5), PointerDeviceKind.mouse);
    expect(
      presentor.position.value,
      PresentationPosition.start,
      reason: "On a computer a click may be meant for the window",
    );
  });

  testWidgets("a slide that uses a tap keeps it", (tester) async {
    var taps = 0;
    final presentor = await tester.present(onTap: () => taps++);
    await tester.tap(find.byType(Placeholder));
    await tester.pump(300.ms);
    expect(taps, 1, reason: "The slide gets its tap");
    expect(
      presentor.position.value,
      PresentationPosition.start,
      reason: "And the talk stays",
    );
  });

  testWidgets("the bar has back and next, and shows until a talk in a "
      "browser moves", (tester) async {
    inBrowser();
    final presentor = await tester.present();
    await tester.pump(10.seconds);
    expect(tester.dockOpacity, 1, reason: "A visitor sees the way on");
    await tester.tap(find.byIcon(Icons.arrow_forward_rounded));
    await tester.pump(300.ms);
    expect(
      presentor.position.value,
      const PresentationPosition(0, 1),
      reason: "Next goes on",
    );
    await tester.pump(10.seconds);
    expect(tester.dockOpacity, 0, reason: "Then the slides are clean");
    await tester.tapShare(const Offset(0.5, 0.95), PointerDeviceKind.touch);
    expect(tester.dockOpacity, 1, reason: "A tap low down brings it back");
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pump(300.ms);
    expect(
      presentor.position.value,
      PresentationPosition.start,
      reason: "Back goes back",
    );
    await tester.tapShare(const Offset(0.9, 0.5), PointerDeviceKind.mouse);
    expect(
      presentor.position.value,
      const PresentationPosition(0, 1),
      reason: "In a browser a click moves too",
    );
    await tester.pump(10.seconds);
  });

  testWidgets("fullscreen is the browser's, and offered where it is", (
    tester,
  ) async {
    inBrowser();
    await tester.present();
    await tester.tap(find.byIcon(Icons.fullscreen_rounded));
    await tester.pump();
    expect(tab.fullscreen.value, isTrue, reason: "The page fills the screen");
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.pump();
    expect(tab.fullscreen.value, isFalse, reason: "F leaves it");

    await tester.pumpWidget(const SizedBox());
    tab.canFullscreen = false;
    await tester.present();
    expect(
      find.byIcon(Icons.fullscreen_rounded),
      findsNothing,
      reason: "No button that does nothing, as on an iPhone",
    );
  });

  testWidgets("every slide has its own address", (tester) async {
    inBrowser();
    tab.fragment = "2.2";
    final presentor = await tester.present(initialSlide: 0);
    expect(
      presentor.position.value,
      const PresentationPosition(1, 1),
      reason: "The link wins over where the talk starts",
    );
    presentor.previousStage();
    expect(tab.fragment, "2", reason: "The address follows the talk");
    tab.follow("1.2");
    expect(
      presentor.position.value,
      const PresentationPosition(0, 1),
      reason: "The talk follows a link",
    );
    tab.follow("99");
    expect(tab.fragment, "2", reason: "Past the end is the last slide");
    tab.follow("nonsense");
    expect(
      presentor.position.value,
      const PresentationPosition(1),
      reason: "A link that says nothing changes nothing",
    );
  });

  testWidgets("a page with more talks names the talk in the address", (
    tester,
  ) async {
    inBrowser();
    tab.fragment = "other/2";
    final presentor = await tester.present(talk: "queues");
    expect(
      presentor.position.value,
      PresentationPosition.start,
      reason: "A link into another talk is not for this one",
    );
    expect(tab.fragment, "queues/1", reason: "It has its name");
    expect(
      SlideLinks.talkIn(tab),
      "queues",
      reason: "The page can find the talk back",
    );
  });

  testWidgets("P opens the presenter view in a tab of its own", (tester) async {
    inBrowser();
    await tester.present();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
    await tester.pump();
    expect(tab.opened, 1, reason: "The browser opened it");
    expect(
      find.byType(PresenterView),
      findsNothing,
      reason: "The slides stay on their own",
    );
    await tester.pump(BrowserSideWindow.patience);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
    await tester.pump();
    expect(
      tab.opened,
      2,
      reason: "After a browser kept it shut, the next press asks again",
    );
    await tester.pump(BrowserSideWindow.patience);
  });

  testWidgets("the presenter view stays while it covers the slides", (
    tester,
  ) async {
    inBrowser();
    await tester.present();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
    await tester.pump();
    final channel = tab.channels.last;
    channel.onMessage!(
      jsonEncode({
        "kind": "hello",
        "from": "presenter",
        "presenter": true,
        "count": 0,
        "state": <String, Object?>{},
      }),
    );
    channel.sent.clear();
    await tester.pump(BrowserSideWindow.patience);
    expect(
      channel.sent,
      isEmpty,
      reason:
          "A browser draws no frame of a covered window, and the slides "
          "should not close the presenter view for want of one",
    );
  });

  testWidgets("the presenter tab shows the presenter view and closes with it", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    inBrowser();
    tab.isPresenter = true;
    await tester.present();
    expect(find.byType(PresenterView), findsOneWidget, reason: "It is there");
    expect(_dock, findsNothing, reason: "In place of the slides");
    await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
    await tester.pump();
    expect(tab.isClosed, isTrue, reason: "P closes the tab");
  });

  testWidgets("N in the presenter tab makes its next digit a slide number", (
    tester,
  ) async {
    inBrowser();
    tab.isPresenter = true;
    final presentor = await tester.presentQuiz(start: 2);
    tab.hear("here");
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.pump();
    expect(
      presentor.signals.read(quizScores).awards,
      isEmpty,
      reason: "The digit marks nobody",
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(
      presentor.position.value,
      PresentationPosition.start,
      reason: "It is the number of a slide",
    );
    expect(tab.told("scores"), isEmpty, reason: "No point goes to the slides");
    expect(tab.told("moves"), hasLength(1), reason: "The move does");
    await tester.pump(5.seconds);
  });

  testWidgets("a question asked on the slides is up in the presenter tab", (
    tester,
  ) async {
    inBrowser();
    await tester.presentQuiz();
    tab.hear("hello");
    await tester.pump();
    await tester.pressShifted(LogicalKeyboardKey.backspace);
    final [asked] = tab.told("asking");
    expect(asked, isNotNull, reason: "The presenter tab hears of it");
    expect(
      find.byType(ConfirmationPrompt),
      findsNothing,
      reason: "The audience does not",
    );
    await tester.pumpWidget(const SizedBox());

    inBrowser();
    tab.isPresenter = true;
    await tester.presentQuiz();
    tab
      ..hear("here")
      ..hear("change", {"asking": asked});
    await tester.pump();
    expect(
      find.text("Clear every score?"),
      findsOneWidget,
      reason: "The presenter reads what is asked",
    );
    await tester.pressShifted(LogicalKeyboardKey.backspace);
    expect(tab.told("asking"), [null], reason: "It is answered in both tabs");
    expect(tab.told("actions"), [
      "quiz.clear",
    ], reason: "The slides clear the scores");
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("a question is gone in both tabs when its time is over", (
    tester,
  ) async {
    inBrowser();
    await tester.presentQuiz();
    tab.hear("hello");
    await tester.pump();
    await tester.pressShifted(LogicalKeyboardKey.keyH);
    expect(tab.told("asking"), hasLength(1), reason: "Secrets are asked for");
    await tester.pump(10.seconds);
    expect(tab.told("asking").last, isNull, reason: "Nobody answered");
    expect(tab.told("secrets"), isEmpty, reason: "They stay hidden");
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("the presenter tab waits for slides that reload slowly", (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1280, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    inBrowser();
    tab.isPresenter = true;
    await tester.present();
    tab
      ..hear("here")
      ..hear("bye");
    await tester.pump(30.seconds);
    expect(tab.isClosed, isFalse, reason: "It holds what they go on with");
    tab.hear("hello");
    await tester.pump(2.minutes);
    expect(tab.isClosed, isFalse, reason: "They are back");
    tab.hear("bye");
    await tester.pump(2.minutes);
    expect(tab.isClosed, isTrue, reason: "Slides that stay away are closed");
  });

  test("a link that is not written right is no link", () {
    for (final (hash, fragment) in [
      ("", ""),
      ("#", ""),
      ("#3.2", "3.2"),
      ("#queues%2F2", "queues/2"),
      ("#%", ""),
      ("#%4", ""),
      ("#%zz", ""),
      ("#%FF", ""),
      ("#3%C3%28", ""),
    ]) {
      expect(
        BrowserTab.fragmentIn(hash),
        fragment,
        reason: "$hash should not keep the talk from opening",
      );
    }
  });
}
