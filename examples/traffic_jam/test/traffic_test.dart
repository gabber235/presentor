import "package:flutter_test/flutter_test.dart";
import "package:traffic_jam/src/traffic.dart";

void main() {
  final traffic = Traffic(brake: true);

  test("the ring starts like the 2008 experiment and develops brief stops", () {
    final start = traffic.at(0);
    expect(
      start.velocity,
      hasLength(22),
      reason: "22 drivers shared the track",
    );
    expect(
      start.velocity.map((v) => v * 3.6),
      everyElement(closeTo(30, 1e-10)),
      reason: "the requested speed was 30 km/h",
    );
    final gaps = List.generate(22, start.gap);
    expect(
      gaps,
      everyElement(closeTo(230 / 22, 1e-10)),
      reason: "the drivers start evenly spaced over 230 m",
    );
    final stopped = <int>{};
    final restarted = <int>{};
    var closest = Traffic.spacing;
    var lowest = Traffic.speed;
    for (var step = 0; step <= 1500; step++) {
      final fleet = traffic.at(step / 50);
      for (final (i, speed) in fleet.velocity.indexed) {
        if (fleet.gap(i) < closest) closest = fleet.gap(i);
        if (speed < lowest) lowest = speed;
        if (step >= 25 &&
            fleet.position(i) - traffic.at((step - 25) / 50).position(i) <
                .001) {
          stopped.add(i);
        }
        if (speed > 6 && stopped.contains(i)) restarted.add(i);
      }
    }
    expect(
      closest,
      greaterThanOrEqualTo(5.5 - 1e-10),
      reason: "even at the seam no two centres can overlap",
    );
    expect(lowest, isNonNegative, reason: "cars should never reverse");
    expect(
      restarted.length,
      greaterThan(1),
      reason: "several cars move less than 1 mm in half a second and restart",
    );
  });

  test("the queue travels backwards while its members drive forwards", () {
    final samples = [
      for (final t in [3.5, 4.5, 5.3]) traffic.at(t),
    ];
    expect(samples.map((f) => f.slowest(4)), [
      0,
      1,
      2,
    ], reason: "the handoff moves back one driver at each snapshot");
    expect(
      samples.first.velocity.first,
      closeTo(25 / 3 - 4.5, 1e-10),
      reason: "one driver brakes for exactly 75 steps",
    );
    final before = traffic.at(18);
    final after = traffic.at(27);
    for (final (frame, degrees) in [(before, 234.7373), (after, 285.2634)]) {
      expect(
        frame.position(0) * 360 / 230,
        closeTo(degrees, .001),
        reason:
            "the chosen car should match the independently calculated key frame",
      );
    }
    expect(
      after.position(0),
      greaterThan(before.position(0)),
      reason: "the tapped car should continue clockwise",
    );
    expect(
      after.position(after.slowest()) % 230,
      lessThan(before.position(before.slowest()) % 230),
      reason:
          "the stopped region should move counterclockwise on this part of the track",
    );
  });

  test("rewind, replacement and random access are independent", () {
    final clean = Traffic(brake: false);
    final replay = Traffic(brake: true);
    for (final t in [30.0, 18.0, 2.0, 3.5, 0.0, 5.3, 27.0, 30.0]) {
      final frame = traffic.at(t);
      final other = replay.at(t);
      expect(
        frame.velocity,
        other.velocity,
        reason: "seeking to $t should reproduce all speeds",
      );
      expect(
        List.generate(22, frame.position),
        List.generate(22, other.position),
        reason: "seeking to $t should reproduce all positions",
      );
      expect(
        clean.at(t).velocity,
        everyElement(Traffic.speed),
        reason: "without a brake the uniform solution is stable to roundoff",
      );
      if (t <= 2) {
        expect(
          frame.velocity,
          clean.at(t).velocity,
          reason: "both histories agree up to the tap",
        );
      }
    }
  });
}
