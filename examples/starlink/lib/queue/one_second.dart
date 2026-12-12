/// The paper's one second downlink test (§4, Figure 2), redrawn from its
/// numbers: 500 Mbps sent towards the dish for one second, more than the
/// link carries.
///
/// Every curve is a pure function of send time in milliseconds, so the
/// chart can be drawn up to any moment of the playback. The shapes follow
/// the text of §4.1 to §4.3:
///
/// * the received rate starts at the ≈ 100 Mbps baseline and climbs over
///   ≈ 400 ms to a plateau of ≈ 340 Mbps, 3.4 times as much (§4.2);
/// * delay and loss rise steeply over the first ≈ 100 ms. On the downlink
///   the AQM is mild, so delay stays high while loss falls back to a lower,
///   stable level as the bandwidth grows (§4.2, §4.3);
/// * in the final tens of milliseconds delay rises in a straight line and
///   loss drops to zero: nothing pushes the last packets out of the head
///   drop queue, so they drain in order, each having waited longer (§4.1).
///
/// The axes carry no delay or loss values: the paper's figure gives only
/// their shapes, so the chart shows only shapes.
library;

import "dart:math" as math;

/// How long the test sends, in milliseconds.
const oneSecond = 1000.0;

/// The send rate, in Mbps.
const sentRate = 500.0;

/// The rate available from the first packet on, and the plateau the
/// allocation climbs to, in Mbps (§4.2).
const baselineRate = 100.0;
const plateauRate = 340.0;

/// How long the received rate takes to climb to its plateau.
const climbTime = 400.0;

/// How long delay and loss take to shoot up.
const spikeTime = 100.0;

/// The final stretch of sending in which delay ramps and loss stops.
const endStretch = 60.0;

/// The top of the rate axis, in Mbps.
const rateTop = 560.0;

double _smooth(double t) {
  final u = t.clamp(0.0, 1.0);
  return u * u * (3 - 2 * u);
}

/// The received rate at send time [ms], in Mbps.
double receivedAt(double ms) =>
    baselineRate + (plateauRate - baselineRate) * _smooth(ms / climbTime);

/// The rate a normal link would deliver from the first moment: flat at the
/// link's speed.
double expectedAt(double ms) => plateauRate;

/// The delay a normal link shows at send time [ms]: its queue fills at
/// once, so the delay rises once and then holds.
double normalDelayAt(double ms) =>
    0.18 + (0.5 - 0.18) * _smooth(ms / (spikeTime * 0.6));

/// The share of packets a normal link loses at send time [ms]: whatever
/// does not fit, at a steady rate, for as long as sending lasts.
double normalLossAt(double ms) => 0.4 * _smooth(ms / (spikeTime * 0.6));

/// The delay at send time [ms], from 0 (the propagation delay alone) to 1
/// (the top of the chart).
double delayAt(double ms) {
  const floor = 0.18;
  final rise = 1 - math.pow(1 - (ms / spikeTime).clamp(0.0, 1.0), 3);
  final end = ((ms - (oneSecond - endStretch)) / endStretch).clamp(0.0, 1.0);
  return floor + (heldDelay - floor) * rise + (topDelay - heldDelay) * end;
}

/// The delay [delayAt] holds while the queue is full, and the delay it
/// climbs to by the end of sending, as the queue drains.
const heldDelay = 0.62;
const topDelay = 0.9;

/// The share of packets lost [lossAt] settles to while the queue is full,
/// until sending ends.
const settledLoss = 0.34;

/// The share of packets lost at send time [ms], from 0 to 1 of the chart.
double lossAt(double ms) {
  const peak = 0.74;
  const settled = settledLoss;
  const peakAt = 80.0;
  final double shape;
  if (ms <= peakAt) {
    shape = peak * _smooth(ms / peakAt);
  } else {
    final fall = _smooth((ms - peakAt) / (climbTime - peakAt));
    shape = peak + (settled - peak) * fall;
  }
  final stop = ((ms - (oneSecond - endStretch)) / endStretch).clamp(0.0, 1.0);
  return shape * (1 - _smooth(stop));
}

/// How far the queue's conveyor has moved by send time [ms], in slots: in
/// step with the received rate, so the queue serves faster as the
/// bandwidth grows. It is not to scale: one slot stands for many packets.
double conveyorAt(double ms) {
  const step = 4.0;
  const slotsPerMbpsMs = 1.4 / (plateauRate * 100);
  final end = ms.clamp(0.0, oneSecond);
  var moved = 0.0;
  for (var at = 0.0; at < end; at += step) {
    final width = math.min(step, end - at);
    moved += receivedAt(at + width / 2) * width;
  }
  return moved * slotsPerMbpsMs;
}

/// How full the queue is at send time [ms], from 0 to 1: it fills within
/// the first ≈ 40 ms, as the 400 Mbps surplus over the baseline piles
/// into its ≈ 1,500 packets (§4.1), and stays full while sending lasts.
double fillAt(double ms) => _smooth(ms / 45);

/// The three things the next scenes explain, numbered as on the chart: the
/// climb, the spike, and the end.
enum OneSecondMark {
  climb,
  spike,
  end;

  int get number => index + 1;
}
