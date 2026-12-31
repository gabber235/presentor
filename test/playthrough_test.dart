import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/engine.dart";
import "package:presentor/presentor.dart";

class _Chapter extends Slide {
  const _Chapter(this.generator, {this.id = "_Chapter"});

  @override
  final String id;

  final ScriptGenerator generator;

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) => generator(ref);
}

final _height = Signal.constant(0.0, debugLabel: "height");
final _rounds = Signal.constant(0, debugLabel: "rounds");
final _dice = Signal.constant(0, debugLabel: "dice");

/// Raises the height to 10 and waits, then to 20 while it leaves.
Iterable<Script> _raise(AnimationRef ref) sync* {
  yield ref.stage("one", (ref) sync* {
    yield _height(10, 500.ms);
  });
  yield _height(20, 500.ms);
}

/// Adds 5 to whatever height the chapter before left, in two stages.
Iterable<Script> _raiseFurther(AnimationRef ref) sync* {
  yield ref.stage("higher_still", (ref) sync* {
    ref.say("Higher still.");
    yield _height(ref.read(_height) + 5, 300.ms);
  });
  yield ref.stage("two", (ref) sync* {
    yield _height(ref.read(_height) + 5, 300.ms);
  });
}

/// Counts a round every 100 ms next to a script that takes 450 ms.
Iterable<Script> _counts(AnimationRef ref) sync* {
  yield ref.stage("one", (ref) sync* {
    yield fork(
      ref.loop("round", (ref) sync* {
        yield wait(100.ms);
        ref.update(_rounds, (rounds) => rounds + 1);
      }),
    );
    yield wait(450.ms);
  });
}

Iterable<Script> _rolls(AnimationRef ref) sync* {
  yield ref.stage("one", (ref) sync* {
    ref.set(_dice, random.nextInt(1 << 30));
  });
}

Iterable<Script> _rests(AnimationRef ref) sync* {
  yield ref.stage("one", (ref) sync* {});
}

extension on Presentor {
  /// Presses next and gives the step a second of frames to play, [times]
  /// times.
  void pressNext(int times) {
    for (var press = 0; press < times; press++) {
      nextStage();
      for (var frame = 0; frame < 60; frame++) {
        tick(elapsed.frameAfter);
      }
    }
  }
}

void main() {
  const deck = [
    _Chapter(_raise, id: "raise"),
    _Chapter(_raiseFurther, id: "raiseFurther"),
    _Chapter(_rests, id: "rests"),
  ];

  Presentor present(
    List<Slide> slides, {
    PresentationPosition start = PresentationPosition.start,
  }) {
    final presentor = Presentor(
      signals: Signals(),
      slides: slides,
      start: start,
    );
    addTearDown(presentor.dispose);
    return presentor;
  }

  test("a chapter starts from the world the chapter before it left", () {
    final play = Playthrough(deck);

    expect(
      play.worldAt(0)[_height],
      isNull,
      reason: "Nothing has happened before the first chapter",
    );
    expect(
      play.worldAt(1)[_height]?.value,
      20,
      reason: "The second chapter should start where the first one ended",
    );
    expect(
      play.worldAt(2)[_height]?.value,
      30,
      reason: "Each chapter should build on the one before it",
    );
  });

  test("the play knows the notes and timing of a chapter in its deck", () {
    final steps = Playthrough(deck).steps(1);

    expect(steps, hasLength(2));
    expect(steps.first.notes.single.text, "Higher still.");
    expect(
      steps.first.duration,
      greaterThanOrEqualTo(300.ms),
      reason: "A stage should last as long as it animates",
    );
  });

  test("jumping to a slide shows what playing up to it shows", () {
    final played = present(deck)
      ..tick(Duration.zero)
      ..tick(1.seconds)
      ..pressNext(1);
    final jumped = present(deck, start: const PresentationPosition(1));

    expect(played.position.value, const PresentationPosition(1));
    expect(jumped.signals.read(_height), played.signals.read(_height));
    expect(
      jumped.signals.read(_height),
      25,
      reason: "A jump should start from what the earlier slide left behind",
    );
  });

  test("jumping to a stage shows it without playing its slide again", () {
    var runs = 0;
    Iterable<Script> counted(AnimationRef ref) sync* {
      runs++;
      yield* _raiseFurther(ref);
    }

    final slides = [
      const _Chapter(_raise, id: "raise"),
      _Chapter(counted, id: "counted"),
    ];
    final presentor = present(slides);
    presentor.playthrough.stageCount(1);
    final runsToPlayThrough = runs;

    presentor.jumpTo(const PresentationPosition(1, 1));

    expect(presentor.position.value, const PresentationPosition(1, 1));
    expect(
      presentor.signals.read(_height),
      30,
      reason: "The jump should show the world at the end of the stage",
    );
    expect(
      runs,
      runsToPlayThrough,
      reason:
          "The playthrough keeps the world at the end of every stage, so a "
          "look at a stage should not play the slide again",
    );
  });

  test("a jump to a stage plays on from it as the slide would", () {
    final presentor = present(deck)
      ..jumpTo(const PresentationPosition(1))
      ..pressNext(1);

    expect(presentor.position.value, const PresentationPosition(1, 1));
    expect(
      presentor.signals.read(_height),
      30,
      reason: "Next after a jump should play the next stage from the jump",
    );

    presentor.previousStage();
    expect(presentor.signals.read(_height), 25);
  });

  test("going back a slide shows its last stage on its own start", () {
    final presentor = present(deck, start: const PresentationPosition(2))
      ..previousSlide();

    expect(presentor.position.value, const PresentationPosition(1, 1));
    expect(
      presentor.signals.read(_height),
      30,
      reason: "Going back should not play a slide on a later slide's world",
    );

    presentor.previousStage();
    expect(presentor.signals.read(_height), 25);
  });

  test("a loop next to the script stands where the audience saw it", () {
    final presentor = present(const [
      _Chapter(_counts, id: "counts"),
      _Chapter(_rests, id: "rests"),
    ])..jumpTo(PresentationPosition.start);
    expect(
      presentor.signals.read(_rounds),
      4,
      reason:
          "A loop should have played for as long as the stage took, not "
          "once per step of the script",
    );
  });

  test("a loop a script starts ends with its chapter", () {
    final play = Playthrough(const [
      _Chapter(_counts, id: "counts"),
      _Chapter(_rests, id: "rests"),
    ]);
    final atStart = play.worldAt(1)[_rounds]?.value;

    final presentor = present(play.slides, start: const PresentationPosition(1))
      ..tick(5.seconds);

    expect(
      presentor.signals.read(_rounds),
      atStart,
      reason: "A world holds signals only, so the loop should not play on",
    );
  });

  test("a chapter makes the same random choices however it is reached", () {
    const slides = [
      _Chapter(_rests, id: "rests"),
      _Chapter(_rolls, id: "rolls"),
    ];
    final played = present(slides)
      ..tick(Duration.zero)
      ..tick(1.seconds)
      ..pressNext(1);
    final jumped = present(slides, start: const PresentationPosition(1));

    expect(
      Playthrough(slides).worldAt(2)[_dice]?.value,
      jumped.signals.read(_dice),
    );
    expect(played.signals.read(_dice), jumped.signals.read(_dice));
  });

  test("a presentor given a world starts its deck from it", () {
    final signals = Signals()..set(_height, 100.0);
    final presentor = Presentor(
      signals: signals,
      slides: const [_Chapter(_raiseFurther, id: "raiseFurther")],
    );
    addTearDown(presentor.dispose);
    presentor
      ..tick(Duration.zero)
      ..tick(1.seconds)
      ..pressNext(1)
      ..previousStage();

    expect(
      signals.read(_height),
      105,
      reason: "Going back should restore the world the deck started from",
    );
  });

  group("with other overrides", () {
    Iterable<Script> climbs(AnimationRef ref) sync* {
      yield ref.stage("climb", (ref) sync* {
        yield ref.beat("rise", 400.ms, (time) => _height(10, time));
        yield ref.beat("settle", 200.ms, (time) => _height(8, time));
      });
      yield ref.stage("rest", (ref) sync* {
        yield ref.beat("fall", 300.ms, (time) => _height(0, time));
      });
      yield _height(20, 500.ms);
    }

    final slides = [
      const _Chapter(_counts, id: "before"),
      _Chapter(climbs, id: "climbs"),
      const _Chapter(_counts, id: "after"),
      const _Chapter(_rolls, id: "rolls"),
    ];
    final changes = {
      "a hold": Overrides({StudioSetting.hold.on("climbs/climb"): 3.seconds}),
      "a hold of the last stage": Overrides({
        StudioSetting.hold.on("climbs/rest"): 2.seconds,
      }),
      "a beat": Overrides({
        StudioSetting.length.on("climbs/climb/rise"): 900.ms,
      }),
      "a wait before a beat": Overrides({
        StudioSetting.wait.on("climbs/climb/rise"): 300.ms,
      }),
      "a wait between two beats": Overrides({
        StudioSetting.wait.on("climbs/climb/settle"): 700.ms,
      }),
      "a wait and a length together": Overrides({
        StudioSetting.wait.on("climbs/climb/settle"): 250.ms,
        StudioSetting.length.on("climbs/climb/settle"): 100.ms,
      }),
    };

    test("a forecast keeps a secret of the exit secret", () {
      final slides = [
        _Chapter((ref) sync* {
          yield ref.stage("ask", (ref) => [wait(100.ms)]);
          ref.say("It is Paris.", secret: true);
          yield wait(100.ms);
        }, id: "quiz"),
      ];
      final before = Playthrough(slides)..playAhead(() => true);
      final sliced = before.withOverrides(
        Overrides({StudioSetting.hold.on("quiz/ask"): 3.seconds}),
      );
      final expected = sliced.expectedSteps(0).last;
      expect(
        sliced.isPlayed,
        isFalse,
        reason: "these steps are a forecast and not a play",
      );
      expect(
        [
          ...expected.notes,
          ...expected.exit!.notes,
        ].map((it) => it.covered.text),
        everyElement("A secret note"),
        reason: "moving a note in time should not give its answer away",
      );
      expect(
        expected.exit!.notes.single.at,
        greaterThan(before.steps(0).last.exit!.notes.single.at),
        reason: "the note moves with the longer hold",
      );
    });

    for (final MapEntry(key: name, value: overrides) in changes.entries) {
      test("$name plays as a play of its own does, in slices too", () {
        final before = Playthrough(slides)..playAhead(() => true);
        final whole = Playthrough(slides, overrides: overrides);
        final sliced = before.withOverrides(overrides);

        expect(
          [for (var i = 0; i < 4; i++) sliced.expectedSteps(i)],
          [
            for (var i = 0; i < 4; i++) whole.steps(i),
          ].map((steps) => hasLength(steps.length)),
          reason: "A forecast should have every stage",
        );
        for (final (index, step) in sliced.expectedSteps(1).indexed) {
          final played = whole.steps(1)[index];
          expect(
            (step.startFrame, step.lengthFrames, step.restFrames),
            (played.startFrame, played.lengthFrames, played.restFrames),
            reason: "The forecast of ${step.key} should come true",
          );
        }
        expect(
          sliced.isPlayed,
          isFalse,
          reason: "A forecast should not play the changed chapters",
        );

        var slices = 0;
        while (!sliced.isPlayed) {
          var looks = 0;
          sliced.playAhead(() => looks++ == 0);
          slices++;
        }
        expect(
          slices,
          greaterThan(3),
          reason: "Playing ahead should stop between two slices",
        );
        for (var chapter = 0; chapter < slides.length; chapter++) {
          expect(
            sliced.steps(chapter),
            whole.steps(chapter),
            reason: "Chapter $chapter should play the same in slices",
          );
          for (final signal in [_height, _rounds, _dice]) {
            expect(
              sliced.worldAt(chapter)[signal]?.value,
              whole.worldAt(chapter)[signal]?.value,
              reason: "Chapter $chapter should start from the same world",
            );
          }
        }
        expect(
          [for (var i = 0; i < 4; i++) sliced.shares(i, before)],
          [true, false, false, false],
          reason: "Only the chapters before the change should be kept",
        );
      });
    }

    group("a changed knob", () {
      final lift = Knob.number("lift", 1);
      final chapters = [
        const _Chapter(_counts, id: "before"),
        _Chapter((ref) sync* {
          yield ref.stage("lift", (ref) sync* {
            yield _height(ref.read(lift), 1.seconds);
          });
        }, id: "lifts"),
        const _Chapter(_counts, id: "after"),
      ];
      final higher = Overrides({StudioSetting.knob.on("lift"): 5});

      test("plays the talk again from the first script that reads it", () {
        final before = Playthrough(chapters)..playAhead(() => true);
        final after = before.withOverrides(higher)..playAhead(() => true);
        expect(
          [for (var i = 0; i < 3; i++) after.shares(i, before)],
          [true, false, false],
          reason: "no script before that one can tell the difference",
        );
        expect(
          after.worldAt(2)[_height]?.value,
          5,
          reason: "the slide after it should start from what it moved",
        );
      });

      test("plays nothing again when only widgets read it", () {
        final before = Playthrough(chapters)..playAhead(() => true);
        final after = before.withOverrides(
          Overrides({StudioSetting.knob.on("size"): 2.0}),
        );
        expect(
          after.isPlayed,
          isTrue,
          reason: "the scripts of the talk go as they did",
        );
      });

      test("is tried on one slide without playing what comes before", () {
        final before = Playthrough(chapters)..playAhead(() => true);
        final tried = before.trying(higher, chapter: 1);
        expect(
          tried.shares(0, before),
          isTrue,
          reason: "the slides before it should not play again",
        );
        tried.steps(1);
        expect(
          tried.worldAt(2)[_height]?.value,
          5,
          reason: "the slide that is shown should play with the new value",
        );
      });

      test("is tried without playing the slide when only widgets read it", () {
        final before = Playthrough(chapters)..playAhead(() => true);
        final tried = before.trying(
          Overrides({StudioSetting.knob.on("size"): 2.0}),
          chapter: 1,
        );
        expect(
          tried.shares(1, before),
          isTrue,
          reason: "a slide whose script does not read it goes as it did",
        );
      });

      test("is tried on a later slide with what it left there", () {
        final before = Playthrough([
          ...chapters,
          const _Chapter(_counts, id: "last"),
        ])..playAhead(() => true);
        final tried = before.trying(higher, chapter: 3);
        final whole = before.withOverrides(higher)..playAhead(() => true);
        expect(
          tried.worldAt(3)[_height]?.value,
          whole.worldAt(3)[_height]?.value,
          reason: "nothing should jump once the whole talk was played",
        );
        expect(
          [for (var i = 0; i < 3; i++) tried.shares(i, before)],
          [true, false, true],
          reason: "only the slide whose script reads it should play again",
        );
      });

      test("is tried on a later slide that has moved it since", () {
        final before = Playthrough([
          ...chapters,
          _Chapter((ref) sync* {
            yield ref.stage("sets", (ref) sync* {
              yield _height(7, 1.seconds);
            });
          }, id: "sets"),
          const _Chapter(_counts, id: "last"),
        ])..playAhead(() => true);
        expect(
          before.trying(higher, chapter: 4).worldAt(4)[_height]?.value,
          7,
          reason: "what a slide after it gave should stay",
        );
      });
    });
  });

  test("a jump to a later stage plays on to what a jump there shows", () {
    final slides = [
      _Chapter((ref) sync* {
        yield* _counts(ref);
        yield* _raiseFurther(ref);
      }),
    ];
    Presentor open() => present(slides);
    final near = open()..jumpTo(PresentationPosition.start, time: 200.ms);
    const later = PresentationPosition(0, 2);
    expect(
      near.playsOnTo(later, 100.ms),
      isTrue,
      reason:
          "A later stage of the slide should not need a play from its start",
    );
    near.jumpTo(later, time: 100.ms);
    final fresh = open()..jumpTo(later, time: 100.ms);
    for (final signal in [_height, _rounds]) {
      expect(
        near.signals.read(signal),
        fresh.signals.read(signal),
        reason: "Both ways should lead to the same world",
      );
    }
  });
}
