import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";
import "package:starlink/queue/question_chips.dart";
import "package:starlink/sky/path_traffic.dart";
import "package:starlink/sky/probe_traffic.dart";
import "package:starlink/slides/timestamp_slide.dart";
import "package:starlink/starlink.dart";

extension on Presentor {
  /// Plays on to presentation time [time] in 10 ms frames.
  void playTo(Duration time) {
    while (elapsed < time) {
      final next = elapsed + 10.ms;
      tick(next < time ? next : time);
    }
  }

  /// Clicks once [seconds] after the last click.
  void clickAfter(num seconds) {
    playTo(elapsed + Duration(milliseconds: (seconds * 1000).round()));
    nextStage();
  }
}

Presentor _scene() =>
    Presentor(signals: Signals(), slides: const [TimestampSlide()])
      ..tick(Duration.zero);

void main() {
  group("the measured stream", () {
    final probes = probesUntil(80);

    test("the queue serves packets first in, first out", () {
      for (var index = 1; index < probes.length; index++) {
        expect(probes[index].exit, greaterThan(probes[index - 1].exit));
        expect(probes[index].exit, greaterThanOrEqualTo(probes[index].enter));
      }
    });

    test("the queue swells and drains", () {
      final queue = probeQueue(probes);
      final lengths = [
        for (var at = 20.0; at < 80; at += 0.25) waitingAt(queue, at),
      ];
      expect(lengths.reduce((a, b) => a > b ? a : b), inInclusiveRange(10, 12));
      expect(lengths.reduce((a, b) => a < b ? a : b), lessThanOrEqualTo(1));
    });

    test("every 8 seconds the queue climbs from almost empty to 8 or more "
        "within 4 seconds", () {
      final queue = probeQueue(probes);
      var low = double.negativeInfinity;
      final climbs = <double>[];
      for (var at = 20.0; at < 80; at += 0.25) {
        final waiting = waitingAt(queue, at);
        if (waiting <= 2) low = at;
        if (waiting >= 8 && at - low <= 4) {
          climbs.add(at);
          low = double.negativeInfinity;
        }
      }
      expect(climbs.length, greaterThanOrEqualTo(7), reason: "$climbs");
    });

    test("some packets are lost, dropped as they reach the head", () {
      final lost = probes.where((probe) => probe.lost).toList();
      expect(lost, isNotEmpty);
      for (final probe in lost) {
        expect(probe.exit, greaterThanOrEqualTo(probe.enter));
      }
    });
  });

  test("the box grows out of the second, then the ends come in", () {
    final presentor = _scene()..playTo(const Duration(seconds: 2));
    expect(presentor.signals.read(probeIntro), 1);
    expect(presentor.signals.read(probeEnds), 0);
    expect(presentor.signals.read(probeStream), 0);
    for (final drop in questionDrops) {
      expect(presentor.signals.read(drop), 1, reason: "Scene 4's questions");
    }
    presentor.playTo(const Duration(seconds: 7));
    expect(presentor.signals.read(probeEnds), 1);
    expect(presentor.signals.read(probeStream), 0.35);
  });

  test("every step opens fully", () {
    final presentor = _scene()
      ..clickAfter(7)
      ..playTo(const Duration(seconds: 9));
    expect(presentor.signals.read(probeSent), 1);
    presentor
      ..clickAfter(1)
      ..playTo(presentor.elapsed + const Duration(seconds: 4));
    expect(presentor.signals.read(probeHeroIn), 1);
    expect(presentor.signals.read(probeBracket), 1);
    expect(
      presentor.signals.read(probeRoom),
      0,
      reason: "The path keeps the free room until the arrivals line needs it",
    );
    for (final (signal, name) in [
      (probeLine, "timeline"),
      (probeOpen, "box"),
      (probeChart, "chart"),
      (probePins.last, "pins"),
    ]) {
      presentor
        ..clickAfter(0)
        ..playTo(presentor.elapsed + const Duration(seconds: 3));
      expect(presentor.signals.read(signal), 1, reason: name);
    }
    expect(presentor.signals.read(probeStream), 1);
    expect(
      presentor.signals.read(probeRoom),
      1,
      reason: "The path makes room for the arrivals line and the chart",
    );
  });

  test("the stamped packet drifts on until the click, then goes on", () {
    final presentor = _scene()
      ..clickAfter(7)
      ..playTo(const Duration(seconds: 10));
    final drifted = presentor.signals.read(probeHeroOut);
    expect(drifted, inExclusiveRange(0.1, 0.85));
    presentor.playTo(const Duration(seconds: 11));
    expect(presentor.signals.read(probeHeroOut), greaterThan(drifted));
    presentor
      ..nextStage()
      ..playTo(const Duration(seconds: 11, milliseconds: 200));
    final moving = presentor.signals.read(probeHeroOut);
    expect(moving, inExclusiveRange(drifted, 1));
    presentor.playTo(const Duration(seconds: 15));
    expect(presentor.signals.read(probeHeroIn), 1);
  });

  test("going back from the delay step shows the stamped packet again", () {
    final presentor = _scene()
      ..clickAfter(7)
      ..clickAfter(4)
      ..playTo(const Duration(seconds: 13))
      ..previousStage()
      ..playTo(const Duration(seconds: 15));
    expect(presentor.signals.read(probeSent), 1);
    expect(presentor.signals.read(probeHeroIn), 0);
    expect(presentor.signals.read(probeReceived), 0);
  });

  testWidgets("the arrivals row shows each loss as a gap between arrivals", (
    tester,
  ) async {
    final take = await tester.take(starlinkDeck, 4);
    await take.seek(stage: 3, time: const Duration(seconds: 4));
    final shapes = take.frame().shapes;
    Shape? find(String label) =>
        shapes.where((shape) => shape.label == label).firstOrNull;
    final arrivals = shapes
        .where((shape) => shape.label?.startsWith("arrival ") ?? false)
        .toList();
    final losses = shapes
        .where((shape) => shape.label?.startsWith("lost slot ") ?? false)
        .toList();
    expect(losses, isNotEmpty, reason: "A loss shows in the row");
    for (final arrival in arrivals) {
      expect(
        arrival.bounds.height,
        greaterThanOrEqualTo(80),
        reason: "The row is the point of this step, so its packets are big",
      );
    }
    for (final loss in losses) {
      final id = int.parse(loss.label!.split(" ").last);
      final before = find("arrival ${id - 1}") ?? find("lost slot ${id - 1}");
      final after = find("arrival ${id + 1}") ?? find("lost slot ${id + 1}");
      if (before == null || after == null) continue;
      expect(before.bounds.right, lessThan(loss.bounds.left), reason: "$id");
      expect(after.bounds.left, greaterThan(loss.bounds.right), reason: "$id");
    }
  });

  test("going back from the first stamp shows both ends again", () {
    final presentor = _scene()
      ..clickAfter(7)
      ..playTo(const Duration(seconds: 8))
      ..previousStage()
      ..playTo(const Duration(seconds: 9));
    expect(presentor.signals.read(probeIntro), 1);
    expect(presentor.signals.read(probeEnds), 1);
    expect(presentor.signals.read(probeSent), 0);
  });
}
