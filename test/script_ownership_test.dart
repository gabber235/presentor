import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

final _lift = Signal.constant(0.0, debugLabel: "lift");
final _glow = Signal.constant(0.0, debugLabel: "glow");

/// Lifts to 10 in four seconds and rings halfway.
Script _rise() => _lift(
  10,
  4.seconds,
  from: 0,
  curve: Curves.linear,
).at(0.5, cue("stage bell"));

/// Sinks to -10 in two seconds and rings halfway.
Script _sink() => _lift(
  -10,
  2.seconds,
  from: 0,
  curve: Curves.linear,
).at(0.5, cue("control bell"));

class _Stage {
  const _Stage(this.name, {this.script = nothing, this.beside = nothing});

  final String name;
  final Script script;
  final Script beside;
}

class _Show extends Slide {
  const _Show(this.stages);

  final List<_Stage> stages;

  @override
  Iterable<Script> script(AnimationRef ref) => [
    for (final stage in stages)
      ref.stage(stage.name, (ref) => [fork(stage.beside), stage.script]),
  ];

  @override
  String get id => "Show";
}

const _rest = _Stage("rest");

Presentor _presentor(List<_Stage> stages) {
  final presentor = Presentor(signals: Signals(), slides: [_Show(stages)]);
  addTearDown(presentor.dispose);
  return presentor;
}

extension on Presentor {
  double get lift => signals.read(_lift);

  void playFor(Duration time) {
    final end = elapsed + time;
    while (elapsed < end) {
      final next = elapsed + 20.ms;
      tick(next < end ? next : end);
    }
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
  group("A control during a stage script", () {
    test("replaces the stage script with its key, bell and all", () {
      final presentor = _presentor([
        _Stage("rise", script: _rise().keyed("move")),
      ]);
      final heard = presentor.hearCues();
      presentor
        ..playFor(1.seconds)
        ..scripts.play(_sink(), key: "move")
        ..playFor(500.ms);
      expect(
        presentor.lift,
        closeTo(-2.5, 0.01),
        reason: "Only the replacement should move the signal",
      );
      presentor.playFor(5.seconds);
      expect(heard, [
        "control bell",
      ], reason: "The bell of the replaced script should never ring");
      expect(
        presentor.lift,
        -10,
        reason: "The replaced script should not come back",
      );
      expect(
        presentor.awake.value,
        isFalse,
        reason: "The stage should not wait for the replaced script",
      );
    });

    test("takes over a signal and leaves the rest of the stage in place", () {
      final presentor = _presentor([_Stage("rise", script: _rise())]);
      final heard = presentor.hearCues();
      presentor
        ..playFor(1.seconds)
        ..scripts.play(_sink())
        ..playFor(500.ms);
      expect(
        presentor.lift,
        closeTo(-2.5, 0.01),
        reason: "The newer tween should move the signal",
      );
      presentor.playFor(5.seconds);
      expect(
        presentor.lift,
        -10,
        reason: "The older tween should not write after the newer one ended",
      );
      expect(
        heard,
        unorderedEquals(["stage bell", "control bell"]),
        reason: "A script that lost a signal should keep its own timeline",
      );
    });

    test("decides a value the stage does not write over", () {
      final presentor = _presentor([_Stage("rise", script: _rise())])
        ..playFor(1.seconds)
        ..scripts.play(
          act((tx) {
            tx.set(_lift, 42.0);
            return nothing;
          }),
        )
        ..playFor(20.ms);
      expect(presentor.lift, 42, reason: "The decision should hold a frame on");
      presentor.playFor(5.seconds);
      expect(presentor.lift, 42, reason: "The decision should hold for good");
    });

    test("does not touch a presentor that shows the same deck", () {
      final stages = [_Stage("rise", script: _rise().keyed("move"))];
      final preview = _presentor(stages)..playFor(1.seconds);
      final live = _presentor(stages)
        ..playFor(1.seconds)
        ..scripts.play(_sink(), key: "move")
        ..playFor(1.seconds);
      preview.playFor(1.seconds);
      expect(live.lift, closeTo(-5, 0.01), reason: "Setup: live was replaced");
      expect(
        preview.lift,
        closeTo(5, 0.05),
        reason: "The preview should play its own stage on",
      );
    });
  });

  group("A stage script", () {
    test("replaces an older control with its key and signal", () {
      final presentor = _presentor([
        _rest,
        _Stage("rise", script: _rise().keyed("move")),
      ])..playFor(100.ms);
      final heard = presentor.hearCues();
      final control = presentor.scripts.play(_sink(), key: "move");
      presentor
        ..playFor(500.ms)
        ..nextStage()
        ..playFor(1.seconds);
      expect(
        control.status,
        ScriptStatus.cancelled,
        reason: "The stage is newer, so it should replace the control",
      );
      expect(
        presentor.lift,
        closeTo(2.5, 0.05),
        reason: "The stage should move the signal",
      );
      presentor.playFor(4.seconds);
      expect(heard, ["stage bell"], reason: "Only the stage should ring");
    });

    test("replaces one beside it alike when played and when sought", () {
      final stages = [
        _Stage("rise", beside: _rise().keyed("move")),
        _Stage("sink", script: _sink().keyed("move")),
      ];
      final played = _presentor(stages)
        ..playFor(1.seconds)
        ..nextStage()
        ..playFor(500.ms);
      final sought = _presentor(stages)
        ..jumpTo(const PresentationPosition(0, 1), time: 500.ms);
      for (final (presentor, way) in [(played, "played"), (sought, "sought")]) {
        final heard = presentor.hearCues();
        expect(
          presentor.lift,
          closeTo(-2.5, 0.05),
          reason: "The newer stage should move the signal when $way",
        );
        presentor.playFor(5.seconds);
        expect(presentor.lift, -10, reason: "It should keep it when $way");
        expect(heard, [
          "control bell",
        ], reason: "Only the newer bell should ring when $way");
      }
    });
  });

  test("a jump shows its stage without ending a control, which goes on", () {
    final stages = [
      _rest,
      _Stage(
        "rise",
        script: [
          _rise(),
          _glow(1, 4.seconds, from: 0, curve: Curves.linear),
        ].all().keyed("move"),
      ),
    ];
    const target = PresentationPosition(0, 1);
    final fresh = _presentor(stages)..jumpTo(target, time: 1.seconds);
    final presentor = _presentor(stages)..playFor(100.ms);
    final heard = presentor.hearCues();
    final control = presentor.scripts.play(_sink(), key: "move");
    presentor
      ..playFor(500.ms)
      ..jumpTo(target, time: 1.seconds);
    expect(
      (presentor.lift, presentor.signals.read(_glow)),
      (fresh.lift, fresh.signals.read(_glow)),
      reason: "A jump should show the stage as the deck has it",
    );
    expect(
      control.status,
      ScriptStatus.running,
      reason: "Rebuilding a stage should not end what plays live",
    );
    presentor
      ..playFor(20.ms)
      ..playFor(200.ms);
    expect(
      presentor.lift,
      closeTo(-3.5, 0.11),
      reason: "The control should move the signal again",
    );
    presentor.playFor(5.seconds);
    expect(heard, [
      "control bell",
    ], reason: "The rebuilt script should give way to the control");
  });

  group("A review", () {
    final stages = [
      _Stage("first", beside: _rise().keyed("move")),
      const _Stage("second"),
    ];

    test("leaves the parked control and its bell alone", () {
      final presentor = _presentor(stages)
        ..playFor(100.ms)
        ..nextStage()
        ..playFor(100.ms);
      final heard = presentor.hearCues();
      final control = presentor.scripts.play(_sink(), key: "move");
      presentor
        ..playFor(500.ms)
        ..previousStage()
        ..playFor(3.seconds);
      expect(heard, isEmpty, reason: "A review should be silent");
      expect(
        presentor.lift,
        greaterThan(0),
        reason: "A parked control should not hold back the review",
      );
      presentor.returnToLive();
      expect(
        control.status,
        ScriptStatus.running,
        reason: "The review should not have ended the control",
      );
      expect(
        presentor.lift,
        closeTo(-2.5, 0.01),
        reason: "The control should be where it was parked",
      );
      presentor
        ..playFor(20.ms)
        ..playFor(3.seconds);
      expect(
        (presentor.lift, heard.join(", ")),
        (-10, "control bell"),
        reason: "The control should play to its end and ring once",
      );
    });

    test("gives a parked stage its signal back from a control in it", () {
      final presentor = _presentor([_rest, _Stage("rise", script: _rise())])
        ..playFor(100.ms)
        ..nextStage()
        ..playFor(1.seconds);
      final before = presentor.lift;
      presentor
        ..previousStage()
        ..scripts.play(_sink())
        ..playFor(500.ms);
      expect(
        presentor.lift,
        closeTo(-2.5, 0.2),
        reason: "The control should show in the review",
      );
      presentor.returnToLive();
      expect(presentor.lift, before, reason: "The picture should come back");
      presentor
        ..playFor(20.ms)
        ..playFor(1.seconds);
      expect(
        presentor.lift,
        closeTo(before + 2.5, 0.1),
        reason: "The parked stage should move its signal on",
      );
    });

    test("lets a control end the stage script under its key", () {
      final presentor = _presentor(stages)
        ..playFor(100.ms)
        ..nextStage()
        ..previousStage()
        ..playFor(200.ms)
        ..scripts.play(_sink(), key: "move")
        ..playFor(500.ms);
      expect(
        presentor.lift,
        closeTo(-2.5, 0.2),
        reason: "The control should be the only one to move the signal",
      );
      presentor.playFor(3.seconds);
      expect(
        presentor.lift,
        -10,
        reason: "The reviewed script should not come back",
      );
    });
  });
}
