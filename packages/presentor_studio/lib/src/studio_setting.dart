import "package:presentor_timing/presentor_timing.dart";

/// What a key of a play names: a stage, a beat, or a mark of a beat.
///
/// Within one play a key names one thing only, so the key alone decides
/// what it is: a mark by its grammar (`beat@mark`, [ScriptKey.isMark]), a
/// stage or a beat by the play that reaches it.
enum StudioKind {
  /// A stage, such as `Launch/liftoff`.
  stage,

  /// A beat, such as `Launch/liftoff/climb` or `Launch/fall/bounce#2/drop`.
  beat,

  /// A mark of a beat, such as `Launch/liftoff/climb@arrive`.
  mark,
}

/// The kind of value a [StudioSetting] holds, how the studio file stores
/// it and how people write it.
enum StudioValue {
  /// A duration, stored as whole milliseconds and written as `6s`, `1.5s`
  /// or `1500ms`.
  duration;

  /// The value [text] gives, as the studio file stores it.
  ///
  /// Throws a [FormatException] saying what is wrong when [text] does not
  /// read as a value of this kind.
  Object parse(String text) => switch (this) {
    duration => _milliseconds(text),
  };

  /// [stored], a value as the studio file holds it, as people write it,
  /// such as `6000ms`; what `parse` reads back.
  String show(Object? stored) => switch (this) {
    duration => "${stored}ms",
  };

  /// Whether [stored] is a value of this kind as the studio file holds it.
  bool holds(Object? stored) => switch (this) {
    duration => stored is int && stored >= 0,
  };

  static final _moment = RegExp(r"^(\d+(?:\.\d+)?)(ms|s)$");

  static int _milliseconds(String text) {
    final match = _moment.firstMatch(text.trim());
    if (match == null) {
      throw FormatException(
        '"$text" is not a duration; write it as 6s, 1.5s or 1500ms',
      );
    }
    final amount = double.parse(match[1]!);
    return (match[2] == "s" ? amount * 1000 : amount).round();
  }
}

/// One thing the studio sets for a key, in place of what the code gives:
/// a row `(key, setting) -> value` of the studio file's one settings table.
///
/// Each setting is one definition here: its [name] in the file, the
/// [kind] of key it is for, its [value], and how it joins the [Overrides]
/// the deck plays with. The command line, the merge driver, the text view
/// for git and the apps read the settings from this list, so a new setting
/// (such as a sound, a volume or a nudge) is a new member here and nowhere
/// else.
enum StudioSetting {
  /// How long a stage stays up when the deck plays by itself, from the
  /// press that started it to the next ([Overrides.holds]).
  hold(StudioKind.stage, StudioValue.duration, _holds),

  /// How long a beat lasts ([Overrides.beats]).
  length(StudioKind.beat, StudioValue.duration, _beats),

  /// When a mark lies within its beat, from the beat's start
  /// ([Overrides.marks]).
  at(StudioKind.mark, StudioValue.duration, _marks);

  const StudioSetting(this.kind, this.value, this._overrides);

  /// The kind of key the setting is for.
  final StudioKind kind;

  /// The kind of value it holds.
  final StudioValue value;

  final Overrides Function(Map<String, Object> values) _overrides;

  /// The setting of [name], or null for a name no setting has.
  static StudioSetting? named(String name) =>
      values.where((setting) => setting.name == name).firstOrNull;

  /// The setting a value given for a key of [kind] sets: what
  /// `presentor studio set <talk> <key> <value>` writes.
  static StudioSetting of(StudioKind kind) =>
      values.firstWhere((setting) => setting.kind == kind);

  /// Throws a [FormatException] saying why when [key] cannot hold this
  /// setting: it is no key ([ScriptKey.isKey]), or a mark key for a setting
  /// of a stage or beat, or the other way around.
  void check(String key) {
    if (!ScriptKey.isKey(key)) {
      throw FormatException(
        '"$key" is not a key: names joined by "/", each with an optional '
        '"#round", and an optional "@mark" at the end, such as '
        "BaseComparisonSlide/decimaal",
      );
    }
    if (ScriptKey.isMark(key) == (kind == StudioKind.mark)) return;
    throw FormatException(
      kind == StudioKind.mark
          ? '"$key" names no mark, so it has no $name; a mark key ends in '
                "@name"
          : '"$key" names a mark, which has no $name',
    );
  }

  static Overrides _holds(Map<String, Object> values) =>
      Overrides(holds: _durations(values));

  static Overrides _beats(Map<String, Object> values) =>
      Overrides(beats: _durations(values));

  static Overrides _marks(Map<String, Object> values) =>
      Overrides(marks: _durations(values));

  static Map<String, Duration> _durations(Map<String, Object> values) => {
    for (final MapEntry(:key, :value) in values.entries) key: (value as int).ms,
  };

  /// The overrides of [settings], each value by its key and setting: what
  /// a deck plays with over its own overrides. Values that are not of their
  /// setting's kind are left out.
  static Overrides overridesOf(Map<StudioCell, Object> settings) {
    var overrides = Overrides.none;
    for (final setting in values) {
      final mine = {
        for (final MapEntry(key: cell, :value) in settings.entries)
          if (cell.setting == setting && setting.value.holds(value))
            cell.key: value,
      };
      if (mine.isEmpty) continue;
      overrides = overrides.merge(setting._overrides(mine));
    }
    return overrides;
  }

  /// [settings] as JSON: per key, each setting's name with its value as
  /// the file holds it. What a build carries into an app or a web page that
  /// cannot read the file ([settingsFromJson]).
  static Map<String, Map<String, Object>> settingsToJson(
    Map<StudioCell, Object> settings,
  ) {
    final json = <String, Map<String, Object>>{};
    for (final MapEntry(key: cell, :value) in settings.entries) {
      (json[cell.key] ??= {})[cell.setting.name] = value;
    }
    return json;
  }

  /// The settings [settingsToJson] wrote, leaving out settings this
  /// Presentor does not know.
  static Map<StudioCell, Object> settingsFromJson(Map<String, Object?> json) =>
      {
        for (final MapEntry(:key, value: settings) in json.entries)
          if (settings is Map)
            for (final MapEntry(key: name, :value) in settings.entries)
              if ((named(name as String), value) case (
                final setting?,
                final Object value,
              ))
                (key: key, setting: setting): value,
      };
}

/// One cell of the studio file's settings table: a [key] and the
/// [setting] it sets.
typedef StudioCell = ({String key, StudioSetting setting});
