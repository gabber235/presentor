import "package:flutter/animation.dart";
import "package:flutter/foundation.dart";

/// A rate over scene time, as a start value and the glides the script has
/// added since: the bandwidth a tap gets, or the rate a receiver sees.
///
/// Every glide starts from wherever the track is when it begins, so a glide
/// added while another still runs takes over smoothly. The whole history
/// stays readable, which is what a chart that scrolls needs; a replay that
/// adds the same glides at the same times draws the same lines, and gives an
/// equal track.
@immutable
class RateTrack {
  const RateTrack(this.start) : _glides = const [];

  const RateTrack._(this.start, this._glides);

  /// The rate before the first glide.
  final double start;
  final List<_Glide> _glides;

  /// This track with a glide to [to] that starts at scene second [at] and
  /// takes [seconds].
  ///
  /// Throws when [at] lies before the start of the last glide, since a
  /// track only grows forward in time.
  RateTrack glide(
    double at,
    double to, {
    double seconds = 0.6,
    Curve curve = Curves.easeInOut,
  }) {
    if (_glides.isNotEmpty && at < _glides.last.at) {
      throw ArgumentError.value(
        at,
        "at",
        "comes before the last glide at ${_glides.last.at}",
      );
    }
    return RateTrack._(start, [
      ..._glides,
      _Glide(at, valueAt(at), to, seconds, curve),
    ]);
  }

  /// The rate the track comes to rest at once its last glide has ended.
  double get end => _glides.isEmpty ? start : _glides.last.to;

  /// The scene second from which the track rests at [end]: the end of its
  /// last glide, or the beginning of time without one.
  double get restsFrom => _glides.isEmpty
      ? double.negativeInfinity
      : _glides.last.at + _glides.last.seconds;

  /// The rate at scene second [at].
  double valueAt(double at) {
    for (final glide in _glides.reversed) {
      if (glide.at <= at) return glide.valueAt(at);
    }
    return start;
  }

  @override
  bool operator ==(Object other) =>
      other is RateTrack &&
      other.start == start &&
      listEquals(other._glides, _glides);

  @override
  int get hashCode => Object.hash(start, Object.hashAll(_glides));
}

@immutable
class _Glide {
  const _Glide(this.at, this.from, this.to, this.seconds, this.curve);

  final double at;
  final double from;
  final double to;
  final double seconds;
  final Curve curve;

  double valueAt(double time) {
    final t = seconds <= 0 ? 1.0 : ((time - at) / seconds).clamp(0.0, 1.0);
    return from + (to - from) * curve.transform(t);
  }

  @override
  bool operator ==(Object other) =>
      other is _Glide &&
      other.at == at &&
      other.from == from &&
      other.to == to &&
      other.seconds == seconds &&
      other.curve == curve;

  @override
  int get hashCode => Object.hash(at, from, to, seconds, curve);
}
