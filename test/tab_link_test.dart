import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor/quiz.dart";
import "package:presentor/recovery.dart";
import "package:presentor/src/platform/browser.dart";
import "package:presentor/src/presentation/linked_states.dart";
import "package:presentor/src/presentation/tab_link.dart";
import "package:presentor/src/presentation/use_tab_link.dart";
import "package:presentor/src/quiz/linked_scores.dart";

/// The line between tabs, which delivers when the test lets it.
class _Line {
  final tabs = <_Channel>[];
  final _mail = <(_Channel, String)>[];

  _Channel get end => _Channel(this);

  Future<void> deliver() async {
    await Future<void>.delayed(Duration.zero);
    while (_mail.isNotEmpty) {
      final (from, message) = _mail.removeAt(0);
      for (final tab in [...tabs]) {
        if (tab != from) tab.onMessage?.call(message);
      }
      await Future<void>.delayed(Duration.zero);
    }
  }
}

class _Channel implements TabChannel {
  _Channel(this.line) {
    line.tabs.add(this);
  }

  final _Line line;

  @override
  void Function(String message)? onMessage;

  @override
  void send(String message) => line._mail.add((this, message));

  @override
  void close() => line.tabs.remove(this);
}

final _moved = Signal.constant(0.0);

final _open = Signal.constant(true);

class _Asked extends Slide with QuestionSlide {
  const _Asked(this.id, {this.question = const Question()});

  @override
  final String id;

  @override
  final Question question;

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {
      yield _moved(1, 2.seconds, from: 0);
    });
    yield ref.stage("two", (ref) sync* {
      yield _moved(2, 2.seconds);
    });
  }
}

final _count = Signal.constant(0);
final _lever = Signal.constant(0.0);

class _Machine extends Slide {
  const _Machine(this.id);

  @override
  final String id;

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("still", (ref) sync* {
      yield wait(1.seconds);
    });
    yield ref.stage("swing", (ref) sync* {
      yield _lever(0.2, 10.seconds, from: 0.1);
    });
  }
}

const _players = [
  Player("Ann", color: Color(0xFF0000FF)),
  Player("Bo", color: Color(0xFFFF0000)),
];

/// One tab: a talk with everything that is linked.
class _Tab {
  _Tab(
    _Line line, {
    required this.isPresenter,
    this.slides = const [_Asked("one"), _Asked("two"), _Asked("three")],
  }) {
    keeper = ScoreKeeper(players: _players, slides: slides);
    keeper.attach(presentor.signals);
    link = TabLink(
      line.end,
      isPresenter: isPresenter,
      onPeer: (there) {
        peers.add(there);
        if (!isPresenter) presenterView.value = there;
      },
      states: [
        LinkedMoves(presentor),
        LinkedClock(presentor.talkClock),
        LinkedInk(ink, slides: slides.length),
        LinkedValue.toggle("presenter", presenterView),
        LinkedValue.toggle("timer", timer),
        LinkedScores(keeper, presentor),
        LinkedSignals(presentor, [
          SavedSignal("count", _count),
          SavedSignal("lever", _lever),
        ], isPresenter: isPresenter),
        actions,
      ],
    );
  }

  final bool isPresenter;
  final List<Slide> slides;
  late final presentor = Presentor(signals: Signals(), slides: slides);
  final ink = SlideInk();
  final timer = ValueNotifier(false);

  /// Whether the slides know of the presenter view, which they show in the
  /// real app as soon as it is there.
  final presenterView = ValueNotifier(false);
  final peers = <bool>[];
  final actions = LinkedActions<String>("actions", (_) {});
  late final ScoreKeeper keeper;
  late final TabLink link;
  Duration _time = Duration.zero;

  void play(Duration time) {
    for (var played = Duration.zero; played < time; played += 20.ms) {
      presentor.tick(_time += 20.ms);
    }
  }

  /// Ticks once within a frame, as a view on screen does.
  void tickInFrame(WidgetTester tester) => tester.binding.scheduleFrameCallback(
    (_) => presentor.tick(_time += 20.ms),
  );

  int get count => presentor.signals.read(_count);
  double get lever => presentor.signals.read(_lever);

  PresentationPosition get at => presentor.position.value;
  PresentationPosition? get parked => presentor.parked.value;
}

void main() {
  late _Line line;
  late _Tab slides;
  late _Tab presenter;

  Future<void> open() async {
    line = _Line();
    slides = _Tab(line, isPresenter: false);
    await line.deliver();
    presenter = _Tab(line, isPresenter: true);
    await line.deliver();
    for (final tab in [slides, presenter]) {
      tab.play(3.seconds);
    }
  }

  void expectSame(String reason) {
    expect(presenter.at, slides.at, reason: "$reason: the same place");
    expect(presenter.parked, slides.parked, reason: "$reason: the same visit");
  }

  test("a press in either tab moves both, with the motion", () async {
    await open();
    slides.presentor.nextStage();
    await line.deliver();
    expectSame("next in the slides");
    expect(
      presenter.presentor.stageTime,
      Duration.zero,
      reason: "The other tab plays the stage from its start",
    );
    slides.play(3.seconds);
    presenter.play(3.seconds);
    presenter.presentor.nextStage();
    await line.deliver();
    expect(slides.at, const PresentationPosition(1), reason: "On slide two");
    expectSame("next in the presenter view");
  });

  test("next while a stage moves ends its motion in both tabs", () async {
    await open();
    slides.presentor.nextStage();
    await line.deliver();
    slides.play(500.ms);
    presenter.play(500.ms);
    presenter.presentor.nextStage();
    await line.deliver();
    expect(
      slides.presentor.signals.read(_moved),
      2,
      reason: "The audience sees the end of the motion too",
    );
    expectSame("a press while it moves");
  });

  test("going back, returning and jumping go along", () async {
    await open();
    for (final (what, move) in <(String, void Function(Presentor))>[
      ("jump", (it) => it.jumpTo(const PresentationPosition(2, 1))),
      ("back", (it) => it.previousStage()),
      ("back over a slide", (it) => it.previousStage()),
      ("on in the review", (it) => it.skipToNextSlide()),
      ("return", (it) => it.returnToLive()),
      ("skip back", (it) => it.skipToPreviousSlide()),
      ("start here anew", (it) => it.restartStage()),
      ("skip on", (it) => it.skipToNextSlide()),
      (
        "the end",
        (it) => it
          ..jumpTo(const PresentationPosition(2, 1))
          ..nextSlide(),
      ),
    ]) {
      for (final tab in [slides, presenter]) {
        move(tab.presentor);
        await line.deliver();
        expectSame(what);
        if (what != "return" && what != "the end") break;
      }
      for (final tab in [slides, presenter]) {
        tab.play(100.ms);
      }
      expectSame("$what, a moment later");
    }
  });

  test("a tab that starts later takes over where the talk is", () async {
    line = _Line();
    slides = _Tab(line, isPresenter: false);
    slides.presentor
      ..jumpTo(const PresentationPosition(1, 1))
      ..previousStage();
    slides.timer.value = true;
    slides.ink
      ..startStroke(1, const Offset(1, 2))
      ..extendStroke(1, const Offset(3, 4));
    slides.keeper.toggle("one", _players.first);
    slides.presentor.talkClock.restore({
      "state": "paused",
      "elapsed": 90.seconds.inMicroseconds,
      "slide": 60.seconds.inMicroseconds,
      "step": 80.seconds.inMicroseconds,
    });
    await line.deliver();
    presenter = _Tab(line, isPresenter: true);
    await line.deliver();
    expectSame("joined");
    expect(presenter.timer.value, isTrue, reason: "The timer shows");
    expect(presenter.ink.strokesOf(1), [
      [const Offset(1, 2), const Offset(3, 4)],
    ], reason: "The drawing is there");
    expect(
      presenter.keeper.value.isMarked("one", _players.first),
      isTrue,
      reason: "The points are there",
    );
    expect(
      presenter.presentor.talkClock.elapsed,
      90.seconds,
      reason: "The time of the talk goes on, not anew",
    );
    expect(slides.peers, [true], reason: "The slides know of the view");
    presenter.link.dispose();
    await line.deliver();
    expect(slides.peers, [true, false], reason: "And that it closed");
  });

  test("a tab that joins while a stage moves is as far as the other", () async {
    line = _Line();
    slides = _Tab(line, isPresenter: false)..play(1.seconds);
    expect(
      slides.presentor.stageTime,
      1.seconds,
      reason: "The slides are halfway a motion of two seconds",
    );
    await line.deliver();
    presenter = _Tab(line, isPresenter: true);
    await line.deliver();
    expectSame("the first stage");
    expect(
      presenter.presentor.stageTime,
      slides.presentor.stageTime,
      reason: "The presenter view starts at the same moment of the stage",
    );
    expect(
      presenter.presentor.signals.read(_moved),
      closeTo(slides.presentor.signals.read(_moved), 0.03),
      reason: "The picture is as far too, to a frame",
    );
  });

  test("a tab that joins after a stage moved is past the motion", () async {
    line = _Line();
    slides = _Tab(line, isPresenter: false)..play(3.seconds);
    await line.deliver();
    presenter = _Tab(line, isPresenter: true)..presentor.tick(Duration.zero);
    await line.deliver();
    expect(
      presenter.presentor.signals.read(_moved),
      1,
      reason: "The motion the slides finished does not start here",
    );
  });

  test("slides that reload take everything over from the presenter", () async {
    await open();
    slides.presentor.jumpTo(const PresentationPosition(1, 1));
    slides.timer.value = true;
    slides.keeper.toggle("one", _players.first);
    slides.ink
      ..startStroke(0, const Offset(1, 2))
      ..extendStroke(0, const Offset(3, 4));
    await line.deliver();
    slides.link.dispose();
    await line.deliver();
    slides = _Tab(line, isPresenter: false)..presentor.nextStage();
    await line.deliver();
    expect(slides.presenterView.value, isTrue, reason: "The view is there");
    for (final tab in [slides, presenter]) {
      final where = tab.isPresenter ? "in the view" : "on the slides";
      expect(tab.at, const PresentationPosition(1, 1), reason: "Place $where");
      expect(tab.timer.value, isTrue, reason: "The timer is up $where");
      expect(
        tab.keeper.value.isMarked("one", _players.first),
        isTrue,
        reason: "The point counts $where",
      );
      expect(tab.ink.strokesOf(0), hasLength(1), reason: "The line $where");
    }
  });

  test("two tabs that start together agree on the slides", () async {
    line = _Line();
    presenter = _Tab(line, isPresenter: true);
    slides = _Tab(line, isPresenter: false)
      ..presentor.jumpTo(const PresentationPosition(2));
    await line.deliver();
    expect(slides.at, const PresentationPosition(2), reason: "They stay");
    expectSame("after both said hello");
    presenter.timer.value = true;
    await line.deliver();
    expect(slides.timer.value, isTrue, reason: "The view reaches the slides");
  });

  test("scores go along as they are, whatever a question accepts", () async {
    line = _Line();
    final talk = [
      _Asked(
        "one",
        question: Question(points: 2, accepting: (read) => read(_open)),
      ),
      const _Asked("two"),
    ];
    slides = _Tab(line, isPresenter: false, slides: talk);
    await line.deliver();
    presenter = _Tab(line, isPresenter: true, slides: talk);
    await line.deliver();
    for (final player in _players) {
      slides.presentor.scripts.play(toggleAnswer("one", player));
    }
    await line.deliver();
    expect(
      presenter.keeper.value.awards,
      hasLength(2),
      reason: "The view has both points",
    );
    for (final tab in [slides, presenter]) {
      tab.presentor.signals.set(_open, false);
    }
    slides.presentor.scripts.play(clearScores());
    await line.deliver();
    expect(slides.keeper.value.awards, isEmpty, reason: "All are cleared");
    expect(
      presenter.keeper.value.awards,
      isEmpty,
      reason: "A closed question keeps no point in the view",
    );
    expect(
      presenter.presentor.signals.read(quizCelebrations),
      isEmpty,
      reason: "Nobody is celebrated for a point that is gone",
    );
  });

  test("points given in both tabs at the same moment all count", () async {
    await open();
    slides.presentor.scripts.play(toggleAnswer("one", _players.first));
    presenter.presentor.scripts.play(toggleAnswer("one", _players.last));
    await line.deliver();
    for (final tab in [slides, presenter]) {
      expect(
        tab.keeper.value.markedOn("one"),
        _players,
        reason: "Neither point is lost",
      );
      expect(
        tab.keeper.value.awards.map((award) => award.id).toSet(),
        hasLength(2),
        reason: "Every point has an id of its own",
      );
    }
    slides.presentor.scripts.play(clearScores());
    presenter.presentor.scripts.play(toggleAnswer("two", _players.last));
    await line.deliver();
    for (final tab in [slides, presenter]) {
      expect(tab.keeper.value.awards.map((award) => award.answer.question), [
        "two",
      ], reason: "What was cleared is gone and the new point stays");
    }
  });

  test("a new point is celebrated in both tabs, an old one in none", () async {
    await open();
    slides.keeper.award(slides.keeper.value.answerOn("one", _players.first));
    await line.deliver();
    expect(
      presenter.keeper.value.isMarked("one", _players.first),
      isTrue,
      reason: "A point given without a celebration counts",
    );
    expect(
      presenter.presentor.signals.read(quizCelebrations),
      isEmpty,
      reason: "The slides celebrate nobody, so the view does not either",
    );
    slides.presentor.scripts.play(toggleAnswer("one", _players.last));
    await line.deliver();
    expect(
      presenter.presentor.signals
          .read(quizCelebrations)
          .map((run) => run.celebration.player),
      [_players.last],
      reason: "The view celebrates who the slides celebrate",
    );
    expect(
      presenter.keeper.value.awards.map((award) => award.id),
      slides.keeper.value.awards.map((award) => award.id),
      reason: "Both know the points by the same ids",
    );
  });

  test("a tab that joins follows only what comes after the answer", () async {
    line = _Line();
    slides = _Tab(line, isPresenter: false);
    await line.deliver();
    presenter = _Tab(line, isPresenter: true);
    final shown = <bool>[];
    presenter.timer.addListener(() => shown.add(presenter.timer.value));
    slides.timer
      ..value = true
      ..value = false;
    await line.deliver();
    expect(
      shown,
      isEmpty,
      reason: "The answer holds how it is now, so nothing older plays out",
    );
    slides.timer.value = true;
    await line.deliver();
    expect(shown, [true], reason: "From then on every change goes along");
  });

  test("drawing, pointing and marking show in both tabs", () async {
    await open();
    presenter.ink
      ..startStroke(0, const Offset(5, 5))
      ..extendStroke(0, const Offset(6, 6));
    await line.deliver();
    presenter.ink.extendStroke(0, const Offset(7, 7));
    slides.ink.pointAt(const Offset(9, 9));
    presenter.presentor.scripts.play(toggleAnswer("one", _players.last));
    await line.deliver();
    expect(slides.ink.strokesOf(0), [
      [const Offset(5, 5), const Offset(6, 6), const Offset(7, 7)],
    ], reason: "The line grows on the slides");
    expect(
      presenter.ink.laserPoint,
      const Offset(9, 9),
      reason: "The dot is in the view",
    );
    expect(
      slides.keeper.value.isMarked("one", _players.last),
      isTrue,
      reason: "The point counts on the slides",
    );
    expect(
      slides.presentor.signals.read(quizCelebrations),
      hasLength(1),
      reason: "And is celebrated there",
    );
    slides.ink.clear(0);
    slides.presentor.scripts.play(toggleAnswer("one", _players.last));
    await line.deliver();
    expect(presenter.ink.strokesOf(0), isEmpty, reason: "Cleared in both");
    expect(
      presenter.keeper.value.isMarked("one", _players.last),
      isFalse,
      reason: "Taken back in both",
    );
  });

  test("both tabs agree after a change at the same moment", () async {
    await open();
    slides.presentor.jumpTo(const PresentationPosition(1));
    presenter.presentor.jumpTo(const PresentationPosition(2));
    slides.timer.value = true;
    await line.deliver();
    expectSame("two jumps that crossed");
    expect(presenter.timer.value, isTrue, reason: "Other changes still count");
  });

  group("the signals a talk names", () {
    Future<void> openMachine(WidgetTester tester) async {
      line = _Line();
      const talk = [_Machine("one"), _Machine("two")];
      slides = _Tab(line, isPresenter: false, slides: talk);
      await tester.runAsync(line.deliver);
      presenter = _Tab(line, isPresenter: true, slides: talk);
      await tester.runAsync(line.deliver);
      presenter.actions.hasSlides = true;
    }

    Future<void> play(
      WidgetTester tester,
      Duration time, {
      void Function(Duration played)? onFrame,
    }) async {
      for (var played = Duration.zero; played < time; played += 20.ms) {
        slides.tickInFrame(tester);
        presenter.tickInFrame(tester);
        await tester.pump(20.ms);
        await tester.runAsync(line.deliver);
        onFrame?.call(played);
      }
    }

    Future<void> openSettled(WidgetTester tester) async {
      await openMachine(tester);
      await play(tester, 1200.ms);
    }

    void expectSameSignals(String reason) {
      expect(presenter.count, slides.count, reason: "$reason: the same count");
      expect(presenter.lever, slides.lever, reason: "$reason: the same lever");
    }

    testWidgets("an action that is asked for changes both tabs", (
      tester,
    ) async {
      await openMachine(tester);
      slides.actions.invoke = (_) {
        slides.timer.value = !slides.timer.value;
        slides.presentor.scripts.play(
          act((tx) {
            tx.update(_count, (count) => count + 1);
            return nothing;
          }),
        );
      };
      for (final (index, tab) in [presenter, slides, presenter].indexed) {
        if (!tab.actions.ask("count")) tab.actions.invoke("count");
        await tester.runAsync(line.deliver);
        expect(slides.count, index + 1, reason: "The slides do the action");
        expectSameSignals("press ${index + 1}");
        expect(
          presenter.timer.value,
          slides.timer.value,
          reason: "What else the action changes comes back too",
        );
      }
    });

    for (final isPresenter in [false, true]) {
      final where = isPresenter ? "presenter view" : "slides";
      testWidgets("a script played in the $where moves both tabs", (
        tester,
      ) async {
        await openMachine(tester);
        final tab = isPresenter ? presenter : slides;
        tab.presentor.scripts.play(
          [
            _lever(1, 200.ms),
            act((tx) {
              tx.set(_count, 7);
              return nothing;
            }),
          ].sequence(),
        );
        final seen = <double>{};
        await play(
          tester,
          400.ms,
          onFrame: (_) {
            expectSameSignals("while it moves");
            seen.add(isPresenter ? slides.lever : presenter.lever);
          },
        );
        expect(
          seen.length,
          greaterThan(5),
          reason: "The other tab sees the move and not only its end",
        );
        expect(slides.lever, 1, reason: "The script ends its move");
        expect(slides.count, 7, reason: "What comes after the move is done");
      });
    }

    testWidgets("a script that takes over from the slide does so in both", (
      tester,
    ) async {
      await openSettled(tester);
      slides.presentor.nextStage();
      await tester.runAsync(line.deliver);
      await play(tester, 200.ms);
      expect(
        presenter.lever,
        greaterThan(0.1),
        reason: "The slide moves the lever by itself in the presenter view",
      );
      slides.presentor.scripts.play(_lever(0.9, 100.ms));
      await play(tester, 400.ms);
      expect(slides.lever, 0.9, reason: "The newest script has the lever");
      expectSameSignals("after the slide lost the lever");
    });

    testWidgets("a jump shows the same in both after a live change", (
      tester,
    ) async {
      await openSettled(tester);
      slides.presentor.scripts.play(
        [
          act((tx) {
            tx.set(_count, 3);
            return nothing;
          }),
          _lever(0.7, 100.ms),
        ].sequence(),
      );
      await play(tester, 200.ms);
      expectSameSignals("before the jump");
      presenter.presentor.jumpTo(const PresentationPosition(1));
      await tester.runAsync(line.deliver);
      await play(tester, 100.ms);
      expect(slides.count, 3, reason: "What was accepted stays");
      expect(slides.lever, 0.2, reason: "The picture is the deck's again");
      expectSameSignals("after the jump");
    });

    testWidgets("a script that both tabs start on a cue follows the slides", (
      tester,
    ) async {
      await openSettled(tester);
      Script add(int more) => act((tx) {
        tx.update(_count, (count) => count + more);
        return nothing;
      });
      for (final tab in [slides, presenter]) {
        tab.presentor.listen((event) {
          if (event is! PresentationCue || !event.cue.key.endsWith("swing")) {
            return;
          }
          tab.presentor.scripts.play(
            [add(1), wait(200.ms), add(1)].sequence(),
            key: "plan",
          );
        });
      }
      presenter.presentor.nextStage();
      await tester.runAsync(line.deliver);
      await play(tester, 60.ms);
      expect(slides.count, 1, reason: "The slides start the plan");
      expectSameSignals("the plan started");
      slides.presentor.scripts.play(add(10), key: "plan");
      await play(tester, 400.ms);
      expect(slides.count, 11, reason: "The hand ended the plan");
      expectSameSignals("after the hand took over");
    });
  });
}
