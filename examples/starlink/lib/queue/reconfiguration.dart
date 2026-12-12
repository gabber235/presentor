/// Starlink's reconfigurations as one saturated downlink sees them, from
/// the paper's §4.4 and Figure 9, in seconds on Starlink's clock.
///
/// Every reconfiguration resets the bandwidth allocation, whether or not
/// the dish changes satellite:
///
/// * the received rate starts to fall about 100 ms before the tick;
/// * the connection breaks for about 50 ms (45 ms on the downlink), so
///   nothing arrives;
/// * the tap is back at the narrow rate a fresh queue gets (§4.2), and
///   the rate climbs back over about 600 ms from the tick;
/// * it settles at a new stable level, often about 25% of the maximum
///   away from the one before.
///
/// The rates are [RateTrack]s built for a window of time, so the received
/// rate chart draws them as it draws any other rate.
library;

import "package:flutter/animation.dart";
import "package:starlink/queue/rate_track.dart";

/// How long before a reconfiguration the received rate starts to fall.
const reconfigurationLead = 0.1;

/// How long the connection breaks at a reconfiguration.
const reconfigurationBreak = 0.05;

/// How long after a reconfiguration the rate is stable again.
const reconfigurationRecovery = 0.6;

/// How long the received rate takes to reach the narrow tap once the
/// connection is back.
const _resume = 0.02;

/// Seconds between reconfigurations, and the first one in a minute
/// (seconds 12, 27, 42 and 57).
const reconfigurationInterval = 15.0;
const _firstTick = 12.0;

/// The link the talk follows: interval -1 ends with the 340 Mbps the climb
/// earned; interval 0, after the tick at second 12, settles 85 Mbps lower,
/// 25% of that (§4.4, Figure 9e). Later intervals shift by similar steps.
const reconfiguredLink = ReconfiguredLink([
  255,
  320,
  250,
  305,
  240,
  300,
  265,
  340,
]);

/// The same moment for a reconfiguration that keeps its satellite: the
/// same drop, break and climb (Figure 9a, dashed), to a shift of the same
/// size.
const sameSatelliteLink = ReconfiguredLink([263, 334]);

/// A saturated link through a run of reconfigurations: the rate the
/// dish gets and the rate its receiver sees.
class ReconfiguredLink {
  const ReconfiguredLink(this.levels, {this.narrow = 100});

  /// The stable rate of each interval between reconfigurations, in Mbps,
  /// repeating; interval 0 starts at second 12 of minute 0, interval -1
  /// ends there.
  final List<double> levels;

  /// The rate a reset leaves the tap at, in Mbps.
  final double narrow;

  /// The interval that second [at] falls in.
  static int intervalAt(double at) =>
      ((at - _firstTick) / reconfigurationInterval).floor();

  /// The reconfiguration that starts [interval].
  static double tickOf(int interval) =>
      _firstTick + reconfigurationInterval * interval;

  /// The stable rate of [interval], in Mbps.
  double levelOf(int interval) => levels[interval % levels.length];

  /// Whether the connection is broken at second [at].
  bool isBroken(double at) =>
      at - tickOf(intervalAt(at)) < reconfigurationBreak;

  /// How far the connection is down at second [at], from 0 to 1: it goes
  /// down in the last 10 ms before a reconfiguration, is 1 for as long as
  /// the connection [isBroken], and comes back over the 30 ms after.
  static double downAt(double at) {
    final interval = intervalAt(at);
    final rise = ((at - tickOf(interval + 1) + 0.01) / 0.01).clamp(0.0, 1.0);
    final since = at - tickOf(interval);
    final fall = 1 - ((since - reconfigurationBreak) / 0.03).clamp(0.0, 1.0);
    return Curves.easeInOut.transform(rise > fall ? rise : fall);
  }

  /// The stable level at second [at], gliding from the old level to the
  /// new one while the rate climbs back: where a line's name can sit
  /// without diving with every break.
  double settledAt(double at) {
    final interval = intervalAt(at);
    final climb = reconfigurationRecovery - reconfigurationBreak - _resume;
    final since = at - tickOf(interval) - reconfigurationBreak - _resume;
    final before = levelOf(interval - 1);
    return before +
        (levelOf(interval) - before) *
            Curves.easeInOut.transform((since / climb).clamp(0.0, 1.0));
  }

  /// The rate the receiver sees, exact from [from] to [to].
  RateTrack received(double from, double to) =>
      _build(_Kind.received, from, to, (track, tick, level) {
        final back = tick + reconfigurationBreak;
        return track
            .glide(
              tick - reconfigurationLead,
              0,
              seconds: reconfigurationLead,
              curve: Curves.easeIn,
            )
            .glide(back, narrow, seconds: _resume, curve: Curves.linear)
            .glide(
              back + _resume,
              level,
              seconds: reconfigurationRecovery - reconfigurationBreak - _resume,
            );
      });

  /// The rate the dish is allocated, which the tap shows, exact from
  /// [from] to [to]: it snaps to [narrow] at every reconfiguration and
  /// grows back with the received rate.
  RateTrack allocation(double from, double to) =>
      _build(_Kind.allocation, from, to, (track, tick, level) {
        final back = tick + reconfigurationBreak + _resume;
        return track
            .glide(tick, narrow, seconds: 0.04, curve: Curves.easeOut)
            .glide(
              back,
              level,
              seconds: reconfigurationRecovery - reconfigurationBreak - _resume,
            );
      });

  /// A track that starts at the stable level of the interval a second
  /// before [from] and adds [reset] for every reconfiguration that
  /// reaches into [from] to [to].
  ///
  /// The track depends only on the intervals it spans, so it is built once
  /// for them and kept: scenes read it every frame.
  RateTrack _build(
    _Kind kind,
    double from,
    double to,
    RateTrack Function(RateTrack track, double tick, double level) reset,
  ) {
    final first = intervalAt(from - 1);
    var last = first;
    while (tickOf(last + 1) - reconfigurationLead <= to) {
      last++;
    }
    return _built.putIfAbsent((this, kind, first, last), () {
      var track = RateTrack(levelOf(first));
      for (var interval = first + 1; interval <= last; interval++) {
        track = reset(track, tickOf(interval), levelOf(interval));
      }
      return track;
    });
  }

  static final _built = <(ReconfiguredLink, _Kind, int, int), RateTrack>{};
}

/// Which track of a [ReconfiguredLink] was built.
enum _Kind { received, allocation }
