import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

final _camera = Signal.constant(0.0, debugLabel: "camera");

class _Tour extends Slide {
  const _Tour();

  @override
  String get id => "tour";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("first", (ref) => [_camera.flow(100, 2.seconds)]);
    yield ref.stage("second", (ref) => [_camera.flow(300, 2.seconds)]);
  }
}

/// A show on a screen that refreshes [rate] times a second.
class _Screen {
  _Screen(this.rate) {
    addTearDown(presentor.dispose);
    presentor.tick(Duration.zero);
    seen.add(camera);
  }

  final int rate;
  final presentor = Presentor(signals: Signals(), slides: const [_Tour()]);
  final seen = <double>[];
  int _refreshes = 0;

  double get camera => presentor.signals.read(_camera);

  void play(Duration time) {
    final until = _refreshes + time.inMicroseconds * rate ~/ 1000000;
    while (_refreshes < until) {
      presentor.tick(Duration(microseconds: ++_refreshes * 1000000 ~/ rate));
      seen.add(camera);
    }
  }

  /// The largest change of speed between two refreshes, as a share of the
  /// highest speed there was.
  double get roughest {
    final speeds = [
      for (var at = 1; at < seen.length; at++) seen[at] - seen[at - 1],
    ];
    var most = 0.0;
    var top = 0.0;
    for (var at = 1; at < speeds.length; at++) {
      final change = (speeds[at] - speeds[at - 1]).abs();
      if (change > most) most = change;
      if (speeds[at].abs() > top) top = speeds[at].abs();
    }
    return most / top;
  }
}

void main() {
  setUp(Playthrough.forgetShared);

  test("whole frames of the talk come unevenly on a fast screen", () {
    final screen = _Screen(144)..play(2.seconds);
    expect(
      screen.roughest,
      greaterThan(.9),
      reason: "Two refreshes out of five show a frame of the talk",
    );
  });

  for (final rate in [60, 72, 120, 144, 165]) {
    test("time between frames is even on a screen of $rate a second", () {
      final screen = _Screen(rate);
      screen.presentor.playBetweenFrames();
      screen
        ..play(1300.ms)
        ..presentor.nextStage()
        ..play(3.seconds);
      expect(
        screen.roughest,
        lessThan(.06),
        reason: "Every refresh moves on, also over an early press",
      );
      expect(screen.camera, 300, reason: "The move ends where it should");
      expect(
        screen.presentor.position.value.stage,
        1,
        reason: "The press was made once",
      );
    });
  }

  test("a press between frames begins its stage on a frame", () {
    final screen = _Screen(144);
    screen.presentor.playBetweenFrames();
    screen
      ..play(507.ms)
      ..presentor.nextStage();
    expect(
      screen.presentor.position.value.stage,
      0,
      reason: "The press waits for the next frame",
    );
    screen.play(20.ms);
    expect(
      screen.presentor.position.value.stage,
      1,
      reason: "The frame has come",
    );
  });

  test("a press during a wait is made before the talk comes to rest", () {
    var isWaiting = true;
    final presentor = _Screen(60).presentor
      ..playBetweenFrames()
      ..holdWhile(() => isWaiting)
      ..tick(7.ms)
      ..nextStage();
    isWaiting = false;
    for (var at = 14.ms; presentor.awake.value; at += 7.ms) {
      presentor.tick(at);
    }
    expect(
      presentor.position.value.stage,
      1,
      reason: "A talk at rest gets no frame that could make it later",
    );
  });

  test("going back takes away a press that waited", () {
    final screen = _Screen(144);
    screen.presentor.playBetweenFrames();
    screen
      ..play(3.seconds)
      ..presentor.nextStage()
      ..play(500.ms)
      ..presentor.nextStage()
      ..presentor.previousStage()
      ..play(100.ms);
    expect(
      screen.presentor.position.value.stage,
      0,
      reason: "The press was for the stage the presenter left",
    );
  });

  test("the clock stands still while a slide waits, and then plays all", () {
    var isWaiting = true;
    final screen = _Screen(60);
    final release = screen.presentor.holdWhile(() => isWaiting);
    screen.play(1.seconds);
    expect(screen.camera, 0, reason: "Nothing of the move may be missed");
    isWaiting = false;
    screen.play(2.seconds);
    expect(screen.camera, 100, reason: "The whole move plays after it");
    isWaiting = true;
    release();
    screen.presentor.nextStage();
    screen.play(2100.ms);
    expect(screen.camera, 300, reason: "Nobody waits any more");
  });
}
