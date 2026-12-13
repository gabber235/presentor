import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

class _Chapter extends Slide {
  const _Chapter(this.generator, {this.id = "_Chapter"});

  @override
  final String id;

  final AnimationGenerator generator;

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Performer> animation(AnimationRef ref) => generator(ref);
}

final _moved = Signal.constant(0.0, debugLabel: "moved");

/// A stage planned for 2 seconds whose motion takes 1, then an unplanned
/// stage whose motion takes 3 seconds, longer than the default step.
Iterable<Performer> _first(AnimationRef ref) sync* {
  yield* ref.stage("one", (ref) sync* {
    ref.plan(const Duration(seconds: 2));
    yield* ref(_moved(1, 1.seconds));
  });
  yield* ref.stage("two", (ref) sync* {
    yield* ref(_moved(2, 3.seconds));
  });
}

Iterable<Performer> _second(AnimationRef ref) sync* {
  yield* ref.stage("one", (ref) sync* {
    ref.plan(const Duration(seconds: 1));
  });
}

const _slides = [
  _Chapter(_first, id: "first"),
  _Chapter(_second, id: "second"),
];

void main() {
  test("copyWith autoplay changes only how the deck plays", () {
    const autoplay = Autoplay(step: Duration(seconds: 2));
    final deck = Deck(
      title: "Film",
      slides: const [],
      plannedDuration: const Duration(minutes: 1),
    ).copyWith(autoplay: autoplay);

    expect(deck.autoplay, autoplay, reason: "The copy plays on its own");
    expect(deck.title, "Film", reason: "The copy is the same deck");
    expect(
      deck.plannedDuration,
      const Duration(minutes: 1),
      reason: "The copy keeps every other setting",
    );
  });

  Presentor present(Autoplay? autoplay) {
    final presentor = Presentor(
      signals: Signals(),
      slides: _slides,
      autoplay: autoplay,
    );
    addTearDown(presentor.dispose);
    return presentor;
  }

  /// Ticks [presentor] in frames of 10 ms until [until] since it started.
  void playTo(Presentor presentor, Duration until) {
    for (
      var time = presentor.elapsed;
      time <= until;
      time += const Duration(milliseconds: 10)
    ) {
      presentor.tick(time);
    }
  }

  PresentationPosition at(Presentor presentor) => presentor.position.value;

  test("a stage stays up for its plan, then next is pressed", () {
    final presentor = present(
      const Autoplay(step: Duration(seconds: 2), loop: false),
    );
    playTo(presentor, const Duration(milliseconds: 1900));
    expect(at(presentor), PresentationPosition.start);
    playTo(presentor, const Duration(milliseconds: 2100));
    expect(
      at(presentor),
      const PresentationPosition(0, 1),
      reason: "The first stage plans 2 seconds",
    );
  });

  test("an unplanned stage stays up for the step, or until its motion "
      "ends when that takes longer", () {
    final presentor = present(
      const Autoplay(step: Duration(seconds: 2), loop: false),
    );
    playTo(presentor, const Duration(milliseconds: 4900));
    expect(
      at(presentor),
      const PresentationPosition(0, 1),
      reason: "The second stage still moves 3 seconds after it started",
    );
    playTo(presentor, const Duration(milliseconds: 5100));
    expect(at(presentor), const PresentationPosition(1, 0));
    expect(presentor.signals.read(_moved), 2);
  });

  test("a looping deck starts over after its last stage", () {
    final presentor = present(const Autoplay(step: Duration(seconds: 2)));
    playTo(presentor, const Duration(milliseconds: 6100));
    expect(at(presentor), PresentationPosition.start);
    expect(
      presentor.signals.read(_moved),
      lessThan(1),
      reason: "The deck plays again from the world it starts from",
    );
  });

  test("without loop the deck stays on its last stage", () {
    final presentor = present(
      const Autoplay(step: Duration(seconds: 2), loop: false),
    );
    playTo(presentor, const Duration(seconds: 9));
    expect(at(presentor), const PresentationPosition(1, 0));
  });

  test("the presentation keeps ticking while it waits", () {
    final presentor = present(const Autoplay());
    playTo(presentor, const Duration(milliseconds: 1500));
    expect(presentor.awake.value, isTrue);
  });

  test("without autoplay only the presenter moves on", () {
    final presentor = present(null);
    playTo(presentor, const Duration(seconds: 9));
    expect(at(presentor), PresentationPosition.start);
    expect(presentor.awake.value, isFalse);
  });
}
