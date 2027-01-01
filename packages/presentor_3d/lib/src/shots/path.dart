part of "../shot.dart";

/// On the way to a shot: when the camera leaves for it and how long it takes.
@immutable
class ShotLeg {
  /// Leaves for [to] at the second [start] and takes [length] seconds.
  const ShotLeg(
    this.start,
    this.length,
    this.to, {
    this.curve,
    this.name,
    this.id,
  });

  /// The second at which it starts.
  final double start;

  /// How many seconds it takes.
  final double length;

  /// Where it goes. A shot of a solid follows it there.
  final Shot to;

  /// How it goes there, or null for the curve of the path.
  final Curve? curve;

  /// What Studio calls the shot, or null to count them.
  final String? name;

  /// What Studio keeps the changes of this shot by. Every shot of a path that
  /// Studio can change needs one (`Space.pathKnob`), and no other shot of the
  /// path may have it. Leave it as it is when the shot gets another name, time
  /// or place in the list, and its changes stay with it. When no shot has it
  /// any more, the changes stay in the file, and Studio shows that they belong
  /// to none.
  final String? id;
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
/// final flight = ShotPath(const Shot.at(960, 540, height: 900), const [
///   ShotLeg(0, 6, Shot.at(500, 300, height: 200, tilt: 40), id: "door"),
///   ShotLeg(4, 5, Shot.at(1500, 700, height: 300, tilt: 70), id: "table"),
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
  ///
  /// Throws an [ArgumentError] when two of them have the same [ShotLeg.id].
  ShotPath(
    this.from,
    List<ShotLeg> legs, {
    this.curve = const FlowCurve(),
    this.leads = .16,
    this.leans = .075,
  }) : legs = List.unmodifiable(legs),
       _code = null {
    final names = this.names;
    final known = <String, String>{};
    for (final (at, id) in ids.indexed) {
      if (id == null) continue;
      final other = known[id];
      known[id] = names[at];
      if (other == null) continue;
      throw ArgumentError(
        'The shots "$other" and "${names[at]}" of one camera path both have '
        'the id "$id". Studio keeps its changes by it, so give each ShotLeg '
        "an id of its own.",
      );
    }
  }

  ShotPath._(this.from, List<ShotLeg> legs, ShotPath code)
    : legs = List.unmodifiable(legs),
      _code = code,
      curve = code.curve,
      leads = code.leads,
      leans = code.leans;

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

  /// The path this one was made from ([edited]), or null.
  final ShotPath? _code;

  /// This path with what Studio changed of it, the value of a knob that
  /// `Space.pathKnob` makes. A shot is changed by its [ShotLeg.id], and a
  /// change of one the path does not have changes nothing.
  ///
  /// Throws an [ArgumentError] when a leg has no [ShotLeg.id], also while
  /// nothing is changed.
  ///
  /// ```dart
  /// flight.edited(signals.read(camera)).at(signals.read(seconds))
  /// ```
  ShotPath edited(PathEdits edits) {
    checkIds();
    if (edits.byId.isEmpty) return this;
    var before = double.negativeInfinity;
    return ShotPath._(_with(from, edits.of(startId)), [
      for (final (at, leg) in legs.indexed)
        () {
          final edit = edits.of(leg.id!);
          before = max(
            before,
            edit.start == 0
                ? leg.start
                : min(leg.start + edit.start, _limitOf(at, edits)),
          );
          return ShotLeg(
            before,
            edit.length == 0
                ? leg.length
                : max(shortest, leg.length + edit.length),
            _with(leg.to, edit),
            curve: leg.curve,
            name: leg.name,
            id: leg.id,
          );
        }(),
    ], this);
  }

  /// When the leg [at] leaves at the latest: with the next one that [edits]
  /// leave where the code has it, which should not have to make way.
  double _limitOf(int at, PathEdits edits) {
    for (var next = at + 1; next < legs.length; next++) {
      if (edits.of(legs[next].id!).start == 0) return legs[next].start;
    }
    return double.infinity;
  }

  /// The ids in [edits] that no shot of this path has: what was changed of
  /// shots that the code has no longer.
  @internal
  List<String> lostIn(PathEdits edits) {
    final known = ids.toSet();
    return [
      for (final id in edits.byId.keys)
        if (!known.contains(id)) id,
    ];
  }

  static Shot _with(Shot shot, LegEdit edit) =>
      edit.keepsPicture ? shot : _EditedShot(shot, edit);

  /// The id of the shot a path starts with.
  @internal
  static const startId = "start";

  /// The least seconds a way takes.
  @internal
  static const shortest = .2;

  /// The ids of all shots, from the one it starts with, with null for a shot
  /// that has none.
  @internal
  List<String?> get ids => [startId, for (final leg in legs) leg.id];

  /// Whether it goes along the same shots as [other], by their ids, so that it
  /// is the same path at another moment.
  @internal
  bool hasShotsOf(ShotPath other) => listEquals(ids, other.ids);

  /// Throws an [ArgumentError] when a leg has no [ShotLeg.id], which a path
  /// that Studio can change needs.
  @internal
  void checkIds() {
    final at = legs.indexWhere((leg) => leg.id == null);
    if (at < 0) return;
    throw ArgumentError(
      'The shot "${names[at + 1]}" of a camera path has no id. Studio keeps '
      "its changes by it, so give every ShotLeg of this path one, such as id: "
      '"${(legs[at].name ?? "door").toLowerCase().split(" ").first}", and '
      "leave it as it is from then on.",
    );
  }

  /// The names of all shots, from the one it starts with.
  @internal
  List<String> get names => [
    "Opening shot",
    for (final (at, leg) in legs.indexed) leg.name ?? "Shot ${at + 1}",
  ];

  /// This path as the code has it.
  @internal
  ShotPath get code => _code ?? this;

  /// All its shots, from the one it starts with.
  @internal
  List<Shot> get shots => [from, for (final leg in legs) leg.to];

  /// How much each of [shots] is in the picture at the second [seconds]. All
  /// together they are 1.
  @internal
  List<double> sharesAt(double seconds) {
    final gone = [
      1.0,
      for (final leg in legs)
        (leg.curve ?? curve).transform(
          ((seconds - leg.start) / leg.length).clamp(0.0, 1.0),
        ),
      0.0,
    ];
    return [for (var at = 0; at <= legs.length; at++) gone[at] - gone[at + 1]];
  }

  /// Where on the path the camera itself is at the second [seconds].
  @internal
  Shot placeAt(double seconds) => _PathPlace(this, seconds);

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
  PathMoment get moment => PathMoment._(path, seconds, (shot) => shot);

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

/// A place on a path, without the lead, the lean and the sway of a camera that
/// is carried along it.
class _PathPlace extends _MadeShot {
  const _PathPlace(this.path, this.seconds);

  final ShotPath path;
  final double seconds;

  @override
  Sight resolve(Size size, (Vector3, double)? Function(Solid solid) around) =>
      path._sightAt(seconds, (shot) => shot.resolve(size, around));
}

/// A moment of a [ShotPath] as the camera of a space is at it.
@internal
class PathMoment {
  const PathMoment._(this.path, this.seconds, this.seen);

  /// The path.
  final ShotPath path;

  /// The second it is at.
  final double seconds;

  /// A shot of the path as the space has it, whose own place may be another
  /// than that of the path.
  final Shot Function(Shot shot) seen;

  PathMoment _seen(Shot Function(Shot shot) further) =>
      PathMoment._(path, seconds, (shot) => further(seen(shot)));

  /// Which of the shots there is most of in the picture.
  int get nearest {
    final shares = path.sharesAt(seconds);
    var most = 0;
    for (var at = 1; at < shares.length; at++) {
      if (shares[at] >= shares[most]) most = at;
    }
    return most;
  }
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
