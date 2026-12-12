import "package:flutter/animation.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:starlink/queue/corner_chart.dart";
import "package:starlink/queue/rate_track.dart";
import "package:starlink/queue/sky_cast.dart";
import "package:starlink/queue/sky_stage.dart";
import "package:starlink/queue/tap.dart";
import "package:starlink/slides/bandwidth_slide.dart";

Presentor _scene() =>
    Presentor(signals: Signals(), slides: [const BandwidthSlide()])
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

  double get downRate => signals.read(bandwidthDownTap.rate);
  double get upRate => signals.read(uploadTap.rate);

  /// The download rate the receiver sees now.
  double get received =>
      signals.read(bandwidthDownReceived).valueAt(signals.read(bandwidthTime));

  /// How many download packets show, on the rail or on their way.
  int get packets => bandwidthDownlink.sprites
      .where(
        (sprite) =>
            signals.read(sprite.packet) != 0 &&
            signals.read(sprite.opacity) > 0.99,
      )
      .length;
}

void main() {
  group("a rate track", () {
    test("glides from wherever it is when a glide starts", () {
      final track = const RateTrack(100)
          .glide(0, 340, seconds: 2)
          .glide(1, 100, seconds: 1, curve: Curves.linear);
      expect(track.valueAt(-1), 100);
      expect(track.valueAt(1), closeTo(220, 0.01));
      expect(track.valueAt(1.5), closeTo(160, 0.01));
      expect(track.valueAt(5), 100);
    });

    test("only grows forward in time", () {
      final track = const RateTrack(0).glide(2, 1);
      expect(() => track.glide(1, 0), throwsArgumentError);
    });
  });

  test("the stage opens from scene 6's small card", () {
    final presentor = _scene()..playTo(8.seconds);
    expect(
      presentor.signals.read(skyCard.place),
      const Place.rect(SkyZoom.pairCard),
    );
    expect(presentor.signals.read(satellite.place), SkyZoom.pairSatellite);
    expect(
      presentor.signals.read(bandwidthDownQueue.place),
      SkyZoom.pairQueue.on(SkyZoom.pairCard),
    );
    expect(presentor.signals.read(bandwidthDownTap.shown), 1);
  });

  test("a gentle sender gets through at its own rate on a narrow tap", () {
    final presentor = _scene()
      ..clickThrough(0)
      ..playTo(8.seconds);
    expect(presentor.downRate, closeTo(100, 0.5));
    expect(presentor.received, 50);
  });

  test("pushing hard fills the queue but leaves the tap narrow", () {
    final presentor = _scene()
      ..clickThrough(1)
      ..playTo(19.seconds);
    expect(presentor.packets, greaterThanOrEqualTo(7));
    expect(presentor.downRate, closeTo(100, 0.5));
    expect(presentor.received, closeTo(100, 0.5));
  });

  test("a full queue opens the tap 3.4 times, and the queue stays full", () {
    final presentor = _scene()
      ..clickThrough(2)
      ..playTo(28.seconds);
    expect(presentor.downRate, closeTo(340, 1));
    expect(presentor.received, closeTo(340, 1));
    final counts = <int>{};
    for (var frame = 0; frame < 30; frame++) {
      presentor.playTo(28.seconds + 100.ms * frame);
      counts.add(presentor.packets);
    }
    expect(counts, everyElement(inInclusiveRange(7, 9)));
  });

  test("each tap's rate stands out while it changes, and the note comes "
      "in once the download tap has opened", () {
    final presentor = _scene()..clickThrough(2);
    double focus(Tap tap) => presentor.signals.read(tap.focus);
    // Stage 3 starts at 20 s; the tap opens over 2.4 s.
    presentor.playTo(21.seconds);
    expect(focus(bandwidthDownTap), 1);
    expect(presentor.signals.read(bandwidthDownTap.noted), 0);
    presentor.playTo(28.seconds);
    expect(focus(bandwidthDownTap), 0);
    expect(presentor.signals.read(bandwidthDownTap.noted), 1);
    expect(
      presentor.signals.read(bandwidthDownTap.noteReveal.progress),
      LetterRunProgress.done,
      reason: "The note is revealed in full once the tap is noted",
    );

    presentor.nextStage();
    var upFocused = false;
    while (presentor.elapsed < 39.seconds) {
      presentor.playTo(presentor.elapsed + 100.ms);
      upFocused |= focus(uploadTap) == 1;
    }
    expect(upFocused, isTrue, reason: "The upload rate stands out as it opens");
    expect(focus(uploadTap), 0);

    presentor.nextStage();
    var downFocused = false;
    upFocused = false;
    while (presentor.elapsed < 49.seconds) {
      presentor.playTo(presentor.elapsed + 100.ms);
      upFocused |= focus(uploadTap) == 1;
      downFocused |= focus(bandwidthDownTap) == 1;
    }
    expect(upFocused && downFocused, isTrue, reason: "Both stand out closing");
    expect(focus(uploadTap) + focus(bandwidthDownTap), 0);
  });

  test("the upload tap doubles from 30 to 60", () {
    final presentor = _scene()
      ..clickThrough(3)
      ..playTo(39.seconds);
    expect(presentor.upRate, closeTo(60, 0.5));
  });

  test("stopping empties the queues and closes both taps", () {
    final presentor = _scene()
      ..clickThrough(4)
      ..playTo(49.seconds);
    expect(presentor.packets, 0);
    expect(presentor.downRate, closeTo(100, 0.5));
    expect(presentor.upRate, closeTo(30, 0.5));
    expect(presentor.received, 0);
    expect(presentor.signals.read(cornerChartChecks.first), 1);
  });

  test("going back from any step and playing on keeps tiles and model in "
      "step", () {
    final presentor = _scene()..clickThrough(4);
    var time = 50.seconds;
    for (var stage = 4; stage > 0; stage--) {
      presentor
        ..playTo(time)
        ..previousStage();
      time += 2345.ms;
    }
    presentor.playTo(time + 8.seconds);
    expect(presentor.downRate, closeTo(100, 0.5));
    expect(presentor.received, 50);
  });
}
