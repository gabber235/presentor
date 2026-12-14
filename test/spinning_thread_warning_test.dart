import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

final _gauge = Signal.constant(0.0, debugLabel: "gauge");

/// Sets the gauge every frame, but ends a wait that is always met in the
/// same step, so the step takes no time and repeats up to the cap.
final _spinning = BoxActor(
  "spinning gauge",
  const Place.rect(Rect.fromLTWH(0, 0, 100, 100)),
  (context) => const SizedBox(),
  behaviour: (ref) sync* {
    while (true) {
      yield* ref.waitUntil(() => true);
      ref.set(_gauge, ref.read(_gauge) + 1);
      yield const EmptyPerformer();
    }
  },
);

/// The same gauge, fixed: once the wait is over it sets the gauge once a
/// frame without asking the wait again.
final _steady = BoxActor(
  "steady gauge",
  const Place.rect(Rect.fromLTWH(0, 0, 100, 100)),
  (context) => const SizedBox(),
  behaviour: (ref) sync* {
    yield* ref.waitUntil(() => true);
    while (true) {
      ref.set(_gauge, ref.read(_gauge) + 1);
      yield const EmptyPerformer();
    }
  },
);

class _Enters extends Slide {
  const _Enters(this.actor, {this.id = "_Enters"});

  @override
  final String id;

  final Actor actor;

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {
      yield* ref(actor.fadeIn(duration: Duration.zero));
      yield* ref.waitFor(1.seconds);
    });
  }
}

/// The warnings reported while [body] runs.
List<FlutterErrorDetails> _warningsDuring(void Function() body) {
  Animator.debugForgetSpinWarnings();
  final reported = <FlutterErrorDetails>[];
  final previous = FlutterError.onError;
  FlutterError.onError = reported.add;
  try {
    body();
  } finally {
    FlutterError.onError = previous;
  }
  return reported;
}

/// Plays a deck that brings [actor] on stage in each of [slides] slides,
/// a second and a half of frames each.
void _play(Actor actor, {int slides = 1}) {
  final presentor = Presentor(
    signals: Signals(),
    slides: [
      for (var slide = 0; slide < slides; slide++)
        _Enters(actor, id: "enters_${slide + 1}"),
    ],
  );
  var frame = 0;
  for (var slide = 0; slide < slides; slide++) {
    if (slide > 0) presentor.nextStage();
    for (final end = frame + 90; frame <= end; frame++) {
      presentor.tick(Animator.timeOf(frame));
    }
  }
  presentor.dispose();
}

void main() {
  test("a behaviour that ends a wait and yields without time passing is "
      "warned about once", () {
    final warnings = _warningsDuring(() {
      _play(_spinning);
      _play(_spinning);
    });

    expect(
      warnings,
      hasLength(1),
      reason:
          "A thread that hits the cap every frame, in two plays, should be "
          "warned about once, not every frame",
    );
    final message = warnings.single.exceptionAsString();
    for (final part in [
      "the behaviour of actor \"spinning gauge\"",
      "slide 1 (enters_1)",
      "ends a wait",
      "without time passing",
      "Wait only while the condition is false",
    ]) {
      expect(
        message,
        contains(part),
        reason: "The warning should say $part, to point at the mistake",
      );
    }
  });

  test("a behaviour that spins in every slide its actor is on is warned "
      "about once", () {
    final warnings = _warningsDuring(() => _play(_spinning, slides: 2));

    expect(
      warnings,
      hasLength(1),
      reason: "One behaviour is one mistake, however many slides it plays in",
    );
  });

  test("a behaviour that sets once a frame is not warned about", () {
    final warnings = _warningsDuring(() => _play(_steady));

    expect(
      warnings,
      isEmpty,
      reason: "A step that takes a frame each time is no mistake",
    );
  });
}
