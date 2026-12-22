import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

/// A slide whose script is [script]; its id is its class name, `Launch`.
class Launch extends Slide {
  const Launch(this.script);

  @override
  String get id => "Launch";

  final AnimationGenerator script;

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Performer> animation(AnimationRef ref) => script(ref);
}

/// A slide like [Launch] that names its own id.
class _Renamed extends Launch {
  const _Renamed(super.script);

  @override
  String get id => "landing";
}

final _height = Signal.constant(0.0, debugLabel: "height");
final _speed = Signal.constant(0.0, debugLabel: "speed");
final _rounds = Signal.constant(0, debugLabel: "rounds");

/// One frame as a film at 60 frames a second steps it: a whole number of
/// microseconds, a little shorter than a sixtieth of a second.
const _filmFrame = Duration(microseconds: 16666);

/// The steps of [slide] played through on its own with [overrides].
List<ScriptStep> _steps(Slide slide, {Overrides overrides = Overrides.none}) =>
    Playthrough([slide], overrides: overrides).steps(0);

/// The value of [signal] in a presentor of [slides] at [stage] of the first
/// slide, [time] after next was pressed for it.
double _seek(
  List<Slide> slides,
  Signal<double> signal, {
  required int stage,
  required Duration time,
  Overrides overrides = Overrides.none,
}) {
  final presentor = Presentor(
    signals: Signals(overrides: overrides),
    slides: slides,
  )..jumpTo(PresentationPosition(0, stage), time: time);
  addTearDown(presentor.dispose);
  return presentor.signals.read(signal);
}

/// A linear move of [_height] to 1 over [time].
Choreographer _climb(Duration time) => _height(1.0, time, curve: Curves.linear);

void main() {
  setUp(Playthrough.forgetShared);

  group("stage blocks", () {
    test("a stage block adds exactly one stage and ends in a wait", () {
      final steps = _steps(
        Launch((ref) sync* {
          yield* ref.stage("liftoff", (ref) sync* {
            yield* ref(_height(1.0, 1.seconds));
          });
          yield* ref.stage("orbit", (ref) sync* {
            yield* ref(_height(2.0, 500.ms));
          });
        }),
      );
      expect(steps, hasLength(2), reason: "Two stage blocks make two stages");
      expect(
        steps.first.duration,
        Animator.onFrame(1.seconds),
        reason: "The first stage rests on the frame its block has played",
      );
      expect(steps.map((step) => step.key), [
        "Launch/liftoff",
        "Launch/orbit",
      ], reason: "Each stage is keyed by the slide id and its name");

      final harness = AnimationHarness((ref) sync* {
        yield* ref.stage("liftoff", (ref) sync* {
          yield* ref(_height(1.0, 1.seconds));
        });
        ref.set(_rounds, 1);
      });
      final result = harness.run(3.seconds);
      expect(
        result,
        isA<Waiting>(),
        reason: "The block ends in a wait for the presenter",
      );
      expect(
        harness.read(_rounds),
        0,
        reason: "Nothing after the block plays before next",
      );
    });

    test("notes, plans and threads inside a block land in its stage", () {
      final steps = _steps(
        Launch((ref) sync* {
          yield* ref.stage("intro", (ref) sync* {
            ref
              ..say("Hello")
              ..plan(3.seconds)
              ..plant("rocket");
            yield* ref.waitFor(200.ms);
          });
          yield* ref.stage("liftoff", (ref) sync* {
            yield* ref.waitFor(100.ms);
            ref
              ..say("Up it goes")
              ..payOff("rocket");
          });
        }),
      );
      expect(steps.first.notes, [
        const ScriptNote("Hello"),
      ], reason: "The first block's note belongs to the first stage");
      expect(
        steps.first.planned,
        3.seconds,
        reason: "The first block's plan belongs to the first stage",
      );
      expect(steps.first.plants, [
        "rocket",
      ], reason: "The plant belongs to the stage that made it");
      expect(steps.last.notes.map((note) => note.text), [
        "Up it goes",
      ], reason: "The second block's note belongs to the second stage");
      expect(steps.last.payoffs, [
        "rocket",
      ], reason: "The payoff belongs to the second stage");
      expect(
        steps.last.planned,
        isNull,
        reason: "A plan stays a rehearsal budget of its own stage only",
      );
    });

    test("the same stage name twice in one play throws naming the key", () {
      expect(
        () => _steps(
          Launch((ref) sync* {
            yield* ref.stage("intro", (ref) sync* {});
            yield* ref.stage("intro", (ref) sync* {});
          }),
        ),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            "message",
            contains("Launch/intro"),
          ),
        ),
        reason: "A stage key must be unique in one play of the script",
      );
    });

    test("a stage block inside another throws", () {
      expect(
        () => _steps(
          Launch((ref) sync* {
            yield* ref.stage("outer", (ref) sync* {
              yield* ref.stage("inner", (ref) sync* {});
            });
          }),
        ),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            "message",
            contains("Launch/outer"),
          ),
        ),
        reason: "Stage blocks follow one another at the top of a script",
      );
    });

    test("the slide id is used in keys and can be named", () {
      final steps = _steps(
        _Renamed((ref) sync* {
          yield* ref.stage("touchdown", (ref) sync* {
            yield* ref.beat("flare", 200.ms, _climb);
          });
        }),
      );
      expect(
        steps.single.key,
        "landing/touchdown",
        reason: "A slide that names its id keys its stages by it",
      );
      expect(
        steps.single.beats.single.key,
        "landing/touchdown/flare",
        reason: "A beat is keyed below its stage",
      );
      expect(
        const Launch(_none).id,
        "Launch",
        reason: "A slide's id is its class name by default",
      );
    });

    test("a slide made with an id keys its stages by it", () {
      final steps = _steps(
        BulletPointSlide(id: "goals", title: "Goals", bullets: const ["One"]),
      );
      expect(
        steps.single.key,
        "goals/reveal",
        reason: "A template takes an id and names its stage reveal",
      );
      final perClick = _steps(
        BulletPointSlide(
          id: "steps",
          title: "Steps",
          bullets: const ["One", "Two"],
          reveal: Reveal.perClick,
        ),
      );
      expect(
        [for (final step in perClick) step.key],
        ["steps/reveal_1", "steps/reveal_2"],
        reason: "A reveal per click numbers a stage per element",
      );
    });

    test("a deck with two slides of one id throws naming the id", () {
      expect(
        () => Playthrough(const [Launch(_none), Launch(_none)]),
        throwsA(
          isA<ArgumentError>().having(
            (error) => error.message,
            "message",
            allOf(contains('"Launch"'), contains("same id")),
          ),
        ),
        reason: "Two slides of one class would share their keys",
      );
      expect(
        () => Playthrough([const Launch(_none), _Renamed(_none)]),
        returnsNormally,
        reason: "A slide with an id of its own is told apart",
      );
    });

    test("a slide played under another id keys its stages by that id", () {
      const slide = Launch(_oneStage);
      expect(
        () => Playthrough([slide, slide.withId("again")]),
        returnsNormally,
        reason: "A slide given another id is told apart from itself",
      );
      expect(
        [for (final step in _steps(slide.withId("again"))) step.key],
        ["again/liftoff"],
        reason: "The keys of a slide under another id start with that id",
      );
    });

    test("a slide under another id forwards every member of Slide", () {
      const slide = _Dressed(_oneStage);
      final renamed = slide.withId("again");
      final context = _FakeContext();
      expect(
        renamed.build(context),
        same(slide.build(context)),
        reason: "A slide under another id draws as the slide does",
      );
      expect(
        [
          renamed.hasFooter,
          renamed.label,
          renamed.heading,
          renamed.movesWhileWaiting,
          renamed.id,
          renamed.withId("third").id,
        ],
        [
          slide.hasFooter,
          slide.label,
          slide.heading,
          slide.movesWhileWaiting,
          "again",
          "third",
        ],
        reason: "Every getter of Slide is forwarded, and only the id differs",
      );
      final presentor = Presentor(signals: Signals(), slides: [renamed]);
      addTearDown(presentor.dispose);
      final ref = presentor.animationRef;
      expect(
        renamed.turn(ref).isCut,
        slide.turn(ref).isCut,
        reason: "A slide under another id turns in as the slide does",
      );
      final script = <Performer>[];
      expect(
        _Dressed((ref) => script).withId("again").animation(ref),
        same(script),
        reason: "A slide under another id plays the slide's script",
      );
    });

    test("a slide played under another id plays and looks the same", () {
      const slide = _Dressed(_oneStage);
      final renamed = slide.withId("again");
      expect(
        [renamed.hasFooter, renamed.label, renamed.heading],
        [slide.hasFooter, slide.label, slide.heading],
        reason: "A slide under another id keeps its footer, label and heading",
      );
      expect(
        renamed.movesWhileWaiting,
        slide.movesWhileWaiting,
        reason:
            "A slide under another id keeps moving while it waits as before",
      );
      expect(
        [for (final step in _steps(renamed)) step.duration],
        [for (final step in _steps(slide)) step.duration],
        reason: "A slide under another id plays its own script",
      );
    });
  });

  group("beats", () {
    test("a beat hands its length to its body and ends on time even when "
        "its body runs longer", () {
      Duration? handed;
      final slide = Launch((ref) sync* {
        yield* ref.stage("liftoff", (ref) sync* {
          yield* ref.beat("climb", 1.seconds, (time) {
            handed = time;
            return _height(1.0, time * 3, curve: Curves.linear);
          });
          yield* ref.beat("hover", 100.ms, (time) => _speed(1.0, time));
        });
      });
      final steps = _steps(slide);
      expect(handed, 1.seconds, reason: "The body gets the beat's length");
      final [climb, hover] = steps.single.beats;
      expect(
        climb.start,
        Duration.zero,
        reason: "The beat starts with its stage",
      );
      expect(
        climb.length,
        1.seconds,
        reason: "The timeline lists the beat's length",
      );
      expect(
        hover.start,
        1.seconds,
        reason: "The next beat starts exactly at the end of the first",
      );
      expect(
        _seek([slide], _height, stage: 0, time: 2.seconds),
        closeTo(2 / 3, 0.01),
        reason: "The longer move plays on beside the script",
      );
      expect(
        _seek([slide], _height, stage: 0, time: 3.seconds),
        1.0,
        reason: "The longer move ends at its own length",
      );
    });

    test("a beat's length is overridden by Overrides", () {
      Duration? handed;
      final slide = Launch((ref) sync* {
        yield* ref.stage("liftoff", (ref) sync* {
          yield* ref.beat("climb", 1.seconds, (time) {
            handed = time;
            return _climb(time);
          });
          yield* ref.beat("hover", 100.ms, (time) => _speed(1.0, time));
        });
      });
      final steps = _steps(
        slide,
        overrides: Overrides({
          StudioSetting.length.on("Launch/liftoff/climb"): 2.seconds,
        }),
      );
      expect(handed, 2.seconds, reason: "The body gets the overridden length");
      final [climb, hover] = steps.single.beats;
      expect(
        hover.start,
        2.seconds,
        reason: "The beat ends at its overridden length",
      );
      expect(
        climb.length,
        2.seconds,
        reason: "The timeline lists the overridden length",
      );
    });

    test("a beat waits before it starts when the Overrides say so", () {
      final slide = Launch((ref) sync* {
        yield* ref.stage("liftoff", (ref) sync* {
          yield* ref.beat("climb", 1.seconds, _climb);
          yield* ref.beat(
            "hover",
            100.ms,
            (time) => _speed(1.0, time),
            marks: {"still": 0.5},
          );
          yield* ref.beat("land", 200.ms, (time) => _speed(0, time));
        });
      });
      const hover = "Launch/liftoff/hover";
      final [climb, waited, land] = _steps(
        slide,
        overrides: Overrides({StudioSetting.wait.on(hover): 400.ms}),
      ).single.beats;
      expect(
        (climb.start, climb.length, climb.wait),
        (Duration.zero, 1.seconds, Duration.zero),
        reason: "The beat before the wait should stay as it was",
      );
      expect(
        (waited.start, waited.length, waited.wait),
        (1400.ms, 100.ms, 400.ms),
        reason: "The beat should start later and keep its length",
      );
      expect(
        waited.marks["$hover@still"],
        50.ms,
        reason: "A mark should stay in its place within the beat",
      );
      expect(
        land.start,
        1500.ms,
        reason: "What comes after the beat should move along",
      );
      final paused = Launch((ref) sync* {
        yield* ref.stage("liftoff", (ref) sync* {
          yield* ref.beat("climb", 1.seconds, _climb);
          yield* ref.beat(
            "hover",
            100.ms,
            (time) => _speed(1.0, time),
            wait: 300.ms,
          );
        });
      });
      Duration startWith(Overrides overrides) =>
          _steps(paused, overrides: overrides).single.beats.last.start;
      expect(
        startWith(Overrides.none),
        1300.ms,
        reason: "A beat should wait as its code says",
      );
      expect(
        startWith(Overrides({StudioSetting.wait.on(hover): 100.ms})),
        1100.ms,
        reason: "The Overrides should be able to shorten the wait of the code",
      );
      expect(
        () => Beat("hover", 1.seconds, _climb, wait: -1.ms),
        throwsArgumentError,
        reason: "Code should not be able to give a negative wait",
      );
      expect(
        _steps(
          slide,
          overrides: Overrides({StudioSetting.wait.on(hover): Duration.zero}),
        ),
        _steps(slide),
        reason: "A wait of nothing should play as the code does",
      );
      expect(
        () => _steps(
          slide,
          overrides: Overrides({StudioSetting.wait.on(hover): -1.ms}),
        ),
        throwsArgumentError,
        reason: "A beat cannot start before its code reaches it",
      );
    });

    test(
      "a mark's time is overridden by Overrides and the body follows it",
      () {
        final slide = Launch((ref) sync* {
          yield* ref.stage("liftoff", (ref) sync* {
            yield* ref.beat("climb", 1.seconds, _climb, marks: {"arrive": 0.5});
          });
        });
        final overrides = Overrides({
          StudioSetting.at.on("Launch/liftoff/climb@arrive"): 300.ms,
        });
        expect(
          _seek([slide], _height, stage: 0, time: 300.ms),
          closeTo(0.3, 0.001),
          reason: "Without an override the move keeps its own speed",
        );
        expect(
          _seek([slide], _height, stage: 0, time: 300.ms, overrides: overrides),
          closeTo(0.5, 0.001),
          reason: "The moment marked at half the move plays at 300 ms",
        );
        expect(
          _seek(
            [slide],
            _height,
            stage: 0,
            time: 1.seconds,
            overrides: overrides,
          ),
          1.0,
          reason: "The bent body still ends with the beat",
        );
        final steps = _steps(slide, overrides: overrides);
        expect(steps.single.beats.single.marks, {
          "Launch/liftoff/climb@arrive": 300.ms,
        }, reason: "The timeline lists the mark at its overridden time");
        expect(_steps(slide).single.beats.single.marks, {
          "Launch/liftoff/climb@arrive": 500.ms,
        }, reason: "Without an override a mark lies at its share of the beat");
      },
    );

    test("a bent beat keeps the largest speed change between frames small", () {
      final at = 300.ms;
      final harness = AnimationHarness(
        (ref) sync* {
          yield* ref.stage("liftoff", (ref) sync* {
            yield* ref.beat("climb", 1.seconds, _climb, marks: {"arrive": 0.5});
          });
        },
        overrides: Overrides({StudioSetting.at.on("liftoff/climb@arrive"): at}),
      );
      final values = <double>[harness.read(_height)];
      harness.tick();
      for (var frame = 1; Animator.timeOf(frame) < 1.seconds; frame++) {
        harness.tick(Animator.timeOf(frame) - Animator.timeOf(frame - 1));
        values.add(harness.read(_height));
      }
      final speeds = [
        for (var index = 1; index < values.length; index++)
          values[index] - values[index - 1],
      ];
      final jumps = [
        for (var index = 2; index < speeds.length; index++)
          (speeds[index] - speeds[index - 1]).abs(),
      ];
      final largest = jumps.reduce((a, b) => a > b ? a : b);
      const frame = 1 / Animator.framesPerSecond;
      final split = (0.5 / 0.3 - 0.5 / 0.7) * frame;
      expect(
        values[18],
        closeTo(0.5, 0.01),
        reason: "The mark lands near its overridden time",
      );
      expect(
        largest,
        lessThan(split / 3),
        reason:
            "A bend changes speed far less per frame than a hard split at "
            "the mark, which jumps by $split",
      );
    });

    test("seeking and going back a stage inside a bent beat agree", () {
      final slide = Launch((ref) sync* {
        yield* ref.stage("ready", (ref) sync* {
          yield* ref.waitFor(100.ms);
        });
        yield* ref.stage("liftoff", (ref) sync* {
          yield* ref.beat(
            "climb",
            1.seconds,
            (time) => _height(1.0, time * 2, curve: Curves.linear),
            marks: {"arrive": 0.25, "turn": 0.5},
          );
        });
        yield* ref.stage("coast", (ref) sync* {});
      });
      final overrides = Overrides({
        StudioSetting.at.on("Launch/liftoff/climb@arrive"): 400.ms,
        StudioSetting.at.on("Launch/liftoff/climb@turn"): 600.ms,
      });
      final playing = Presentor(
        signals: Signals(overrides: overrides),
        slides: [slide],
      );
      addTearDown(playing.dispose);
      for (final time in [100.ms, 400.ms, 700.ms, 1.seconds, 1500.ms]) {
        final onFrame = Animator.onFrame(time);
        playing.jumpTo(const PresentationPosition(0, 1), time: onFrame);
        expect(
          playing.signals.read(_height),
          _seek(
            [slide],
            _height,
            stage: 1,
            time: onFrame,
            overrides: overrides,
          ),
          reason: "Playing on and seeking from the start agree at $time",
        );
      }

      final back =
          Presentor(
              signals: Signals(overrides: overrides),
              slides: [slide],
            )
            ..nextStage()
            ..nextStage()
            ..nextStage();
      addTearDown(back.dispose);
      expect(
        back.position.value,
        const PresentationPosition(0, 1),
        reason: "Next played the bent stage to its rest",
      );
      final forward = back.signals.read(_height);
      expect(forward, greaterThan(0), reason: "The bent stage has moved");
      back
        ..nextStage()
        ..previousStage();
      expect(
        back.position.value,
        const PresentationPosition(0, 1),
        reason: "Back went to the bent stage",
      );
      expect(
        back.signals.read(_height),
        forward,
        reason: "Going back a stage shows the bent stage as it rested",
      );
      final rest = Playthrough([
        slide,
      ], overrides: overrides).steps(0)[1].duration;
      expect(
        _seek([slide], _height, stage: 1, time: rest, overrides: overrides),
        forward,
        reason: "Seeking to the rest of the bent stage shows the same world",
      );
    });

    test("threads and loops started inside a bent beat keep steady time", () {
      int roundsAt(Overrides overrides) {
        final harness = AnimationHarness(overrides: overrides, (ref) sync* {
          yield* ref.stage("liftoff", (ref) sync* {
            yield* ref.beat(
              "climb",
              1.seconds,
              (time) => _Starting(
                ref.loopScript("count", (ref) sync* {
                  yield* ref.waitFor(100.ms);
                  ref.update(_rounds, (rounds) => rounds + 1);
                }),
                _climb(time),
              ),
              marks: {"arrive": 0.5},
            );
          });
        })..playFrames(550.ms);
        return harness.read(_rounds);
      }

      expect(
        roundsAt(
          Overrides({StudioSetting.at.on("liftoff/climb@arrive"): 200.ms}),
        ),
        roundsAt(Overrides.none),
        reason: "A loop started in a bent beat counts rounds on steady time",
      );
      expect(roundsAt(Overrides.none), 5, reason: "Five rounds fit in 550 ms");
    });

    test("a beat works as a choreographer in a loop", () {
      final harness = AnimationHarness((ref) sync* {
        yield* ref.stage("fall", (ref) sync* {
          yield ref.loop(
            "bounce",
            () => [
              Beat(
                "drop",
                300.ms,
                (time) => _height(1.0, time * 2, curve: Curves.linear),
              ),
              _speed(1.0, 100.ms, curve: Curves.linear),
            ].sequence(),
          );
        });
      })..playFrames(350.ms);
      expect(
        harness.read(_speed),
        closeTo(0.5, 0.11),
        reason: "The step after the beat starts at its end, not its body's",
      );
      expect(
        harness.read(_height),
        closeTo(350 / 600, 0.03),
        reason: "The body plays on past the beat",
      );
      expect(
        () => harness.playFrames(2.seconds),
        returnsNormally,
        reason: "Each round of a named loop keys its beat anew",
      );
    });
  });

  group("beats keep their scope", () {
    List<String> beatKeys(AnimationGenerator script) => [
      for (final step in _steps(Launch(script)))
        for (final beat in step.beats) beat.key,
    ];

    test("beats in a sequence of a stage are keyed in that stage", () {
      expect(
        beatKeys(
          (ref) => ref.stage("fall", (ref) sync* {
            yield* ref(
              [
                Beat("drop", 100.ms, _climb),
                Beat("land", 100.ms, _climb),
              ].sequence(),
            );
          }),
        ),
        ["Launch/fall/drop", "Launch/fall/land"],
        reason:
            "A beat played inside a sequence belongs to the stage around it",
      );
    });

    test("beats in a thread started in a stage are keyed in that stage", () {
      expect(
        beatKeys(
          (ref) => ref.stage("fall", (ref) sync* {
            yield ref([Beat("drop", 100.ms, _climb)].sequence());
            yield* ref.waitFor(200.ms);
          }),
        ),
        ["Launch/fall/drop"],
        reason: "A thread started in a stage plays its beats in that stage",
      );
    });

    test("a beat looped as a choreographer counts its rounds", () {
      expect(
        beatKeys(
          (ref) => ref.stage("fall", (ref) sync* {
            yield* ref(Beat("drop", 100.ms, _climb).loop("bounce", times: 2));
          }),
        ),
        ["Launch/fall/bounce#1/drop", "Launch/fall/bounce#2/drop"],
        reason: "Rounds of a looped beat are scopes of their own",
      );
    });

    test("beats in an actor's behaviour are keyed by the actor", () {
      final lamp = _lamp((ref) sync* {
        yield* ref.beat("blink", 100.ms, _climb);
        yield* ref.loop("drop", () => Beat("fall", 100.ms, _climb), times: 2);
      });
      expect(
        beatKeys(
          (ref) => ref.stage("lit", (ref) sync* {
            yield* ref(lamp.enter());
            yield* ref.waitFor(400.ms);
          }),
        ),
        ["@lamp/blink", "@lamp/drop#1/fall", "@lamp/drop#2/fall"],
        reason: "A behaviour keys its beats by its actor, rounds as usual",
      );
    });

    test("an actor that comes back plays its behaviour's beats again", () {
      final lamp = _lamp((ref) sync* {
        yield* ref.beat("blink", 100.ms, _climb);
      });
      expect(
        beatKeys(
          (ref) => ref.stage("lit", (ref) sync* {
            yield* ref(lamp.enter());
            yield* ref.waitFor(200.ms);
            yield* ref(lamp.leave());
            yield* ref.waitFor(100.ms);
            yield* ref(lamp.enter());
            yield* ref.waitFor(200.ms);
          }),
        ),
        ["@lamp/blink", "@lamp/blink"],
        reason: "A behaviour that starts again reaches its keys again",
      );
    });
  });

  group("marks", () {
    test("two marks at one share are rejected naming the beat and mark", () {
      expect(
        () =>
            Beat("climb", 1.seconds, _climb, marks: {"hit": 0.5, "flash": 0.5}),
        throwsA(
          isA<ArgumentError>().having(
            (error) => error.message,
            "message",
            allOf(contains("climb"), contains("flash"), contains("hit")),
          ),
        ),
        reason: "Equal shares leave the bend without a slope",
      );
    });

    Slide marked() => Launch((ref) sync* {
      yield* ref.stage("liftoff", (ref) sync* {
        yield* ref.beat(
          "climb",
          1.seconds,
          _climb,
          marks: {"arrive": 0.25, "turn": 0.5},
        );
      });
    });

    test("mark times out of order are rejected naming the beat and mark", () {
      expect(
        () => _steps(
          marked(),
          overrides: Overrides({
            StudioSetting.at.on("Launch/liftoff/climb@turn"): 100.ms,
          }),
        ),
        throwsA(
          isA<ArgumentError>().having(
            (error) => error.message,
            "message",
            allOf(contains("Launch/liftoff/climb"), contains("turn")),
          ),
        ),
        reason: "A mark moved before an earlier mark breaks their order",
      );
    });

    test("a mark time outside its beat is rejected naming beat and mark", () {
      expect(
        () => _steps(
          marked(),
          overrides: Overrides({
            StudioSetting.at.on("Launch/liftoff/climb@turn"): 2.seconds,
          }),
        ),
        throwsA(
          isA<ArgumentError>().having(
            (error) => "${error.name} ${error.message}",
            "name and message",
            allOf(contains("Launch/liftoff/climb"), contains("turn")),
          ),
        ),
        reason: "A mark must lie inside its beat",
      );
    });

    test("a thread waiting on a move that ends at a moved mark wakes at the "
        "retimed moment", () {
      final slide = Launch((ref) sync* {
        yield* ref.stage("liftoff", (ref) sync* {
          yield ref.loopScript("watch", (ref) sync* {
            yield* ref.waitUntil(() => ref.read(_height) >= 0.5);
            yield* ref(_speed(1.0, 1.seconds, curve: Curves.linear));
          }, times: 1);
          yield* ref.beat(
            "climb",
            1.seconds,
            (time) => [
              _height(0.5, time ~/ 2, curve: Curves.linear),
              _height(1.0, time ~/ 2, curve: Curves.linear),
            ].sequence(),
            marks: {"arrive": 0.5},
          );
        });
      });
      expect(
        _seek(
          [slide],
          _speed,
          stage: 0,
          time: 800.ms,
          overrides: Overrides({
            StudioSetting.at.on("Launch/liftoff/climb@arrive"): 300.ms,
          }),
        ),
        closeTo(0.5, 0.001),
        reason: "The move reaches the mark at 300 ms, so the wait ends there",
      );
    });
  });

  group("key grammar", () {
    Matcher namesBad(String text) => throwsA(
      isA<ArgumentError>().having(
        (error) => "${error.message}",
        "message",
        contains('"$text"'),
      ),
    );

    for (final bad in ["a/b", "a#2", "a@b", ""]) {
      test('the name "$bad" is rejected everywhere it makes a key', () {
        expect(
          () => _steps(Launch((ref) => ref.stage(bad, (ref) sync* {}))),
          namesBad(bad),
          reason: "A stage name may not hold a key separator",
        );
        expect(
          () => Beat(bad, 100.ms, _climb),
          namesBad(bad),
          reason: "A beat name may not hold a key separator",
        );
        expect(
          () => Beat("climb", 100.ms, _climb, marks: {bad: 0.5}),
          namesBad(bad),
          reason: "A mark name may not hold a key separator",
        );
        expect(
          () => _steps(
            Launch((ref) sync* {
              yield ref.loop(bad, () => Beat("drop", 100.ms, _climb));
            }),
          ),
          namesBad(bad),
          reason: "A loop name may not hold a key separator",
        );
        expect(
          () => Playthrough([const Launch(_none).withId(bad)]),
          namesBad(bad),
          reason: "A slide id may not hold a key separator",
        );
        expect(
          () => _steps(
            Launch((ref) sync* {
              yield* ref(_lamp((ref) sync* {}, name: bad).enter());
            }),
          ),
          namesBad(bad),
          reason: "An actor that plays a behaviour may not hold one either",
        );
      });
    }
  });

  group("named loops", () {
    test("loop rounds are scoped and counted", () {
      final steps = _steps(
        Launch((ref) sync* {
          yield* ref.stage("liftoff", (ref) sync* {
            yield ref.loopScript("orbit", (ref) sync* {
              yield* ref.beat("lap", 100.ms, _climb);
            }, times: 3);
            yield* ref.waitFor(400.ms);
          });
        }),
      );
      expect(steps.single.beats.map((beat) => beat.key), [
        "Launch/liftoff/orbit#1/lap",
        "Launch/liftoff/orbit#2/lap",
        "Launch/liftoff/orbit#3/lap",
      ], reason: "Each round of a named loop is a scope of its own");
      expect(steps.single.beats.map((beat) => beat.start), [
        Duration.zero,
        100.ms,
        200.ms,
      ], reason: "Each round's beat starts where the round before ended");
    });

    test("a named loop of choreographers scopes its rounds too", () {
      final steps = _steps(
        Launch((ref) sync* {
          yield* ref.stage("liftoff", (ref) sync* {
            yield ref.loop(
              "pulse",
              () => Beat("beat", 100.ms, _climb),
              times: 2,
            );
            yield* ref.waitFor(250.ms);
          });
        }),
      );
      expect(steps.single.beats.map((beat) => beat.key), [
        "Launch/liftoff/pulse#1/beat",
        "Launch/liftoff/pulse#2/beat",
      ], reason: "A beat made by a round's choreographer gets the round scope");
    });

    test("a real duplicate beat throws while loop repeats are allowed", () {
      expect(
        () => _steps(
          Launch((ref) sync* {
            yield* ref.stage("liftoff", (ref) sync* {
              yield* ref.beat("climb", 100.ms, _climb);
              yield* ref.beat("climb", 100.ms, _climb);
            });
          }),
        ),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            "message",
            contains("Launch/liftoff/climb"),
          ),
        ),
        reason: "Two beats of one name in one stage share a key",
      );
      expect(
        () => _steps(
          Launch((ref) sync* {
            yield* ref.stage("liftoff", (ref) sync* {
              yield ref.loopScript("orbit", (ref) sync* {
                yield* ref.beat("lap", 100.ms, _climb);
              }, times: 4);
              yield* ref.waitFor(500.ms);
            });
          }),
        ),
        returnsNormally,
        reason: "The rounds of a loop are not duplicates",
      );
    });
  });

  group("stage holds", () {
    final slide = Launch((ref) sync* {
      yield* ref.stage("liftoff", (ref) sync* {
        yield* ref.beat("climb", 1.seconds, _climb);
      });
      yield* ref.stage("orbit", (ref) sync* {
        yield* ref.waitFor(200.ms);
      });
    });

    test("a stage hold from Overrides places the next stage start on the "
        "expected frame", () {
      final steps = _steps(
        slide,
        overrides: Overrides({
          StudioSetting.hold.on("Launch/liftoff"): 1500.ms,
        }),
      );
      expect(
        steps.first.length,
        Animator.onFrame(1500.ms),
        reason:
            "The stage stays up for its hold, on the frame a presentation presses next on",
      );
      expect(
        steps.last.start,
        Animator.onFrame(1500.ms),
        reason: "The next stage starts on the frame of the hold",
      );
      expect(
        steps.first.hold,
        1500.ms,
        reason: "The step tells the hold it was given",
      );

      final short = _steps(
        slide,
        overrides: Overrides({StudioSetting.hold.on("Launch/liftoff"): 500.ms}),
      );
      expect(
        short.last.start,
        Animator.onFrame(1.seconds),
        reason: "A hold shorter than the stage's motion presses at its rest",
      );
    });

    test("without a hold the stage stays up for its rest", () {
      final steps = _steps(slide);
      expect(steps.first.hold, isNull, reason: "No hold was given");
      expect(
        steps.last.start,
        Animator.onFrame(1.seconds),
        reason: "Next is pressed as the stage comes to rest",
      );
    });
  });

  group("autoplay", () {
    /// Ticks [presentor] a film frame at a time for [frames] frames.
    void film(Presentor presentor, int frames) {
      for (var frame = 0; frame <= frames; frame++) {
        presentor.tick(_filmFrame * frame);
      }
    }

    test("a stage held to land on a frame lands on that frame", () {
      final slide = Launch((ref) sync* {
        yield* ref.stage("liftoff", (ref) sync* {});
        yield* ref.stage("orbit", (ref) sync* {});
      });
      final presentor = Presentor(
        signals: Signals(
          overrides: Overrides({
            StudioSetting.hold.on("Launch/liftoff"): 1.seconds,
          }),
        ),
        slides: [slide],
        autoplay: const Autoplay(loop: false),
      );
      addTearDown(presentor.dispose);
      film(presentor, 59);
      expect(
        presentor.position.value,
        PresentationPosition.start,
        reason: "A frame before the hold the stage is still up",
      );
      film(presentor, 60);
      expect(
        presentor.position.value,
        const PresentationPosition(0, 1),
        reason: "The 60th frame of a film is the frame of a 1 second hold",
      );
    });

    test("one rule says when next is pressed", () {
      const autoplay = StagePacing.planned(Duration(seconds: 4));
      expect(
        autoplay.pressAt(rest: 18, hold: 1.seconds, planned: 2.seconds),
        60,
        reason: "A hold wins over the plan and the step, in whole frames",
      );
      expect(
        autoplay.pressAt(rest: 18, planned: 2.seconds),
        120,
        reason: "Without a hold an autoplay presses at the plan",
      );
      expect(
        const StagePacing.afterRest().pressAt(rest: 18, planned: 2.seconds),
        18,
        reason: "Without a hold a play through presses at the rest",
      );
      expect(
        StagePacing.afterRest(500.ms).pressAt(rest: 18),
        48,
        reason: "A play through presses its time past the rest",
      );
      expect(
        autoplay.pressAt(rest: 90, hold: 1.seconds),
        90,
        reason: "Next is never pressed before the stage comes to rest",
      );
      expect(
        autoplay.pressAt(rest: 0, hold: 1017.ms),
        61,
        reason: "A hold presses on the frame nearest to it",
      );
    });

    test("autoplay presses next where the steps of the play say", () {
      final slide = Launch((ref) sync* {
        yield* ref.stage("liftoff", (ref) sync* {
          yield* ref.beat("climb", 1.seconds, _climb);
        });
        yield* ref.stage("orbit", (ref) sync* {
          yield* ref.waitFor(200.ms);
        });
        yield* ref.stage("land", (ref) sync* {});
      });
      final overrides = Overrides({
        StudioSetting.hold.on("Launch/liftoff"): 1500.ms,
        StudioSetting.hold.on("Launch/orbit"): 700.ms,
      });
      final steps = _steps(slide, overrides: overrides);
      final presentor = Presentor(
        signals: Signals(overrides: overrides),
        slides: [slide],
        autoplay: const Autoplay(loop: false),
      );
      addTearDown(presentor.dispose);
      var frame = 0;
      void filmTo(int last) {
        for (; frame <= last; frame++) {
          presentor.tick(_filmFrame * frame);
        }
      }

      for (final stage in [1, 2]) {
        final press =
            (steps[stage].start.inMicroseconds / _filmFrame.inMicroseconds)
                .round();
        filmTo(press - 1);
        expect(
          presentor.position.value.stage,
          stage - 1,
          reason: "A frame before the step's start the stage before is up",
        );
        filmTo(press);
        expect(
          presentor.position.value.stage,
          stage,
          reason:
              "Autoplay presses next on the film frame nearest the step's "
              "start, the frame a film shows it on",
        );
      }
    });

    test("a planned stage does not drift a frame", () {
      final slide = Launch((ref) sync* {
        yield* ref.stage("planned", (ref) sync* {
          ref.plan(1.seconds);
        });
        yield* ref.stage("next", (ref) sync* {});
      });
      final presentor = Presentor(
        signals: Signals(),
        slides: [slide],
        autoplay: const Autoplay(loop: false),
      );
      addTearDown(presentor.dispose);
      film(presentor, 60);
      expect(
        presentor.position.value,
        const PresentationPosition(0, 1),
        reason:
            "Film frames are a microsecond short of the grid, which must "
            "not push next a frame later",
      );
    });
  });
}

Iterable<Performer> _none(AnimationRef ref) sync* {}

/// A context for building a page that reads nothing from it.
class _FakeContext extends Fake implements BuildContext {}

/// An actor called [name] that plays [behaviour] while it is on stage.
BoxActor _lamp(AnimationGenerator behaviour, {String name = "lamp"}) =>
    BoxActor(
      name,
      Place.fill,
      (context) => const SizedBox(),
      behaviour: behaviour,
    );

/// Starts [thread] beside it, then plays [move].
class _Starting extends Choreographer {
  const _Starting(this.thread, this.move);

  final PerformerFactory thread;
  final Choreographer move;

  @override
  Performer generate(AnimationRef ref) => SequencePerformerFactory(
    performers: [
      MultiPerformer(performers: [thread]),
      move.generate(ref),
    ],
  );
}

Iterable<Performer> _oneStage(AnimationRef ref) sync* {
  yield* ref.stage("liftoff", (ref) sync* {
    yield* ref.waitFor(300.ms);
  });
}

/// A slide like [Launch] with its own page, turn, footer, label, heading
/// and motion.
class _Dressed extends Launch {
  const _Dressed(super.script);

  static const _page = SizedBox(width: 7);

  @override
  Widget build(BuildContext context) => _page;

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  bool get hasFooter => false;

  @override
  String get label => "Dressed";

  @override
  String get heading => "A heading";

  @override
  bool get movesWhileWaiting => true;
}
