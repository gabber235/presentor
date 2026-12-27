import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/engine.dart";
import "package:presentor/presentor.dart";

final _startedAt = Signal<Duration?>.constant(null, debugLabel: "started_at");

/// Writes when the stage the script plays began into [_startedAt].
class _StampFrame extends ContextScript {
  const _StampFrame();

  @override
  Script resolve(AnimationRef ref) {
    ref.set(_startedAt, ref.animator.stageStartedAt);
    return nextFrame;
  }
}

/// Stamps the start of each of its three stages.
class _StampedSlide extends Slide {
  @override
  String get id => "_StampedSlide";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {
      yield const _StampFrame();
    });
    yield ref.stage("two", (ref) sync* {
      yield const _StampFrame();
    });
    yield ref.stage("three", (ref) sync* {
      yield const _StampFrame();
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox();
}

/// A presentor showing a [_StampedSlide] whose first tick is at [start].
Presentor _presentor({Duration start = Duration.zero}) =>
    Presentor(signals: Signals(), slides: [_StampedSlide()])..tick(start);

extension on Presentor {
  Duration? get startedAt => signals.read(_startedAt);

  void nextAt(Duration time) => this
    ..tick(time)
    ..nextStage();

  void backAt(Duration time) => this
    ..tick(time)
    ..previousStage();
}

void main() {
  test("the first stage starts when the slide does", () {
    final presentor = _presentor(start: 3.seconds);

    expect(
      presentor.startedAt,
      equals(3.seconds),
      reason: "The first stage should start at the slide's first tick",
    );
  });

  test("a stage starts when next is pressed for it", () {
    final presentor = _presentor()..nextAt(2.seconds);
    expect(
      presentor.startedAt,
      equals(2.seconds),
      reason: "The second stage should start when next was pressed",
    );

    presentor.nextAt(5.seconds);
    expect(
      presentor.startedAt,
      equals(5.seconds),
      reason: "The third stage should start when next was pressed again",
    );
  });

  test("going back a stage keeps when that stage started", () {
    final presentor = _presentor()
      ..nextAt(2.seconds)
      ..nextAt(5.seconds)
      ..backAt(7.seconds);

    expect(
      presentor.startedAt,
      equals(2.seconds),
      reason:
          "The replay should give the second stage the start it had, so "
          "anything timed from it looks the same as before",
    );
  });

  test("returning to a stage after a review keeps the start it had", () {
    final presentor = _presentor()
      ..nextAt(2.seconds)
      ..nextAt(5.seconds)
      ..backAt(7.seconds)
      ..nextAt(9.seconds);

    expect(
      presentor.startedAt,
      equals(5.seconds),
      reason:
          "Going back should park the third stage, so moving on takes up "
          "the visit that began at the first press",
    );
  });
}
