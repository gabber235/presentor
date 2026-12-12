import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:starlink/sky/flight.dart";
import "package:starlink/slides/flight_slide.dart";

Presentor _scene() =>
    Presentor(signals: Signals(), slides: [const FlightSlide()])
      ..tick(Duration.zero);

extension on Presentor {
  /// Plays on to presentation time [time] in 10 ms frames.
  void playTo(Duration time) {
    while (elapsed < time) {
      final next = elapsed + 10.ms;
      tick(next < time ? next : time);
    }
  }

  /// Clicks through the first [clicks] steps, one every eight seconds.
  void clickThrough(int clicks) {
    for (var click = 1; click <= clicks; click++) {
      playTo(Duration(seconds: click * 8));
      nextStage();
    }
  }
}

void main() {
  test("the house, office and ground station stand on land", () {
    for (final (name, turn) in [
      ("house", houseTurn),
      ("office", officeTurn),
      ("station", stationTurn),
    ]) {
      for (final along in [-60.0, 0.0, 60.0]) {
        expect(
          isGroundLand(onEarth(turn, Offset(along, 20))),
          isTrue,
          reason: "The $name stands on land, $along along the ground",
        );
      }
    }
  });

  test("the ship sails on the ocean", () {
    for (final along in [-100.0, 0.0, 100.0]) {
      expect(isGroundLand(onEarth(shipTurn, Offset(along, 20))), isFalse);
    }
  });

  test("every step opens fully", () {
    final presentor = _scene();
    for (final (step, signal) in [
      (0, flightPlane),
      (1, flightUplink),
      (2, flightInternet),
      (3, flightOffice),
      (4, flightFocus),
    ]) {
      if (step > 0) {
        presentor
          ..playTo(Duration(seconds: step * 8))
          ..nextStage();
      }
      presentor.playTo(Duration(seconds: step * 8 + 7));
      expect(presentor.signals.read(signal), 1, reason: "Step ${step + 1}");
    }
    presentor.playTo(const Duration(seconds: 60));
    expect(presentor.signals.read(flightApproach), 1);
  });

  test("going back from every step lands on the step before", () {
    for (var step = 1; step <= 4; step++) {
      final presentor = _scene()..clickThrough(step);
      presentor
        ..playTo(Duration(seconds: step * 8 + 4))
        ..previousStage()
        ..playTo(Duration(seconds: step * 8 + 8));
      expect(
        presentor.signals.read(flightFocus),
        0,
        reason: "Going back from step ${step + 1} leaves the house unfocused",
      );
    }
  });
}
