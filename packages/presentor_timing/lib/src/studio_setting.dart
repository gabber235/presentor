import "dart:convert";

import "package:collection/collection.dart";
import "package:presentor_timing/src/durations.dart";
import "package:presentor_timing/src/overrides.dart";
import "package:presentor_timing/src/script_key.dart";

/// What a key of a deck names: a stage, a beat, a mark of a beat, or a
/// knob.
///
/// Within one play a key names one thing only, so the key alone decides
/// what it is: a mark by its grammar (`beat@mark`, [ScriptKey.isMark]), a
/// stage or a beat by the play that reaches it, a knob by its name.
enum StudioKind {
  /// A stage, such as `Launch/liftoff`.
  stage,

  /// A beat, such as `Launch/liftoff/climb` or `Launch/fall/bounce#2/drop`.
  beat,

  /// A mark of a beat, such as `Launch/liftoff/climb@arrive`.
  mark,

  /// A knob, by its name, such as `shipTurn`.
  knob;

  /// Whether a key of this kind is a [ScriptKey], whose loops have rounds,
  /// rather than a name.
  bool get scripted => this != knob;

  /// Whether the cell under [entry] sets [key]: the same key, or for a
  /// [scripted] kind [key] without its rounds ([ScriptKey.covers]).
  bool covers(String entry, String key) =>
      scripted ? ScriptKey.covers(entry, key) : entry == key;

  /// Throws a [FormatException] saying why when [key] cannot be a key of
  /// this kind, for the setting called [setting].
  void check(String key, String setting) {
    if (!scripted) {
      if (key.trim().isNotEmpty) return;
      throw const FormatException("A knob needs a name");
    }
    if (!ScriptKey.isKey(key)) {
      throw FormatException(
        '"$key" is not a key: names joined by "/", each with an optional '
        '"#round", and an optional "@mark" at the end, such as '
        "Launch/liftoff/climb@arrive",
      );
    }
    if (ScriptKey.isMark(key) == (this == mark)) return;
    throw FormatException(
      this == mark
          ? '"$key" names no mark, so it has no $setting; a mark key ends in '
                "@name"
          : '"$key" names a mark, which has no $setting',
    );
  }

  /// The line of a report that says no play reaches [keys] for [setting],
  /// such as `no stage has the key Launch/lifoff for its hold`.
  String unreached(StudioSetting setting, List<String> keys) => switch (this) {
    knob => "no slide shown reads the knob ${keys.join(", ")}",
    _ => "no $name has the key ${keys.join(", ")} for its ${setting.name}",
  };
}

/// The kind of value a [StudioSetting] or a column of a studio table holds
/// ([StudioColumn]): what a deck plays with, how the studio file and JSON
/// store it, and how people write it.
enum StudioValue {
  /// A [Duration], stored as whole milliseconds and written as `6s`, `1.5s`
  /// or `1500ms`.
  duration,

  /// A [Duration] that may be negative, such as how far a clip starts
  /// before its key, stored as whole milliseconds and written as `120ms`,
  /// `1.5s` or `-0.2s`.
  offset,

  /// A gain in decibels, a finite [double], stored as a number and written
  /// as `-6dB`, `3dB` or `-6`.
  decibels,

  /// How many times as fast something plays, a [double] from [slowest] to
  /// [fastest], stored as a number and written as `1.5x` or `1.5`.
  factor,

  /// A JSON value, such as the number, text or switch of a knob, or the list
  /// or map of one with several parts, stored as its JSON text and written
  /// as JSON, or as plain text for a string. A list or map a deck plays with
  /// compares by what it holds ([held]).
  json,

  /// Text that is not empty, such as a key, an id or a hash, stored and
  /// written as it is.
  label,

  /// A switch, such as whether a clip is muted, stored as 0 or 1 and
  /// written as `yes` or `no`.
  flag,

  /// Any value the studio file stores, kept as it is stored: a cell whose
  /// kind depends on its row, such as the value of a setting, or a side of
  /// a conflict.
  raw;

  /// The least a [factor] holds.
  static const slowest = 0.1;

  /// The most a [factor] holds.
  static const fastest = 10.0;

  /// The type of a column of this kind in the studio file's schema, empty
  /// for one that holds any value.
  String get sqlType => switch (this) {
    duration || offset || flag => "INTEGER",
    decibels || factor => "REAL",
    json || label => "TEXT",
    raw => "",
  };

  /// Whether [value] is a value of this kind as a deck plays it.
  bool plays(Object value) => switch (this) {
    duration => value is Duration && !value.isNegative,
    offset => value is Duration,
    decibels => value is double && value.isFinite,
    factor => value is double && value >= slowest && value <= fastest,
    json => _isJson(value),
    label => value is String && value.isNotEmpty,
    flag => value is bool,
    raw => true,
  };

  /// [value] as an [Overrides] keeps it: a list or map as one that cannot
  /// change and is equal to another that holds the same.
  Object held(Object value) => this == json ? value.frozen : value;

  /// The value [text] gives, as a deck plays it.
  ///
  /// Throws a [FormatException] saying what is wrong when [text] does not
  /// read as a value of this kind.
  Object parse(String text) => switch (this) {
    duration => _milliseconds(text).ms,
    offset => _signedMilliseconds(text).ms,
    decibels => _decibels(text),
    factor => _factor(text),
    json => _json(text),
    label =>
      text.isEmpty ? throw const FormatException("Write some text") : text,
    flag => _flag(text),
    raw => _json(text),
  };

  /// [value], as a deck plays it, as people write it, such as `6000ms`:
  /// what [parse] reads back.
  String show(Object value) => switch (this) {
    duration || offset => "${(value as Duration).inMilliseconds}ms",
    decibels => "${_number(value as double)}dB",
    factor => "${_number(value as double)}x",
    json => jsonEncode(value),
    flag => value == true ? "yes" : "no",
    label || raw => "$value",
  };

  /// [value], as a deck plays it, as the studio file and JSON store it.
  Object store(Object value) => switch (this) {
    duration || offset => (value as Duration).inMilliseconds,
    decibels || factor => value as double,
    json => jsonEncode(value),
    flag => value == true ? 1 : 0,
    label || raw => value,
  };

  /// The value a deck plays for [stored], as the studio file or JSON holds
  /// it, or null when [stored] is no value of this kind.
  Object? load(Object? stored) => switch (this) {
    duration => stored is int && stored >= 0 ? stored.ms : null,
    offset => stored is int ? stored.ms : null,
    decibels => stored is num && stored.isFinite ? stored.toDouble() : null,
    factor =>
      stored is num && stored >= slowest && stored <= fastest
          ? stored.toDouble()
          : null,
    json => switch (stored) {
      final String text => _decoded(text),
      _ => null,
    },
    label => stored is String && stored.isNotEmpty ? stored : null,
    flag => switch (stored) {
      0 => false,
      1 => true,
      _ => null,
    },
    raw => stored,
  };

  static bool _flag(String text) => switch (text.trim().toLowerCase()) {
    "yes" || "true" || "on" => true,
    "no" || "false" || "off" => false,
    _ => throw FormatException('"$text" is no switch; write it as yes or no'),
  };

  static bool _isJson(Object? value) => switch (value) {
    final num number => number.isFinite,
    String() || bool() => true,
    final List<Object?> list => list.every(_isJsonOrNull),
    final Map<Object?, Object?> map =>
      map.keys.every((key) => key is String) && map.values.every(_isJsonOrNull),
    _ => false,
  };

  static bool _isJsonOrNull(Object? value) => value == null || _isJson(value);

  static Object? _decoded(String text) {
    try {
      final value = jsonDecode(text);
      return value == null ? null : (value as Object).frozen;
    } on FormatException {
      return null;
    }
  }

  static Object _json(String text) {
    final decoded = _decoded(text);
    return decoded ?? text;
  }

  static final _moment = RegExp(r"^(\d+(?:\.\d+)?)(ms|s)$");

  static double _milliseconds(String text) {
    final match = _moment.firstMatch(text.trim());
    if (match == null) {
      throw FormatException(
        '"$text" is not a duration; write it as 6s, 1.5s or 1500ms',
      );
    }
    final amount = double.parse(match[1]!);
    return (match[2] == "s" ? amount * 1000 : amount).roundToDouble();
  }

  static double _signedMilliseconds(String text) {
    final trimmed = text.trim();
    final negative = trimmed.startsWith("-");
    try {
      final amount = _milliseconds(trimmed.replaceFirst(RegExp("^[-+]"), ""));
      return negative ? -amount : amount;
    } on FormatException {
      throw FormatException(
        '"$text" is not a time; write it as 120ms, 1.5s or -0.2s',
      );
    }
  }

  static final _gain = RegExp(r"^([-+]?\d+(?:\.\d+)?)(?:[dD][bB])?$");

  static double _decibels(String text) {
    final match = _gain.firstMatch(text.trim());
    if (match == null) {
      throw FormatException('"$text" is no gain; write it as -6dB or 3dB');
    }
    return double.parse(match[1]!);
  }

  static final _times = RegExp(r"^(\d+(?:\.\d+)?)[xX×]?$");

  static double _factor(String text) {
    final match = _times.firstMatch(text.trim());
    final value = match == null ? null : double.parse(match[1]!);
    if (value != null && value >= slowest && value <= fastest) return value;
    throw FormatException(
      '"$text" is no speed; write it as 1.5x or 0.5x, from ${slowest}x to '
      "${_number(fastest)}x",
    );
  }

  static String _number(double value) =>
      value == value.roundToDouble() ? "${value.round()}" : "$value";
}

const _jsonEquality = DeepCollectionEquality();

extension on Object {
  /// This, with every list and map of JSON in it one that cannot change and
  /// compares by what it holds.
  Object get frozen => switch (this) {
    _JsonList() || _JsonMap() => this,
    final List<Object?> list => _JsonList([
      for (final item in list) item?.frozen,
    ]),
    final Map<Object?, Object?> map => _JsonMap({
      for (final MapEntry(:key, :value) in map.entries) "$key": value?.frozen,
    }),
    _ => this,
  };
}

final class _JsonList extends UnmodifiableListView<Object?> {
  _JsonList(super.source);

  @override
  bool operator ==(Object other) =>
      other is List<Object?> && _jsonEquality.equals(this, other);

  @override
  int get hashCode => _jsonEquality.hash(this);
}

final class _JsonMap extends UnmodifiableMapView<String, Object?> {
  _JsonMap(super.map);

  @override
  bool operator ==(Object other) =>
      other is Map<Object?, Object?> && _jsonEquality.equals(this, other);

  @override
  int get hashCode => _jsonEquality.hash(this);
}

/// One thing that can be set for a key in place of what the code gives:
/// a cell `(key, setting) -> value` of an [Overrides], and a row of a
/// talk's studio file.
///
/// Each setting is one member here: its [name], the [kind] of key it is
/// for and the [value] it holds. [Overrides] and its JSON, the studio
/// file, its git merge and text view, the `presentor studio` commands and
/// the reports of unreached cells take every setting from this list. So a
/// new setting of a kind that exists, such as the volume of a beat, is a
/// new member here and nowhere else, until the framework plays it: the code
/// that plays a value reads it with [Overrides.valueOf].
enum StudioSetting {
  /// How long a stage stays up when the deck plays by itself, from the
  /// press that started it to the next press.
  ///
  /// A stage whose motion takes longer than its hold stays up until the
  /// motion has come to rest. Live, the presenter still presses next when
  /// they like; autoplay and every play through press next at the hold. It
  /// is never read from a stage's rehearsal plan, which stays a budget.
  hold(StudioKind.stage, StudioValue.duration),

  /// How many times as fast as its code a stage plays, from its press until
  /// it comes to rest: everything that moves in it, with a beat or without,
  /// and the actors and loops next to it. At rest it plays on at its own
  /// pace. The lengths, waits and marks of its beats are set at the pace of
  /// the code, so they play that much shorter at a higher speed; the hold
  /// is not.
  speed(StudioKind.stage, StudioValue.factor),

  /// How long a beat lasts, in place of the length its code gives.
  length(StudioKind.beat, StudioValue.duration),

  /// How long a beat waits before it starts, from when its script reaches
  /// it, such as after the beat before it, in place of the wait its code
  /// gives. What comes after the beat moves along.
  wait(StudioKind.beat, StudioValue.duration),

  /// When a mark lies within its beat, from the beat's start, in place of
  /// its share of the beat's length. A beat with a mark moved plays its
  /// whole body on a bent clock that lands the mark at this time.
  at(StudioKind.mark, StudioValue.duration),

  /// The value of a knob in place of its fallback, such as a number.
  knob(StudioKind.knob, StudioValue.json);

  const StudioSetting(this.kind, this.value);

  /// The kind of key the setting is for.
  final StudioKind kind;

  /// The kind of value it holds.
  final StudioValue value;

  /// The setting of [name], or null for a name no setting has.
  static StudioSetting? named(String name) =>
      values.where((setting) => setting.name == name).firstOrNull;

  /// The cell of this setting for [key], such as
  /// `StudioSetting.hold.on("Launch/liftoff")`.
  StudioCell on(String key) => (key: key, setting: this);

  /// Throws a [FormatException] saying why when [key] cannot hold this
  /// setting: it is no key of its [kind] ([StudioKind.check]).
  void check(String key) => kind.check(key, name);
}

/// One cell of an [Overrides] and of the studio file's settings table: a
/// [key] and the [setting] it sets.
typedef StudioCell = ({String key, StudioSetting setting});
