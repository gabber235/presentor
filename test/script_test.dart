import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/script/script.dart" show AttachedScript;

void main() {
  final x = Signal.constant(0.0, debugLabel: "x");

  test("a script knows its duration where that can be known", () {
    expect(nothing.duration, Duration.zero, reason: "nothing takes no time");
    expect(
      [wait(100.ms), x(1, 200.ms)].sequence().duration,
      300.ms,
      reason: "a sequence adds up its steps",
    );
    expect(
      [wait(100.ms), wait(250.ms)].all().duration,
      250.ms,
      reason: "parallel branches take as long as the longest",
    );
    expect(
      wait(100.ms).at(0.5, wait(200.ms)).duration,
      250.ms,
      reason: "what is attached can outlast its host",
    );
    expect(
      wait(100.ms).loop(times: 3).duration,
      300.ms,
      reason: "a counted loop takes all its rounds",
    );
    for (final open in [
      wait(100.ms).loop(),
      act((_) => nothing),
      waitUntil((_) => true),
      [wait(1.seconds), act((_) => nothing)].sequence(),
    ]) {
      expect(
        open.duration,
        isNull,
        reason: "$open is only known once it plays",
      );
    }
  });

  test("a script made to last a time takes exactly that", () {
    final script = [
      wait(100.ms),
      wait(100.ms).at(0.5, wait(170.ms)),
      [wait(33.ms), wait(71.ms)].all(),
      wait(7.ms).loop(times: 3),
    ].sequence();
    for (final length in [1.ms, 333.ms, 1.seconds, 12345.ms]) {
      expect(
        script.lasting(length).duration,
        length,
        reason: "rounding inside must not move the end",
      );
    }
    expect(
      [
        for (var i = 0; i < 7; i++) wait(10.ms),
      ].sequence().lasting(100.ms).duration,
      100.ms,
      reason: "steps that do not divide evenly must still add up",
    );
  });

  test("retiming a script moves its points and keeps what is attached", () {
    final bell = wait(80.ms);
    final script = wait(1.seconds).at(0.5, bell, name: "land").lasting(300.ms);
    expect(
      script,
      isA<AttachedScript>()
          .having((it) => it.host.duration, "host", 300.ms)
          .having((it) => it.points.single.progress, "progress", 0.5)
          .having((it) => it.points.single.name, "name", "land")
          .having((it) => it.points.single.script, "script", same(bell)),
      reason: "the point is linked to the move, and the bell keeps its pace",
    );
  });

  test("a script refuses what cannot be played", () {
    expect(
      () => wait(-1.ms),
      throwsArgumentError,
      reason: "time cannot run backwards",
    );
    expect(
      () => wait(1.seconds).at(1.5, nothing),
      throwsArgumentError,
      reason: "a point lies on the script",
    );
    expect(
      () => waitUntil((_) => true).at(0.5, nothing),
      throwsArgumentError,
      reason: "a wait for input has no known midpoint",
    );
    expect(
      () => wait(
        1.seconds,
      ).at(0.2, nothing, name: "land").at(0.4, nothing, name: "land"),
      throwsArgumentError,
      reason: "an editor tells points apart by name",
    );
    expect(
      () => act((_) => nothing).lasting(1.seconds),
      throwsStateError,
      reason: "an open length cannot be scaled",
    );
  });
}
