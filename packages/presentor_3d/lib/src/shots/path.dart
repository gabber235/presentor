part of "../shot.dart";

/// On the way to a shot: when the camera leaves for it and how long it takes.
@immutable
class ShotLeg {
  /// Leaves for [to] at the second [start] and takes [length] seconds.
  const ShotLeg(this.start, this.length, this.to, {this.curve});

  /// The second at which it starts.
  final double start;

  /// How many seconds it takes.
  final double length;

  /// Where it goes. A shot of a solid follows it there.
  final Shot to;

  /// How it goes there, or null for the curve of the path.
  final Curve? curve;
}

/// One take: a camera that goes through several shots without ever stopping
/// between them.
///
/// Every leg adds its own part of the way to all before it, so the next one
/// can start long before the last one has arrived. The camera then passes the
/// shot between them in an arc, and comes to rest only where no other leg has
/// started. It looks a little ahead of where it is, and leans into a turn as
/// someone who carries it does.
///
/// ```dart
/// const flight = ShotPath(Shot.at(960, 540, height: 900), [
///   ShotLeg(0, 6, Shot.at(500, 300, height: 200, tilt: 40)),
///   ShotLeg(4, 5, Shot.at(1500, 700, height: 300, tilt: 70)),
/// ]);
///
/// final room = Space(
///   "room",
///   follows: Signal.derived(
///     (signals) => flight.at(signals.read(seconds)),
///     initialValue: flight.from,
///   ),
/// );
/// ```
@immutable
class ShotPath {
  /// Creates a path that starts at [from] and takes [legs] in the order in
  /// which they start.
  const ShotPath(
    this.from,
    this.legs, {
    this.curve = const FlowCurve(),
    this.leads = .16,
    this.leans = .075,
  });

  /// Where the camera is before the first leg.
  final Shot from;

  /// The ways it goes, in the order in which they start.
  final List<ShotLeg> legs;

  /// How a leg goes that names no curve. One without any speed at its ends
  /// keeps the whole path free of jolts.
  final Curve curve;

  /// Seconds by which the look is ahead of the camera itself.
  final double leads;

  /// Degrees of lean for every degree the camera turns in a second.
  final double leans;

  /// What the camera shows at the second [seconds]. Once it has been [held]
  /// for some seconds it also sways a little, as a camera in a hand does, and
  /// goes on doing so where the path waits.
  Shot at(double seconds, {double held = 0}) => _PathShot(this, seconds, held);

  static const _feels = .5;

  Sight _sightAt(double seconds, Sight Function(Shot shot) resolve) {
    var sight = resolve(from);
    var before = sight;
    for (final leg in legs) {
      if (seconds <= leg.start) break;
      final next = resolve(leg.to);
      sight = sight._plus(
        next,
        before,
        (leg.curve ?? curve).transform(
          ((seconds - leg.start) / leg.length).clamp(0.0, 1.0),
        ),
      );
      before = next;
    }
    return sight;
  }
}

class _PathShot extends _MadeShot {
  const _PathShot(this.path, this.seconds, this.held);

  final ShotPath path;
  final double seconds;
  final double held;

  @override
  Sight resolve(Size size, (Vector3, double)? Function(Solid solid) around) {
    Sight at(double seconds) =>
        path._sightAt(seconds, (shot) => shot.resolve(size, around));
    final body = at(seconds)._held(held, path.curve);
    final look = at(seconds + path.leads)._held(held, path.curve);
    const feels = ShotPath._feels;
    final turning =
        (at(seconds + feels).turn - at(seconds - feels).turn) / (2 * feels);
    return Sight.from(
      body.eye,
      far: body.distance,
      turn: look.turn,
      tilt: look.tilt,
      lens: look.lens,
      roll: look.roll - turning * path.leans,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _PathShot &&
      identical(other.path, path) &&
      other.seconds == seconds &&
      other.held == held;

  @override
  int get hashCode => Object.hash(path, seconds, held);

  @override
  String toString() => "second $seconds of a path";
}

extension on Sight {
  /// This view with the part [share] of the way from [from] to [to] added.
  Sight _plus(Sight to, Sight from, double share) {
    double more(double Function(Sight sight) of) =>
        of(this) + (of(to) - of(from)) * share;
    final lens = more((it) => it.lens);
    return Sight(
      middle: middle + (to.middle - from.middle).scaled(share),
      turn: more((it) => it.turn),
      tilt: more((it) => it.tilt),
      height: Sight.heightAt(exp(more((it) => log(it.distance))), lens),
      lens: lens,
      roll: more((it) => it.roll),
    );
  }

  /// Seconds until a hand sways as much as it ever does.
  static const _gathers = 6.0;

  /// This view after a hand has held the camera for [seconds].
  Sight _held(double seconds, Curve curve) {
    final much = curve.transform((seconds / _gathers).clamp(0.0, 1.0));
    if (much == 0) return this;
    double wave(double often, double from) =>
        .62 * sin(seconds * often + from) +
        .38 * sin(seconds * often * .57 + from * 2.3);
    return Sight(
      middle:
          middle +
          Vector3(
            -wave(.43, .4),
            wave(.51, 4),
            wave(.37, 2.1),
          ).scaled(.007 * distance * much),
      turn: turn - .42 * much * wave(.47, 2.9),
      tilt: tilt + .26 * much * wave(.39, .9),
      height: height * exp(.010 * much * wave(.33, 1.2)),
      lens: lens,
      roll: roll + .22 * much * wave(.41, 5.1),
    );
  }
}
