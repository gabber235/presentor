import "package:flutter_test/flutter_test.dart";
import "package:presentor/live_input.dart";
import "package:presentor/presentor.dart" show NumDurationExtensions;

typedef _Transfer = ({double rate, double delivered});

LiveSimulation<_Transfer, double> _link({Duration start = Duration.zero}) =>
    LiveSimulation(
      start: start,
      initial: (rate: 100, delivered: 0),
      advance: (state, elapsed) => (
        rate: state.rate,
        delivered:
            state.delivered + state.rate * elapsed.inMicroseconds / 1000000,
      ),
      apply: (state, rate) => (rate: rate, delivered: state.delivered),
    );

void main() {
  test("what was delivered depends on every earlier rate", () {
    final link = _link().record(5.seconds, 10);

    expect(
      link.stateAt(10.seconds).delivered,
      closeTo(550, 1e-6),
      reason: "five seconds at 100 and five at 10 should deliver 550",
    );
    expect(
      link.stateAt(5.seconds).delivered,
      closeTo(500, 1e-6),
      reason: "a change of rate should keep what was already delivered",
    );
  });

  test("how often the state is read makes no difference", () {
    LiveSimulation<double, double> decay() => LiveSimulation(
      initial: 1.0,
      advance: (state, elapsed) =>
          state * (1 - elapsed.inMicroseconds / 1000000),
      apply: (state, input) => state + input,
    );
    final painted = decay();
    for (var at = Duration.zero; at < 2.seconds; at += 7.ms) {
      painted.stateAt(at);
    }
    painted.stateAt(4.seconds);

    final paintedAfter = painted.record(1503.ms, 2);
    final after = decay().record(1503.ms, 2);
    expect(
      paintedAfter.stateAt(3.seconds),
      after.stateAt(3.seconds),
      reason: "frames drawn on the way should not change where it ends up",
    );
    expect(
      paintedAfter.stateAt(3.seconds),
      paintedAfter.stateAt(3.seconds),
      reason: "reading one moment twice should not play the state on",
    );
  });

  test("a change leaves the simulation it was made from as it was", () {
    final before = _link();
    final after = before.record(1.seconds, 0);

    expect(
      before.stateAt(2.seconds).delivered,
      closeTo(200, 1e-6),
      reason: "a parked picture should keep the history it was drawn from",
    );
    expect(
      after.stateAt(2.seconds).delivered,
      closeTo(100, 1e-6),
      reason: "the new history should stop at the change",
    );
    expect(before.inputs, isEmpty, reason: "no input was added to the first");
  });

  test("inputs at one moment apply in the order they were recorded", () {
    final link = _link().record(1.seconds, 0).record(1.seconds, 40);

    expect(
      link.stateAt(1.seconds).rate,
      40,
      reason: "the last input at a moment should win",
    );
    expect(link.inputs, [
      SimulationInput(1.seconds, 0.0),
      SimulationInput(1.seconds, 40.0),
    ], reason: "both inputs should stay on the record, in order");
  });

  test("an input before the last recorded moment is refused", () {
    final link = _link(start: 1.seconds).record(3.seconds, 10);

    expect(
      () => link.record(2.seconds, 20),
      throwsArgumentError,
      reason: "a late input would change what was already shown",
    );
    expect(
      () => _link(start: 1.seconds).record(500.ms, 20),
      throwsArgumentError,
      reason: "nothing can happen before the start",
    );
    expect(
      link.stateAt(Duration.zero).delivered,
      0,
      reason: "before its start the simulation should show its first state",
    );
  });

  test("a step that takes no time is refused", () {
    expect(
      () => LiveSimulation<int, int>(
        initial: 0,
        advance: (state, _) => state,
        apply: (state, _) => state,
        step: Duration.zero,
      ),
      throwsArgumentError,
      reason: "steps of zero would never get anywhere",
    );
  });
}
