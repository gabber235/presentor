import "package:presentor_cli/src/deck/run_times.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

void main() {
  final start = DateTime(2000);

  test("the line has each step that took time", () {
    final times = RunTimes(now: start)
      ..did("to prepare", at: start.add(10.ms))
      ..did("to build the app", at: start.add(2010.ms))
      ..did("for the rest", at: start.add(2510.ms));
    expect(
      times.line,
      "Took 2.5 s: 2.0 s to build the app, 0.5 s for the rest.",
      reason: "A step of a moment should not be in the way",
    );
  });

  test("a step that ended before the last one is left out", () {
    final times = RunTimes(now: start)
      ..did("to start the app", at: start.add(3.seconds))
      ..did("to load the code", at: start.add(2.seconds));
    expect(
      times.line,
      "Took 3.0 s: 3.0 s to start the app.",
      reason: "No step should take less than nothing",
    );
  });
}
