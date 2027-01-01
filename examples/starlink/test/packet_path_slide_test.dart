import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:starlink/sky/flight.dart";
import "package:starlink/sky/packet_path.dart";
import "package:starlink/sky/path_traffic.dart";
import "package:starlink/slides/flight_slide.dart";
import "package:starlink/slides/packet_path_slide.dart";

Presentor _scene() =>
    Presentor(signals: Signals(), slides: [const PacketPathSlide()])
      ..tick(Duration.zero);

extension on Presentor {
  /// Plays on to presentation time [time] in 10 ms frames.
  void playTo(Duration time) {
    while (elapsed < time) {
      final next = elapsed + 10.ms;
      tick(next < time ? next : time);
    }
  }

  /// Clicks through the first [clicks] steps, one every ten seconds.
  void clickThrough(int clicks) {
    for (var click = 1; click <= clicks; click++) {
      playTo(Duration(seconds: click * 10));
      nextStage();
    }
  }
}

/// A reconfiguration at scene time 50, and the route change it makes.
const _tick = 50.0;

void main() {
  test("the laptop and the server stand on land", () {
    for (final (name, turn) in [
      ("laptop", laptopTurn),
      ("server", serverTurn),
    ]) {
      for (final along in [-50.0, 0.0, 50.0]) {
        expect(
          isGroundLand(onEarth(turn, Offset(along, 20))),
          isTrue,
          reason: "The $name stands on land, $along along the ground",
        );
      }
    }
  });

  test("the clock ticks at seconds 12, 27, 42 and 57 of every minute", () {
    expect(ticksAt(11.9), 0);
    expect(ticksAt(12), 1);
    expect(ticksAt(57), 4);
    expect(ticksAt(72), 5);
    expect(nextTickAfter(0), 12);
    expect(nextTickAfter(57), 72);
  });

  test("each reconfiguration changes exactly one satellite", () {
    for (var ticks = 1; ticks < 8; ticks++) {
      final (was, now) = (routeAfter(ticks - 1), routeAfter(ticks));
      final changed =
          (was.serving != now.serving ? 1 : 0) +
          (was.relay != now.relay ? 1 : 0);
      expect(changed, 1, reason: "Tick $ticks");
      expect(now.serving != was.serving, ticks.isEven, reason: "Tick $ticks");
    }
  });

  group("traffic", () {
    test("a queue sends nothing while the network rewires", () {
      final traffic = PathTraffic(ticks: [_tick], now: _tick + 10);
      for (final queue in [traffic.uploadQueue, traffic.downloadQueue]) {
        for (final stay in queue) {
          final during =
              stay.sent >= _tick && stay.sent < _tick + Rewire.linkDown;
          expect(during, isFalse, reason: "Sent at ${stay.sent}");
        }
      }
    });

    test("the upload queue grows during the break and drains after", () {
      final calm = PathTraffic(ticks: const [], now: _tick + 10);
      final rewired = PathTraffic(ticks: [_tick], now: _tick + 10);
      final justBefore = waitingAt(calm.uploadQueue, _tick + 0.95);
      final during = waitingAt(rewired.uploadQueue, _tick + 0.95);
      expect(during, greaterThan(justBefore));
      expect(waitingAt(rewired.uploadQueue, _tick + 6), lessThanOrEqualTo(5));
    });

    test("no upload packet is lost, some download packets are", () {
      final ticks = [for (var tick = 40.0; tick < 70; tick += 2.5) tick];
      final traffic = PathTraffic(ticks: ticks, now: 75);
      expect(traffic.uploads.every((trip) => trip.lostAt.isInfinite), isTrue);
      expect(traffic.downloads.any((trip) => trip.lostAt.isFinite), isTrue);
    });

    test("upload packets wait at a node that stays on the route", () {
      final ticks = [for (var tick = 40.0; tick < 70; tick += 2.5) tick];
      final traffic = PathTraffic(ticks: ticks, now: 75);
      var waits = 0;
      for (final trip in traffic.uploads) {
        for (final leg in trip.legs.where((leg) => leg.waiting)) {
          waits++;
          final route = routeAfter(
            ticks.where((tick) => tick <= leg.start).length,
          );
          expect(
            !leg.from.inSpace || route.hops.contains(leg.from),
            isTrue,
            reason: "Waits at ${leg.from}",
          );
        }
      }
      expect(waits, greaterThan(0));
    });

    test("every packet's trip runs forward in time", () {
      final traffic = PathTraffic(ticks: [42, 44.5, 47], now: 60);
      for (final trip in [...traffic.uploads, ...traffic.downloads]) {
        for (final leg in trip.legs) {
          expect(leg.end, greaterThanOrEqualTo(leg.start));
        }
      }
    });

    test("a queue shows its packets in order from the head", () {
      final traffic = PathTraffic(ticks: const [], now: 50);
      final slots = slotsAt(
        traffic.uploadQueue,
        50,
        slots: 6,
      ).where((slot) => slot.alpha == 1).map((slot) => slot.slot).toList();
      for (var index = 1; index < slots.length; index++) {
        expect(slots[index], greaterThan(slots[index - 1]));
      }
    });
  });

  test("every step opens fully", () {
    final presentor = _scene();
    for (final (step, signal) in [
      (0, pathOpen),
      (1, pathUpload),
      (2, pathDownload),
      (3, pathFocus),
    ]) {
      if (step > 0) {
        presentor
          ..playTo(Duration(seconds: step * 10))
          ..nextStage();
      }
      presentor.playTo(Duration(seconds: step * 10 + 8));
      expect(presentor.signals.read(signal), 1, reason: "Step ${step + 1}");
    }
  });

  test("the scene ends on its fourth step", () {
    expect(const PacketPathSlide().scriptSteps(), hasLength(4));
  });

  test("the view pulls back from where scene 2's drift left it", () {
    final presentor = Presentor(
      signals: Signals(),
      slides: const [FlightSlide(), PacketPathSlide()],
    )..tick(Duration.zero);
    for (var click = 1; click <= 5; click++) {
      presentor
        ..playTo(Duration(seconds: click * 10))
        ..nextStage();
    }
    expect(presentor.currentSlideIndex, 1);
    final approach = presentor.signals.read(flightApproach);
    expect(approach, inExclusiveRange(0, 1));
    expect(presentor.signals.read(pathApproach), approach);
    expect(presentor.signals.read(pathEntry), closeTo(50, 0.1));
    expect(presentor.signals.read(pathTime), closeTo(50, 0.1));
    presentor.playTo(const Duration(seconds: 60));
    expect(presentor.signals.read(pathOpen), 1);
    expect(presentor.signals.read(pathTime), closeTo(60, 0.1));
  });

  test("scene 2's satellites start where it left them", () {
    for (final time in [pathStart, 50.0, 80.0]) {
      final (left, _) = fleetAt(1, time);
      expect(PathNode.serving0.sceneTwoSpot(time) + sway(time, 2.1), left);
      expect(
        PathNode.relay0.sceneTwoSpot(time) + sway(time, 0),
        satelliteAt(1, time),
      );
    }
  });

  test("going back from every step lands on the step before", () {
    for (var step = 1; step <= 3; step++) {
      final presentor = _scene()..clickThrough(step);
      presentor
        ..playTo(Duration(seconds: step * 10 + 4))
        ..previousStage()
        ..playTo(Duration(seconds: step * 10 + 14));
      expect(presentor.signals.read(pathOpen), 1, reason: "Back from $step");
      final shown = [pathUpload, pathDownload, pathFocus];
      for (final (index, signal) in shown.indexed) {
        expect(
          presentor.signals.read(signal),
          index < step - 1 ? 1 : 0,
          reason: "Back from $step",
        );
      }
    }
  });
}
