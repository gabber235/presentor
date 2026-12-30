import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/engine.dart";
import "package:presentor/presentor.dart";

final _camera = Signal.constant(0.0, debugLabel: "camera");
final _label = Signal.constant(0.0, debugLabel: "label");

class _Chapter extends Slide {
  const _Chapter(this.id, this.stages);

  @override
  final String id;

  final Map<String, Iterable<Script> Function()> stages;

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    for (final MapEntry(key: name, value: moves) in stages.entries) {
      yield ref.stage(name, (ref) => moves());
    }
  }
}

/// A show that is watched a frame at a time.
class _Show {
  _Show(List<Slide> slides, {Map<String, double> speeds = const {}})
    : presentor = Presentor(
        signals: Signals(
          overrides: Overrides({
            for (final MapEntry(:key, :value) in speeds.entries)
              StudioSetting.speed.on(key): value,
          }),
        ),
        slides: slides,
      ) {
    addTearDown(presentor.dispose);
    presentor.tick(Duration.zero);
    seen.add(camera);
  }

  final Presentor presentor;
  final seen = <double>[];
  int _frames = 0;

  double get camera => presentor.signals.read(_camera);

  void play(Duration time) {
    for (var frame = 0; frame < time.inFrames; frame++) {
      presentor.tick((++_frames).frames);
      seen.add(camera);
    }
  }

  void press() => presentor.nextStage();

  /// The largest change of speed between two frames, as a share of the
  /// highest speed there was.
  double get roughest {
    final speeds = [
      for (var at = 1; at < seen.length; at++) seen[at] - seen[at - 1],
    ];
    var most = 0.0;
    for (var at = 1; at < speeds.length; at++) {
      final change = (speeds[at] - speeds[at - 1]).abs();
      if (change > most) most = change;
    }
    final top = speeds.map((it) => it.abs()).reduce((a, b) => a > b ? a : b);
    return most / top;
  }
}

void main() {
  setUp(Playthrough.forgetShared);

  final tour = _Chapter("tour", {
    "first": () => [_camera.flow(100, 2.seconds)],
    "second": () => [_camera.flow(300, 2.seconds)],
    "third": () => [_camera.flow(250, 2.seconds)],
  });

  // A move of two seconds that leaves and lands softly changes its speed by
  // at most five hundredths of its highest speed from frame to frame.
  const smooth = .06;

  for (final wait in [.1, .4, 1.0, 1.5, 1.9]) {
    for (final speed in [null, .8, 1.25]) {
      final how = speed == null ? "" : " in a stage at $speed times its speed";
      test("a press after $wait s$how flows on into the next move", () {
        final show = _Show([tour], speeds: {"tour/first": ?speed})
          ..play((wait * 1000).round().ms);
        final reached =
            const FlowCurve().transform(
              wait / 2 * (speed ?? 1) > 1 ? 1 : wait / 2 * (speed ?? 1),
            ) *
            100;
        expect(
          show.camera,
          closeTo(reached, 2),
          reason: "The stage should play at its own speed",
        );
        show.press();
        final stage = show.presentor.animationRef.animator.stage;
        show.play(4.seconds);

        expect(stage, 1, reason: "One press should be enough");
        expect(
          show.roughest,
          lessThan(smooth),
          reason: "The speed should not jump at the press",
        );
        expect(
          show.camera,
          closeTo(300, 1e-9),
          reason: "The next move should arrive where it says",
        );
      });
    }
  }

  test("presses in quick succession stay one smooth move", () {
    final show = _Show([tour])
      ..play(500.ms)
      ..press()
      ..play(300.ms)
      ..press()
      ..play(4.seconds);
    expect(show.roughest, lessThan(smooth), reason: "No press should jolt");
    expect(
      show.camera,
      closeTo(250, 1e-9),
      reason: "It should end at the last",
    );
  });

  test("a next stage that starts its move later lets the first one land", () {
    final show =
        _Show([
            _Chapter("late", {
              "first": () => [_camera.flow(100, 2.seconds)],
              "second": () => [wait(300.ms), _camera.flow(300, 2.seconds)],
            }),
          ])
          ..play(900.ms)
          ..press()
          ..play(4.seconds);
    expect(show.roughest, lessThan(smooth), reason: "Nothing should jump");
    expect(show.camera, closeTo(300, 1e-9), reason: "It should arrive");
  });

  test("what else moves plays on beside the next stage", () {
    final show = _Show([
      _Chapter("beside", {
        "first": () => [
          [
            _camera.flow(100, 2.seconds),
            _label(1, 2.seconds, curve: Curves.linear),
          ].all(),
        ],
        "second": () => [_camera.flow(300, 2.seconds)],
      }),
    ])..play(1.seconds);
    final before = show.presentor.signals.read(_label);
    show.press();
    final after = show.presentor.signals.read(_label);
    show.play(2.seconds);
    expect(before, closeTo(.5, .02), reason: "The label is half there");
    expect(after, closeTo(before, .02), reason: "It should not pop to its end");
    expect(
      show.presentor.signals.read(_label),
      1,
      reason: "It should still get there",
    );
  });

  test("a move flows on into the next slide", () {
    final show =
        _Show([
            _Chapter("a", {
              "only": () => [_camera.flow(100, 2.seconds)],
            }),
            _Chapter("b", {
              "only": () => [_camera.flow(300, 2.seconds)],
            }),
          ])
          ..play(1.seconds)
          ..press()
          ..play(4.seconds);
    expect(show.roughest, lessThan(smooth), reason: "Nothing should jump");
    expect(show.camera, closeTo(300, 1e-9), reason: "It should arrive");
  });

  test("a stage without a flowing move still ends on the first press", () {
    final show =
        _Show([
            _Chapter("plain", {
              "first": () => [_camera(100, 2.seconds)],
              "second": () => [_camera(300, 2.seconds)],
            }),
          ])
          ..play(1.seconds)
          ..press();
    expect(show.camera, 100, reason: "The press should finish the stage");
    expect(
      show.presentor.animationRef.animator.stage,
      0,
      reason: "The next stage waits for a press of its own",
    );
  });

  test("going back after an early press shows the stage at rest", () {
    final show = _Show([tour])
      ..play(1.seconds)
      ..press()
      ..play(4.seconds);
    show.presentor.previousStage();
    expect(show.camera, 100, reason: "The first stage rests at its end");
  });
}
