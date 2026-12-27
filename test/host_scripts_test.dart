import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/quiz.dart";

final _score = Signal.constant(0, debugLabel: "score");
final _height = Signal.constant(0.0, debugLabel: "height");
final _cheer = Signal.constant(0.0, debugLabel: "cheer");
final _spin = Signal.constant(0.0, debugLabel: "spin");
final _voted = Signal.constant(false, debugLabel: "voted");
final _title = Signal.constant("quiz", debugLabel: "title");

/// A point with a cheer of two seconds that rings halfway.
Script _award() => act((tx) {
  tx.update(_score, (score) => score + 1);
  return _cheer(1, 2.seconds, from: 0, curve: Curves.linear)
      .at(0.5, cue("bell"), name: "land")
      .withBinding(_title.bind((read) => "point ${read(_score)}"));
});

class _Game extends Slide {
  const _Game();

  @override
  String get id => "Game";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("reveal", (ref) sync* {
      ref
        ..say("Here is the question.")
        ..plan(30.seconds);
      yield ref.beat(
        "rise",
        1.seconds,
        (time) => _height(1, time, curve: Curves.linear),
      );
    });
    yield ref.stage("award", (ref) sync* {
      yield fork(_spin(1, 1.seconds, from: 0).loop());
      yield _award();
    });
    yield ref.stage("standings", (ref) sync* {});
  }
}

class _Plain extends Slide {
  const _Plain(this.id);

  @override
  final String id;

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("rest", (ref) sync* {});
  }
}

class _Vote extends Slide {
  const _Vote();

  @override
  String get id => "Vote";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("open", (ref) sync* {
      yield waitUntil((read) => read(_voted), timeout: 5.seconds);
      yield _height(1, 1.seconds, curve: Curves.linear);
    });
  }
}

class _Watching extends Slide {
  const _Watching();

  @override
  String get id => "Watching";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("open", (ref) sync* {
      yield fork(
        [
          waitUntil((read) => read(_voted)),
          _height(1, 1.seconds, curve: Curves.linear),
        ].sequence(),
      );
    });
  }
}

class _Bounce extends Slide {
  const _Bounce();

  @override
  String get id => "Bounce";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("jump", (ref) sync* {
      yield ref.beat(
        "bounce",
        1.seconds,
        (time) => _height(1, time).at(0.5, cue("bell")),
        marks: {"land": 0.5},
      );
    });
  }
}

/// Comes to rest while a binding of a script beside it still holds.
class _Held extends Slide {
  const _Held();

  @override
  String get id => "Held";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield _height.set(1);
    yield ref.stage("open", (ref) sync* {
      yield fork(wait(10.seconds).withBinding(_height.bind((_) => 7)));
      yield wait(500.ms);
    });
    yield ref.stage("after", (ref) sync* {
      yield wait(100.ms);
    });
  }
}

const _slides = <Slide>[_Plain("Intro"), _Game(), _Plain("Outro")];

Presentor _presentor([
  List<Slide> slides = _slides,
  Overrides overrides = Overrides.none,
]) {
  final presentor = Presentor(
    signals: Signals(overrides: overrides),
    slides: slides,
  );
  addTearDown(presentor.dispose);
  return presentor;
}

extension on Presentor {
  T read<T>(Signal<T> signal) => signals.read(signal);

  void playFor(Duration time) {
    final end = elapsed + time;
    while (elapsed < end) {
      final next = elapsed + 20.ms;
      tick(next < end ? next : end);
    }
  }

  void enterAward() {
    jumpTo(const PresentationPosition(1));
    playFor(100.ms);
    nextStage();
  }

  List<Object> hearCues() {
    final heard = <Object>[];
    listen((told) {
      if (told case PresentationScriptEvent(
        event: ScriptCueReached(:final payload),
        isReview: false,
      )) {
        heard.add(payload);
      }
    });
    return heard;
  }
}

void main() {
  test("a jump to a stage shows the bindings it comes to rest under", () {
    final doubled = Signal<double>.derived(
      (s) => s.read(_height) * 2,
      initialValue: 0,
      debugLabel: "doubled",
    );
    Presentor shown() =>
        _presentor(const [_Held(), _Plain("Outro")])..read(doubled);
    final live = shown()..playFor(500.ms);
    final timed = shown()..jumpTo(PresentationPosition.start, time: 500.ms);
    final direct = shown()..jumpTo(PresentationPosition.start);
    for (final (name, it) in [
      ("live", live),
      ("timed", timed),
      ("direct", direct),
    ]) {
      expect(
        (it.read(_height), it.read(doubled)),
        (7, 14),
        reason: "$name: the same moment shows the same picture",
      );
    }
    direct
      ..playFor(100.ms)
      ..nextStage()
      ..playFor(10.seconds);
    expect(
      (direct.read(_height), direct.read(doubled)),
      (1, 2),
      reason: "playing on, the binding ends with its script",
    );
  });

  group("Stages with scripts", () {
    test("have stable keys, notes and lengths without a widget", () {
      final steps = Playthrough(_slides).steps(1);
      expect(
        [for (final step in steps) step.key],
        ["Game/reveal", "Game/award", "Game/standings"],
        reason: "Every stage should be keyed by its slide and name",
      );
      expect(
        [for (final step in steps) step.duration],
        [1.seconds, 2.seconds, Duration.zero],
        reason: "A stage should wait once its script has finished",
      );
      expect(
        steps.first.notes.single.text,
        "Here is the question.",
        reason: "The notes should belong to their stage",
      );
      expect(steps.first.planned, 30.seconds, reason: "The plan should count");
      expect(
        steps.first.beats.single.key,
        "Game/reveal/rise",
        reason: "The beat should be listed with its stage",
      );
    });

    test("are retimed by the studio's keys", () {
      final overrides = Overrides({
        StudioSetting.length.on("Game/reveal/rise"): 3.seconds,
      });
      final steps = Playthrough(_slides, overrides: overrides).steps(1);
      expect(
        steps.first.duration,
        3.seconds,
        reason: "The beat should take the length the studio gives it",
      );
    });

    test("award once however the stage is reached", () {
      final played = _presentor()
        ..enterAward()
        ..playFor(3.seconds);
      final jumped = _presentor()..jumpTo(const PresentationPosition(1, 1));
      final sought = _presentor()
        ..jumpTo(const PresentationPosition(1, 1), time: 1500.ms);
      final past = _presentor()..jumpTo(const PresentationPosition(2));
      final hurried = _presentor()
        ..enterAward()
        ..nextStage();

      for (final (presentor, way) in [
        (played, "playing"),
        (jumped, "a jump"),
        (sought, "a seek"),
        (past, "a jump past it"),
        (hurried, "hurrying"),
      ]) {
        expect(
          presentor.read(_score),
          1,
          reason: "The award should count once after $way",
        );
      }
      expect(
        sought.read(_cheer),
        closeTo(0.75, 0.001),
        reason: "A seek should show the middle of the cheer",
      );
    });

    test("do not award again on going back and moving on", () {
      final presentor = _presentor()
        ..enterAward()
        ..playFor(3.seconds);
      for (var i = 0; i < 3; i++) {
        presentor
          ..previousStage()
          ..playFor(1.seconds)
          ..nextStage()
          ..playFor(1.seconds);
      }
      expect(
        presentor.read(_score),
        1,
        reason: "A review should not hand out points",
      );
    });

    test("tell their cues only when played at their own pace", () {
      final presentor = _presentor()..enterAward();
      final heard = presentor.hearCues();
      presentor.playFor(3.seconds);
      expect(heard, ["bell"], reason: "Playing on should ring the bell once");

      presentor
        ..previousStage()
        ..nextStage()
        ..jumpTo(const PresentationPosition(1, 1), time: 1900.ms)
        ..jumpTo(const PresentationPosition(1))
        ..playFor(100.ms)
        ..nextStage()
        ..nextStage();
      expect(heard, [
        "bell",
      ], reason: "A review, a jump and a hurried stage should be silent");
    });

    test("play beside the stages until the slide ends", () {
      final presentor = _presentor()
        ..enterAward()
        ..playFor(3.seconds)
        ..nextStage()
        ..playFor(300.ms);
      final before = presentor.read(_spin);
      presentor.playFor(300.ms);
      expect(
        presentor.read(_spin),
        isNot(before),
        reason: "What plays beside a stage should go on in the next",
      );

      presentor
        ..nextStage()
        ..playFor(100.ms);
      final left = presentor.read(_spin);
      presentor.playFor(500.ms);
      expect(
        presentor.read(_spin),
        left,
        reason: "It should end with its slide",
      );
      expect(
        presentor.awake.value,
        isFalse,
        reason: "The next slide should be able to rest",
      );
    });

    test("rest while they wait for a signal and go on once it comes", () {
      final presentor = _presentor(const [_Vote()])..playFor(200.ms);
      expect(
        presentor.awake.value,
        isTrue,
        reason: "The timeout still counts, so the wait is not at rest",
      );
      presentor.signals.set(_voted, true);
      presentor.playFor(1100.ms);
      expect(
        presentor.read(_height),
        1,
        reason: "The script should go on when the vote comes in",
      );
    });

    test("let the deck rest while they only wait beside a stage", () {
      final presentor = _presentor(const [_Watching()])..playFor(200.ms);
      expect(
        presentor.awake.value,
        isFalse,
        reason: "Waiting for a signal should cost no frames",
      );
      presentor.signals.set(_voted, true);
      expect(
        presentor.awake.value,
        isTrue,
        reason: "The vote should wake the presentation",
      );
      presentor.playFor(1100.ms);
      expect(
        presentor.read(_height),
        1,
        reason: "What waited for the vote should play",
      );
      expect(
        presentor.awake.value,
        isFalse,
        reason: "The deck should rest again after it",
      );
    });

    test("move a named position by its mark", () {
      final overrides = Overrides({
        StudioSetting.at.on("Bounce/jump/bounce@land"): 200.ms,
      });
      for (final (overrides, at) in [
        (Overrides.none, 500.ms),
        (overrides, 200.ms),
      ]) {
        final step = Playthrough(const [
          _Bounce(),
        ], overrides: overrides).steps(0).single;
        expect(step.beats.single.marks, {
          "Bounce/jump/bounce@land": at,
        }, reason: "The position should be a mark of the script's beat");
        final presentor = _presentor(const [_Bounce()], overrides);
        final heard = presentor.hearCues();
        presentor.playFor(at - 40.ms);
        expect(heard, isEmpty, reason: "The bell should wait for its mark");
        presentor.playFor(80.ms);
        expect(heard, ["bell"], reason: "The bell should ring at its mark");
      }
    });

    test("park with their binding and go on from the same phase", () {
      final straight = _presentor()
        ..enterAward()
        ..playFor(1400.ms);
      final presentor = _presentor()
        ..enterAward()
        ..playFor(800.ms);
      final heard = presentor.hearCues();
      expect(
        presentor.read(_title),
        "point 1",
        reason: "The binding should hold while the cheer plays",
      );
      presentor.previousStage();
      expect(
        presentor.read(_title),
        "quiz",
        reason: "The binding belongs to the parked stage",
      );
      presentor.playFor(10.seconds);
      expect(heard, isEmpty, reason: "A parked bell should not ring");
      presentor.nextStage();
      expect(
        presentor.read(_title),
        "point 1",
        reason: "Returning should bring the binding back",
      );
      presentor
        ..playFor(20.ms)
        ..playFor(600.ms);
      expect(
        presentor.read(_cheer),
        closeTo(straight.read(_cheer), 0.0001),
        reason: "The cheer should not notice the review",
      );
      expect(heard, ["bell"], reason: "The bell should ring after returning");
    });
  });

  group("What the presenter plays", () {
    test("wakes a resting presentation and lets it rest again", () {
      final presentor = _presentor()..playFor(200.ms);
      expect(
        presentor.awake.value,
        isFalse,
        reason: "A plain slide should rest",
      );
      presentor.scripts.play(_award());
      expect(presentor.awake.value, isTrue, reason: "A script needs time");
      presentor
        ..tick(presentor.elapsed + 1.hours)
        ..playFor(500.ms);
      expect(
        presentor.read(_cheer),
        closeTo(0.25, 0.001),
        reason: "The hour spent resting should not count",
      );
      presentor.playFor(2.seconds);
      expect(
        presentor.awake.value,
        isFalse,
        reason: "It should rest once the script ended",
      );
    });

    test("keeps accepted points through navigation", () {
      final presentor = _presentor()
        ..enterAward()
        ..playFor(3.seconds)
        ..scripts.play(_award())
        ..playFor(500.ms);
      expect(presentor.read(_score), 2, reason: "Both points should count");

      for (final (move, way) in <(void Function(), String)>[
        (presentor.previousStage, "going back"),
        (presentor.previousStage, "going back a slide"),
        (presentor.nextStage, "moving on in the review"),
        (presentor.nextStage, "coming to the live slide"),
        (presentor.returnToLive, "returning"),
        (() => presentor.jumpTo(const PresentationPosition(2)), "a jump"),
        (() => presentor.jumpTo(PresentationPosition.start), "a jump back"),
      ]) {
        move();
        presentor.playFor(3.seconds);
        expect(presentor.read(_score), 2, reason: "Points should hold in $way");
      }
    });

    test("a correction in a review holds after returning", () {
      final presentor = _presentor()
        ..enterAward()
        ..playFor(500.ms)
        ..scripts.play(_award())
        ..playFor(100.ms);
      final cheer = presentor.read(_cheer);
      presentor
        ..previousStage()
        ..scripts.play(
          act((tx) {
            tx.update(_score, (score) => score - 1);
            return nothing;
          }),
        );
      expect(
        presentor.read(_score),
        1,
        reason: "A correction should start from the live score",
      );
      presentor
        ..playFor(1.seconds)
        ..nextStage();
      expect(
        presentor.read(_score),
        1,
        reason: "Returning should not undo the correction",
      );
      expect(
        presentor.read(_cheer),
        cheer,
        reason: "The rest of the picture should be as it was left",
      );
    });

    test("goes on when the talk leaves the visit it is parked with", () {
      for (final (name, leave) in <(String, void Function(Presentor))>[
        ("a jump", (it) => it.jumpTo(const PresentationPosition(2))),
        (
          "a jump to a moment",
          (it) => it.jumpTo(const PresentationPosition(2), time: 100.ms),
        ),
        ("a restart", (it) => it.restartStage()),
      ]) {
        final presentor = _presentor()..enterAward();
        final heard = presentor.hearCues();
        final handle = presentor.scripts.play(_award());
        presentor
          ..playFor(200.ms)
          ..previousStage()
          ..scripts.play(
            act((tx) {
              tx.update(_score, (score) => score + 10);
              return nothing;
            }),
          )
          ..playFor(1.seconds);
        expect(heard, isEmpty, reason: "Setup: it waits in a review ($name)");
        leave(presentor);
        expect(
          handle.status,
          ScriptStatus.running,
          reason: "$name leaves live scripts alone, also from a review",
        );
        presentor.playFor(5.seconds);
        expect(heard, contains("bell"), reason: "It should play out ($name)");
        expect(
          handle.status,
          ScriptStatus.finished,
          reason: "It should end by itself ($name)",
        );
        expect(
          presentor.read(_score),
          12,
          reason: "Every point should count, also one of the review ($name)",
        );
      }
    });
  });

  testWidgets("a change of the talk's times keeps accepted points", (
    tester,
  ) async {
    Widget talk(Overrides overrides) => MaterialApp(
      home: Presentation(
        slides: _slides,
        overrides: overrides,
        positionMemory: PositionMemory.none,
        extensions: [Quiz(players: const [], memory: ScoreMemory.none)],
      ),
    );
    Presentor shown() => Presentation.maybePresentorOf(
      tester.element(find.byType(PresentedSlides)),
    )!;

    await tester.pumpWidget(talk(Overrides.none));
    final before = shown()..scripts.play(_award());
    await tester.pump();
    await tester.pumpWidget(
      talk(Overrides({StudioSetting.length.on("Game/reveal/rise"): 2.seconds})),
    );
    expect(
      shown(),
      isNot(same(before)),
      reason: "Setup: new times should make a new presentor",
    );
    expect(
      shown().read(_score),
      1,
      reason: "The point should outlive the presentor that accepted it",
    );
    await tester.pumpWidget(const SizedBox());
  });

  test("a deck that plays no script has no player to dispose", () {
    final presentor = _presentor(const [_Plain("Only")])..playFor(100.ms);
    expect(
      presentor.awake.value,
      isFalse,
      reason: "An ordinary deck should rest as before",
    );
  });
}
