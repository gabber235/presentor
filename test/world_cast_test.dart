import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

BoxActor _actor(String name, {Actor? parent}) => BoxActor(
  name,
  const Place.rect(Rect.fromLTWH(0, 0, 100, 100)),
  (context) => const SizedBox(),
  parent: parent,
);

class _Chapter extends Slide {
  const _Chapter(
    this.generator, {
    this.id = "_Chapter",
    Turn Function(AnimationRef ref)? turn,
  }) : _turn = turn;

  @override
  final String id;

  final ScriptGenerator generator;
  final Turn Function(AnimationRef ref)? _turn;

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Turn turn(AnimationRef ref) => _turn?.call(ref) ?? const Turn.cut();

  @override
  Iterable<Script> script(AnimationRef ref) => generator(ref);
}

extension on Presentor {
  /// Presses next and gives the step a second of frames to play.
  void pressNext() {
    nextStage();
    for (var frame = 0; frame < 60; frame++) {
      tick(elapsed.frameAfter);
    }
  }
}

void main() {
  test("a cast is equal to another with the same actors in the same order", () {
    final a = _actor("a");
    final b = _actor("b");

    expect(Cast([a, b]), Cast([a, b]));
    expect(Cast([a, b]).hashCode, Cast([a, b]).hashCode);
    expect(Cast([a, b]), isNot(Cast([b, a])));
    expect(const Cast().entered(a).entered(b).left(a), Cast([b]));
    expect(
      Cast([a]).entered(a),
      Cast([a]),
      reason: "An actor on stage should not enter a second time",
    );
  });

  for (final (name, places) in [
    ("itself", {"a": "a"}),
    ("an actor that stands in it", {"a": "b", "b": "a"}),
  ]) {
    test("a page turns while an actor stands in $name", () {
      final actors = {for (final name in places.keys) name: _actor(name)};
      final reported = <Object>[];
      final report = FlutterError.onError;
      FlutterError.onError = (details) => reported.add(details.exception);
      addTearDown(() => FlutterError.onError = report);
      final presentor = Presentor(
        signals: Signals(),
        slides: [
          _Chapter((ref) sync* {
            for (final MapEntry(key: name, value: parent) in places.entries) {
              final actor = actors[name]!;
              yield actor.fadeIn(duration: Duration.zero);
              ref.set(actor.place, Place.fill.inside(actors[parent]!));
            }
            yield ref.stage("one", (ref) => const []);
          }, id: "First"),
          _Chapter((ref) sync* {
            yield ref.stage("one", (ref) => const []);
          }, id: "Second"),
        ],
      )..tick(Duration.zero);
      addTearDown(presentor.dispose);
      presentor.pressNext();
      FlutterError.onError = report;
      expect(presentor.currentSlide?.id, "Second", reason: "the show goes on");
      expect(
        "$reported",
        contains(places.length == 1 ? '"a" in "a"' : '"a" in "b" in "a"'),
        reason: "and the error names who stands in whom",
      );
    });
  }

  test("an actor names its presence after itself and starts gone", () {
    final a = _actor("card");

    expect(a.presence.debugLabel, "card_opacity");
    expect(Signals().read(a.presence), 0);
    expect(Signals().read(Cast.onStage), const Cast());
  });

  test("entering puts an actor on stage at once and then raises it", () {
    final a = _actor("a");
    final harness = AnimationHarness((ref) sync* {
      yield a.fadeIn(duration: 400.ms);
    })..run(200.ms);

    expect(harness.read(Cast.onStage).players, [a]);
    expect(
      harness.read(a.presence),
      inExclusiveRange(0, 1),
      reason: "Half way in, the actor should be fading in",
    );

    harness.run(300.ms);
    expect(harness.read(a.presence), 1);
  });

  test("leaving lowers an actor and only then takes it off stage", () {
    final a = _actor("a");
    final b = _actor("b");
    final harness = AnimationHarness((ref) sync* {
      yield [a.fadeIn(duration: 100.ms), b.fadeIn(duration: 100.ms)].all();
      yield a.leave(duration: 400.ms);
    })..run(300.ms);

    expect(harness.read(Cast.onStage).players, [
      a,
      b,
    ], reason: "An actor should stay on stage while it fades out");
    expect(harness.read(a.presence), inExclusiveRange(0, 1));

    harness.run(400.ms);
    expect(harness.read(a.presence), 0);
    expect(harness.read(Cast.onStage).players, [b]);
  });

  test("leaveOthers keeps the named actors and what they stand in", () {
    final sky = _actor("sky");
    final card = _actor("card", parent: sky);
    final queue = _actor("queue", parent: card);
    final label = _actor("label", parent: card);
    final chart = _actor("chart");
    final everyone = [sky, card, queue, label, chart];
    final harness = AnimationHarness((ref) sync* {
      yield [
        for (final actor in everyone) actor.fadeIn(duration: 100.ms),
      ].all();
      yield ref.leaveOthers([queue], duration: 200.ms);
    })..run(500.ms);

    expect(
      harness.read(Cast.onStage).players,
      [sky, card, queue],
      reason:
          "A kept actor needs its ancestors; its siblings and unrelated "
          "actors should leave together without losing one",
    );
    expect(harness.read(label.presence), 0);
    expect(harness.read(chart.presence), 0);
    expect(harness.read(card.presence), 1);
  });

  test("children of a kept actor that are not named leave", () {
    final card = _actor("card");
    final queue = _actor("queue", parent: card);
    final harness = AnimationHarness((ref) sync* {
      yield [
        card.fadeIn(duration: 100.ms),
        queue.fadeIn(duration: 100.ms),
      ].all();
      yield [card].leaveOthers(duration: 100.ms);
    })..run(400.ms);

    expect(harness.read(Cast.onStage).players, [card]);
  });

  test("a move built before an actor entered still sees it when it starts", () {
    final a = _actor("a");
    final late = _actor("late");
    final harness = AnimationHarness((ref) sync* {
      late final Script clear;
      late final Script played;
      yield ref.stage("built", (ref) sync* {
        yield a.fadeIn(duration: 100.ms);
        clear = [a].leaveOthers(duration: 100.ms);
        played = ref.leaveOthers([a], duration: 100.ms);
        yield late.fadeIn(duration: 100.ms);
      });
      yield ref.stage("clear", (ref) sync* {
        yield clear;
      });
      yield ref.stage("late_again", (ref) sync* {
        yield late.fadeIn(duration: 100.ms);
      });
      yield played;
    })..run(500.ms);
    expect(harness.read(Cast.onStage).players, [a, late]);

    harness.animator.nextStage(harness.ref);
    harness.run(500.ms);
    expect(harness.read(Cast.onStage).players, [
      a,
    ], reason: "The move should read who is on stage when it starts");

    harness.animator.nextStage(harness.ref);
    harness.run(500.ms);
    harness.animator.nextStage(harness.ref);
    harness.run(500.ms);
    expect(harness.read(Cast.onStage).players, [a]);
  });

  test("a box actor moves from where it stands when the move starts", () {
    final a = _actor("a");
    const moved = Place.rect(Rect.fromLTWH(200, 0, 100, 100));
    final harness = AnimationHarness((ref) sync* {
      yield a.to(moved, 200.ms);
    })..run(100.ms);

    expect(a.place.debugLabel, "a place");
    expect(
      (harness.read(a.place) as RectPlace).rect.left,
      inExclusiveRange(0, 200),
    );
    harness.run(200.ms);
    expect(harness.read(a.place), moved);
  });

  group("the cast is part of the world", () {
    final first = _actor("first");
    final second = _actor("second");

    Iterable<Script> opens(AnimationRef ref) sync* {
      yield ref.stage("one", (ref) sync* {
        yield first.fadeIn(duration: 300.ms);
      });
      yield ref.stage("two", (ref) sync* {
        yield second.fadeIn(duration: 300.ms);
      });
    }

    Iterable<Script> clears(AnimationRef ref) sync* {
      yield ref.stage("one", (ref) sync* {});
      yield ref.stage("two", (ref) sync* {
        yield ref.leaveOthers([second], duration: 300.ms);
      });
    }

    final deck = [_Chapter(opens, id: "opens"), _Chapter(clears, id: "clears")];

    Presentor present({
      PresentationPosition start = PresentationPosition.start,
    }) {
      final presentor = Presentor(
        signals: Signals(),
        slides: deck,
        start: start,
      );
      addTearDown(presentor.dispose);
      return presentor;
    }

    test("a chapter starts with the cast the chapter before it left", () {
      final world = Playthrough(deck).worldAt(1);

      expect((world[Cast.onStage]!.value as Cast).players, [first, second]);
      expect(world[second.presence]?.value, 1);
    });

    test("jumping to a chapter shows the cast that playing up to it shows", () {
      final jumped = present(start: const PresentationPosition(1));

      expect(jumped.signals.read(Cast.onStage).players, [first, second]);
      expect(jumped.signals.read(first.presence), 1);
    });

    test("going back a stage restores the cast and presence", () {
      final presentor = present()
        ..tick(Duration.zero)
        ..tick(1.seconds)
        ..pressNext();
      expect(presentor.signals.read(Cast.onStage).players, [first, second]);

      presentor.previousStage();

      expect(presentor.signals.read(Cast.onStage).players, [first]);
      expect(presentor.signals.read(second.presence), 0);
      expect(presentor.signals.read(first.presence), 1);
    });

    test("going back over a leave puts the actor back on stage", () {
      final presentor = present(start: const PresentationPosition(1))
        ..tick(Duration.zero)
        ..pressNext();
      expect(presentor.signals.read(Cast.onStage).players, [second]);

      presentor.previousStage();

      expect(presentor.signals.read(Cast.onStage).players, [first, second]);
      expect(presentor.signals.read(first.presence), 1);
    });
  });

  test("a slide that clears the stage as its page turns in keeps its own "
      "page", () {
    final prop = _actor("prop");
    final presentor = Presentor(
      signals: Signals(),
      slides: [
        _Chapter((ref) sync* {
          yield ref.stage("one", (ref) sync* {
            yield prop.fadeIn();
          });
        }),
        _Chapter(
          (ref) sync* {
            yield ref.stage("one", (ref) sync* {});
          },
          id: "clears",
          turn: (ref) => Turn.slide(beside: [<Actor>[].leaveOthers()]),
        ),
      ],
    );
    addTearDown(presentor.dispose);

    presentor
      ..pressNext()
      ..pressNext();

    expect(presentor.position.value, const PresentationPosition(1));
    expect(presentor.signals.read(Cast.onStage).actors, [
      presentor.playthrough.pages[1],
    ]);
  });

  test("an actor that stands in a page leaves with it when the next page "
      "turns in, and one in the world stays", () {
    final board = _actor("board");
    final free = _actor("free");
    final presentor = Presentor(
      signals: Signals(),
      slides: [
        _Chapter(
          (ref) sync* {
            yield ref.stage("one", (ref) sync* {});
          },
          turn: (ref) => Turn.slide(
            beside: [
              board.to(
                const Place.rect(
                  Rect.fromLTWH(0, 0, 100, 100),
                ).inside(ref.page),
                Duration.zero,
              ),
              board.fadeIn(duration: Duration.zero),
              free.fadeIn(duration: Duration.zero),
            ],
          ),
        ),
        _Chapter(
          (ref) sync* {
            yield ref.stage("one", (ref) sync* {});
          },
          id: "next",
          turn: (ref) => const Turn.slide(),
        ),
      ],
    )..tick(Duration.zero);
    addTearDown(presentor.dispose);
    for (var frame = 0; frame < 60; frame++) {
      presentor.tick(presentor.elapsed.frameAfter);
    }
    expect(presentor.signals.read(Cast.onStage).players, [board, free]);

    presentor.pressNext();

    expect(presentor.signals.read(Cast.onStage).players, [free]);
  });

  test("a box declared on the page enters on the page of the slide that "
      "enters it, leaves with that page and enters a later page again", () {
    final board = BoxActor(
      "board",
      const Place.rect(Rect.fromLTWH(0, 0, 100, 100)).onPage,
      (context) => const SizedBox(),
    );
    _Chapter shown(String id) => _Chapter(
      (ref) sync* {
        yield ref.stage("one", (ref) sync* {});
      },
      id: id,
      turn: (ref) =>
          Turn.slide(beside: [board.fadeIn(duration: Duration.zero)]),
    );
    final presentor = Presentor(
      signals: Signals(),
      slides: [
        shown("shown"),
        _Chapter(
          (ref) sync* {
            yield ref.stage("one", (ref) sync* {});
          },
          id: "next",
          turn: (ref) => const Turn.slide(),
        ),
        shown("shown_again"),
      ],
    )..tick(Duration.zero);
    addTearDown(presentor.dispose);
    for (var frame = 0; frame < 60; frame++) {
      presentor.tick(presentor.elapsed.frameAfter);
    }
    final pages = presentor.playthrough.pages;
    final reader = DerivedSignals(signals: presentor.signals);
    expect(board.standsIn(reader), pages[0]);

    presentor.pressNext();
    expect(presentor.signals.read(Cast.onStage).players, isEmpty);

    presentor.pressNext();
    expect(presentor.signals.read(Cast.onStage).players, [board]);
    expect(board.standsIn(reader), pages[2]);
  });

  test("an actor that leaves with its page leaves as leave makes it: its "
      "presence goes to 0 and its clocks stop", () {
    final clock = ClockSignal(debugLabel: "board clock");
    final board = BoxActor(
      "board",
      const Place.rect(Rect.fromLTWH(0, 0, 100, 100)),
      (context) => const SizedBox(),
      clocks: [clock],
    );
    final presentor = Presentor(
      signals: Signals(),
      slides: [
        _Chapter(
          (ref) sync* {
            yield ref.stage("one", (ref) sync* {
              ref.set(clock.speed, 1.0);
            });
          },
          turn: (ref) => Turn.slide(
            beside: [
              board.to(
                const Place.rect(
                  Rect.fromLTWH(0, 0, 100, 100),
                ).inside(ref.page),
                Duration.zero,
              ),
              board.fadeIn(duration: Duration.zero),
            ],
          ),
        ),
        _Chapter(
          (ref) sync* {
            yield ref.stage("one", (ref) sync* {});
          },
          id: "next",
          turn: (ref) => const Turn.slide(),
        ),
      ],
    )..tick(Duration.zero);
    addTearDown(presentor.dispose);
    for (var frame = 0; frame < 60; frame++) {
      presentor.tick(presentor.elapsed.frameAfter);
    }
    expect(presentor.signals.read(clock.speed), 1.0);

    presentor.pressNext();

    expect(presentor.signals.read(Cast.onStage).players, isEmpty);
    expect(presentor.signals.read(board.presence), 0.0);
    expect(presentor.signals.read(clock.speed), 0.0);
  });
}

extension on Cast {
  /// The actors on stage besides the pages of the slides.
  List<Actor> get players => [
    for (final actor in actors)
      if (actor is! SlidePage) actor,
  ];
}
