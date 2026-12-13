import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

import "_test_helpers.dart";

final _time = ClockSignal(debugLabel: "layer time");
final _beats = Signal.constant(0, debugLabel: "layer beats");

final _card = BoxActor(
  "card",
  const Place.rect(Rect.fromLTWH(100, 50, 200, 100)),
  (context) => const SizedBox.expand(key: ValueKey("card")),
);

final _backdrop = LayerActor(
  "backdrop",
  (context) => const SizedBox.expand(key: ValueKey("backdrop")),
  order: -1,
);

final _marks = LayerActor(
  "marks",
  (context) => const SizedBox.expand(key: ValueKey("marks")),
  parent: _card,
);

/// A layer that counts the seconds of its own clock.
final _counter = LayerActor(
  "counter",
  (context) => const SizedBox.expand(),
  clocks: [_time],
  behaviour: (ref) sync* {
    while (true) {
      yield* ref.waitUntil(() => ref.read(_time) >= ref.read(_beats) + 1);
      ref.update(_beats, (beats) => beats + 1);
    }
  },
);

class _Chapter extends Slide {
  const _Chapter(this.generator, {this.id = "_Chapter"});

  @override
  final String id;

  final AnimationGenerator generator;

  @override
  bool get hasFooter => false;

  @override
  Iterable<Performer> animation(AnimationRef ref) => generator(ref);
}

Iterable<Performer> _layersEnter(AnimationRef ref) sync* {
  yield* ref.stage("one", (ref) sync* {
    yield* ref(
      [
        _backdrop.fadeIn(duration: Duration.zero),
        _card.fadeIn(duration: Duration.zero),
        _marks.fadeIn(duration: Duration.zero),
      ].all(),
    );
  });
}

Iterable<Performer> _counterEnters(AnimationRef ref) sync* {
  yield* ref.stage("one", (ref) sync* {
    yield* ref(_counter.fadeIn(duration: Duration.zero));
    ref.set(_time.speed, 1.0);
  });
}

Iterable<Performer> _clears(AnimationRef ref) sync* {
  yield* ref.stage("one", (ref) sync* {
    yield* ref.leaveOthers(const [], duration: Duration.zero);
  });
}

extension on Presentor {
  /// Plays on for [time] in 10 ms frames.
  void play(Duration time) {
    final until = elapsed + time;
    while (elapsed < until) {
      tick(elapsed + 10.ms);
    }
  }
}

void main() {
  testWidgets("a layer fills the slide, and with a parent its parent's box, "
      "which it follows", (tester) async {
    final signals = Signals()
      ..set(Cast.onStage, Cast([_backdrop, _card, _marks]))
      ..set(_backdrop.presence, 1.0)
      ..set(_card.presence, 1.0)
      ..set(_marks.presence, 1.0);
    await tester.pumpWidget(presentationHarness(signals, const World()));

    Rect rectOf(String name) => tester.getRect(find.byKey(ValueKey(name)));
    expect(rectOf("backdrop"), const Rect.fromLTWH(0, 0, 800, 600));
    expect(rectOf("marks"), const Rect.fromLTWH(100, 50, 200, 100));

    signals.set<Place>(
      _card.place,
      const Place.rect(Rect.fromLTWH(300, 200, 400, 300)),
    );
    await tester.pump();
    expect(rectOf("marks"), const Rect.fromLTWH(300, 200, 400, 300));
  });

  testWidgets("a frame does not count a layer as a part of the canvas", (
    tester,
  ) async {
    final take = await tester.take(
      Deck(
        title: "Layers",
        slides: const [_Chapter(_layersEnter, id: "layersEnter")],
        designSize: const Size(800, 450),
      ),
      0,
    );
    await take.seek(stage: 0, time: 1.seconds);
    final frame = take.frame();

    expect(frame.named("card"), hasLength(1));
    expect(frame.named("backdrop"), isEmpty);
    expect(frame.named("marks"), isEmpty);
  });

  test("a layer plays its behaviour while it is on stage, and its clocks "
      "stop when it has left", () {
    final presentor = Presentor(
      signals: Signals(),
      slides: const [
        _Chapter(_counterEnters, id: "counterEnters"),
        _Chapter(_clears, id: "clears"),
      ],
    );
    addTearDown(presentor.dispose);
    presentor
      ..tick(Duration.zero)
      ..play(2500.ms);
    expect(presentor.signals.read(_beats), 2);

    presentor
      ..nextStage()
      ..play(2.seconds);
    expect(presentor.signals.read(Cast.onStage).contains(_counter), isFalse);
    expect(presentor.signals.read(_time.speed), 0);
    expect(presentor.signals.read(_beats), 2);
  });
}
