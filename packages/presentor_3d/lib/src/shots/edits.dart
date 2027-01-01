part of "../shot.dart";

/// Says that what is saved has no number for [fields], each by its name on
/// screen.
@internal
FormatException unreadNumbers(List<String> fields) {
  final names = [
    if (fields.length > 1) fields.take(fields.length - 1).join(", "),
    ...fields.skip(fields.length - 1),
  ].join(" and ");
  return FormatException("Studio can't read the number for $names.");
}

/// What is different about one shot of a [ShotPath], and about the way to it,
/// from what the code says. It is told from the camera of that shot, so it
/// still means the same when the code moves the shot or what it is of.
@internal
@immutable
class LegEdit {
  /// Creates a change; without any it leaves the shot as it is.
  const LegEdit({
    this.start = 0,
    this.length = 0,
    this.aside = 0,
    this.up = 0,
    this.back = 0,
    this.turn = 0,
    this.tilt = 0,
    this.far = 1,
    this.lens = 0,
    this.lean = 0,
    this.unread = const {},
  });

  /// The change that makes [wanted] out of [code], at the times of [timed].
  factory LegEdit.between(Sight code, Sight wanted, {required LegEdit timed}) {
    final moved = (wanted.eye - code.eye).scaled(1 / code.distance);
    double short(double value, [int digits = 2]) =>
        double.parse(value.toStringAsFixed(digits)) + 0.0;
    return LegEdit(
      start: timed.start,
      length: timed.length,
      aside: short(moved.dot(code.right), 4),
      up: short(moved.dot(code.up), 4),
      back: short(moved.dot(code.back), 4),
      turn: short(wanted.turn - code.turn),
      tilt: short(wanted.tilt - code.tilt),
      far: short(wanted.distance / code.distance, 4),
      lens: short(wanted.lens - code.lens),
      lean: short(wanted.roll - code.roll),
      unread: timed.unread,
    );
  }

  /// Reads what [toJson] gave.
  factory LegEdit.fromJson(Map<Object?, Object?> saved) {
    final unreadable = [
      for (final MapEntry(key: name, value: field) in _fields.entries)
        if (saved[name] is! num?) field,
    ];
    if (unreadable.isNotEmpty) throw unreadNumbers(unreadable);
    double read(String name, double otherwise) =>
        (saved[name] as num?)?.toDouble() ?? otherwise;
    return LegEdit(
      start: read("start", 0),
      length: read("length", 0),
      aside: read("aside", 0),
      up: read("up", 0),
      back: read("back", 0),
      turn: read("turn", 0),
      tilt: read("tilt", 0),
      far: max(1e-3, read("far", 1)),
      lens: read("lens", 0),
      lean: read("lean", 0),
      unread: {
        for (final MapEntry(:key, :value) in saved.entries)
          if (!_fields.containsKey(key)) "$key": value,
      },
    );
  }

  /// What is saved of a change, with its name on screen.
  static const _fields = {
    "start": "Starts at",
    "length": "Lasts",
    "aside": "Right",
    "up": "Up",
    "back": "Back",
    "turn": "Turn",
    "tilt": "Tilt",
    "far": "Distance",
    "lens": "Lens",
    "lean": "Lean",
  };

  /// Seconds by which it leaves later.
  final double start;

  /// Seconds by which it takes longer.
  final double length;

  /// How far the camera hangs further to its right, for every step it is away
  /// from what it looks at.
  final double aside;

  /// How far it hangs higher in its picture, as [aside].
  final double up;

  /// How far it hangs further back, as [aside].
  final double back;

  /// Degrees it looks further around.
  final double turn;

  /// Degrees it looks from further aside.
  final double tilt;

  /// How many times as far what it looks at is.
  final double far;

  /// Degrees by which the lens is wider.
  final double lens;

  /// Degrees by which it leans over further to its right.
  final double lean;

  /// What else the file says of this shot, which this version of Presentor
  /// knows nothing of and keeps as it is.
  final Map<String, Object?> unread;

  /// Whether the picture of the shot stays as it is.
  bool get keepsPicture =>
      aside == 0 &&
      up == 0 &&
      back == 0 &&
      turn == 0 &&
      tilt == 0 &&
      far == 1 &&
      lens == 0 &&
      lean == 0;

  /// This change with other values.
  LegEdit copyWith({double? start, double? length}) => LegEdit(
    start: start ?? this.start,
    length: length ?? this.length,
    aside: aside,
    up: up,
    back: back,
    turn: turn,
    tilt: tilt,
    far: far,
    lens: lens,
    lean: lean,
    unread: unread,
  );

  /// Only what is different, by name.
  Map<String, Object?> toJson() => {
    ...unread,
    if (start != 0) "start": start,
    if (length != 0) "length": length,
    if (aside != 0) "aside": aside,
    if (up != 0) "up": up,
    if (back != 0) "back": back,
    if (turn != 0) "turn": turn,
    if (tilt != 0) "tilt": tilt,
    if (far != 1) "far": far,
    if (lens != 0) "lens": lens,
    if (lean != 0) "lean": lean,
  };

  @override
  bool operator ==(Object other) =>
      other is LegEdit && _same.equals(other.toJson(), toJson());

  @override
  int get hashCode => _same.hash(toJson());

  static const _same = DeepCollectionEquality();
}

/// What Studio changed of a [ShotPath]: for every shot by its id what is
/// different from the code. Give it to [ShotPath.edited].
@immutable
class PathEdits {
  /// Creates the changes [byId]; without any the path stays as it is.
  const PathEdits([@internal this.byId = const {}]);

  /// Reads what [toJson] gave. Throws a [FormatException] for anything else,
  /// which calls a shot by what [nameOf] gives for its id.
  @internal
  factory PathEdits.fromJson(
    Object saved, {
    String Function(String id)? nameOf,
  }) => switch (saved) {
    final Map<Object?, Object?> all => PathEdits({
      for (final MapEntry(:key, :value) in all.entries)
        "$key": switch (value) {
          final Map<Object?, Object?> one => LegEdit.fromJson(one),
          _ => throw FormatException(
            "Studio can't read the edits for shot "
            '"${nameOf?.call("$key") ?? key}".',
          ),
        },
    }),
    _ => throw const FormatException("Can't read the camera changes"),
  };

  /// The change of each shot that is changed, by its id.
  @internal
  final Map<String, LegEdit> byId;

  /// The change of the shot with [id].
  @internal
  LegEdit of(String id) => byId[id] ?? const LegEdit();

  /// The change of each shot, by its id.
  @internal
  Map<String, Object?> toJson() => {
    for (final MapEntry(:key, :value) in byId.entries) key: value.toJson(),
  };

  /// These changes with [edit] for the shot with [id].
  @internal
  PathEdits having(String id, LegEdit edit) => PathEdits({
    for (final MapEntry(:key, :value) in byId.entries)
      if (key != id) key: value,
    if (edit != const LegEdit()) id: edit,
  });

  @override
  bool operator ==(Object other) =>
      other is PathEdits && mapEquals(other.byId, byId);

  @override
  int get hashCode => Object.hashAllUnordered(
    byId.entries.map((it) => Object.hash(it.key, it.value)),
  );

  @override
  String toString() => "PathEdits(${byId.keys.join(", ")})";
}

/// A shot with what Studio changed of it.
class _EditedShot extends _MadeShot {
  const _EditedShot(this.shot, this.edit);

  final Shot shot;
  final LegEdit edit;

  @override
  Sight resolve(Size size, (Vector3, double)? Function(Solid solid) around) =>
      shot.resolve(size, around).edited(edit);

  @override
  bool operator ==(Object other) =>
      other is _EditedShot && other.shot == shot && other.edit == edit;

  @override
  int get hashCode => Object.hash(shot, edit);

  @override
  String toString() => "$shot, edited";
}

/// Changes of a [Sight], as someone behind the camera makes them.
@internal
extension SightEdits on Sight {
  static const _narrowest = 4.0;
  static const _widest = 120.0;

  /// This view with [edit].
  Sight edited(LegEdit edit) {
    if (edit.keepsPicture) return this;
    return Sight.from(
      eye +
          (right.scaled(edit.aside) +
                  up.scaled(edit.up) +
                  back.scaled(edit.back))
              .scaled(distance),
      far: distance * edit.far,
      turn: turn + edit.turn,
      tilt: (tilt + edit.tilt).clamp(0.0, 180.0),
      lens: (lens + edit.lens).clamp(_narrowest, _widest),
      roll: roll + edit.lean,
    );
  }

  /// This view from the same place, looking so that what was in its middle is
  /// [aside] and [down] from there, both as a share of the picture's height.
  Sight pannedBy(double aside, double down) {
    const square = Size.square(1);
    final wanted = Offset(aside, down);
    var by = wanted;
    var seen = _aheadAt(by);
    // A camera that looks down also turns its picture while it looks around,
    // which each round takes out for the most part.
    for (var round = 0; round < 4; round++) {
      final at = seen.project(middle, square);
      if (at == null) break;
      by += wanted - (at.$1 - square.center(Offset.zero));
      seen = _aheadAt(by);
    }
    return seen;
  }

  /// This view looking at what is [by] on the other side of its middle.
  Sight _aheadAt(Offset by) {
    final wide = height / distance;
    final way = back + right.scaled(by.dx * wide) - up.scaled(by.dy * wide);
    final to = way.normalized();
    final turned = atan2(to.x, to.z) / degrees2Radians;
    return Sight.from(
      eye,
      far: distance,
      turn: turned + ((turn - turned) / 360).round() * 360,
      tilt: acos(to.y.clamp(-1.0, 1.0)) / degrees2Radians,
      lens: lens,
      roll: roll,
    );
  }

  /// This view from [aside] and [down] further, both as a share of the
  /// picture's height, so that what was in its middle goes along with that.
  Sight movedBy(double aside, double down) =>
      shifted(right.scaled(-aside * height) + up.scaled(down * height));

  /// This view from the same place, looking [angle] further around, in
  /// radians and against the clock as seen on the page.
  Sight turnedBy(double angle) => Sight.from(
    eye,
    far: distance,
    turn: turn + angle / degrees2Radians,
    tilt: tilt,
    lens: lens,
    roll: roll,
  );

  /// This view from [turn] degrees further around its middle and [tilt]
  /// degrees further from straight above.
  Sight orbitedBy(double turn, double tilt) => Sight(
    middle: middle,
    turn: this.turn + turn,
    tilt: (this.tilt + tilt).clamp(0.0, 180.0),
    height: height,
    lens: lens,
    roll: roll,
  );

  /// This view from [factor] times as far.
  Sight fartherBy(double factor) => Sight(
    middle: middle,
    turn: turn,
    tilt: tilt,
    height: height * factor,
    lens: lens,
    roll: roll,
  );

  /// This view with the way from [from] to [to] added [times] over.
  Sight plusWay(Sight from, Sight to, double times) => _plus(to, from, times);
}
