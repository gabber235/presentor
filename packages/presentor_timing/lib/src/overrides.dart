import "package:collection/collection.dart";
import "package:meta/meta.dart";
import "package:presentor_timing/src/script_key.dart";
import "package:presentor_timing/src/studio_setting.dart";

/// Values from outside the code that a deck plays with in place of the
/// values its code gives: one map of cells, `(key, setting) -> value`
/// ([StudioCell]), such as the hold of a stage, the length of a beat, the
/// time of a mark or the value of a knob ([StudioSetting]).
///
/// Every stage, beat and mark of a beat has a key that names it from its
/// slide down, such as `Launch/liftoff/climb@arrive` ([ScriptKey]); a knob
/// has its name. A cell missing here keeps the value of its code, so empty
/// overrides, [none], play the deck as written.
///
/// A beat or mark in a named loop has a key per round, such as
/// `Launch/fall/bounce#2/drop`. A cell under the key without its rounds,
/// `Launch/fall/bounce/drop`, sets it in every round, also of a loop
/// without an end; a cell under the key of one round wins over it
/// ([valueOf]).
///
/// ```dart
/// final overrides = Overrides({
///   StudioSetting.knob.on("shipTurn"): 0.8,
///   StudioSetting.length.on("Launch/liftoff/climb"): 1400.ms,
///   StudioSetting.at.on("Launch/liftoff/climb@arrive"): 500.ms,
///   StudioSetting.hold.on("Launch/liftoff"): 6.seconds,
/// });
/// ```
///
/// It is one immutable value that the framework's `Deck`, `Presentation`,
/// `SlideAtStage` and `Playthrough` take and hand to the signals the deck
/// plays on, compared by value. It is pure Dart, so the studio file, the
/// command line and a build's define ([toJson]) carry it too. The
/// framework's `unreachedIn` finds the cells no play of the deck reaches,
/// such as a misspelled key.
@immutable
class Overrides {
  /// Creates the overrides of [cells], keeping an unmodifiable copy.
  ///
  /// Throws an [ArgumentError] for a value that is not of its setting's
  /// kind ([StudioValue.plays]), such as milliseconds for a hold.
  Overrides(Map<StudioCell, Object> cells)
    : cells = Map.unmodifiable({
        for (final MapEntry(:key, :value) in cells.entries)
          key: key.setting.value.held(value),
      }) {
    for (final MapEntry(key: (:key, :setting), :value) in cells.entries) {
      if (setting.value.plays(value)) continue;
      throw ArgumentError.value(
        value,
        "${setting.name} of $key",
        "Not a ${setting.value.name} value",
      );
    }
  }

  const Overrides._() : cells = const {};

  /// The overrides of [json], as [toJson] writes it: per key, each
  /// setting's name with its value as the studio file stores it. Settings
  /// this Presentor does not know, and values not of their setting's kind,
  /// are left out.
  factory Overrides.fromJson(Map<String, Object?> json) => Overrides({
    for (final MapEntry(:key, value: settings) in json.entries)
      if (settings is Map)
        for (final MapEntry(key: name, :value) in settings.entries)
          if (StudioSetting.named("$name") case final setting?)
            if (setting.value.load(value) case final Object loaded)
              setting.on(key): loaded,
  });

  /// The overrides that change nothing: everything keeps the value of its
  /// code.
  static const none = Overrides._();

  /// Every value, by its cell.
  final Map<StudioCell, Object> cells;

  /// Whether these overrides change nothing.
  bool get isEmpty => cells.isEmpty;

  /// The value of [setting] for [key], or null to keep the value of its
  /// code: the cell of [key] itself, or else, for a key of a loop's round,
  /// the cell of [key] without its rounds ([ScriptKey.withoutRounds]).
  T? valueOf<T extends Object>(StudioSetting setting, String key) {
    final exact = cells[setting.on(key)];
    if (exact != null || !setting.kind.scripted) return exact as T?;
    final anyRound = ScriptKey.withoutRounds(key);
    return anyRound == key ? null : cells[setting.on(anyRound)] as T?;
  }

  /// These overrides with every cell of [other] added, the cells of
  /// [other] winning where both have one.
  Overrides merge(Overrides other) {
    if (other.isEmpty) return this;
    if (isEmpty) return other;
    return Overrides({...cells, ...other.cells});
  }

  /// These overrides without the cells of [setting], which then keep the
  /// value of their code.
  Overrides without(StudioSetting setting) {
    if (cells.keys.every((cell) => cell.setting != setting)) return this;
    return Overrides({
      for (final MapEntry(:key, :value) in cells.entries)
        if (key.setting != setting) key: value,
    });
  }

  /// These overrides with the cells of [setting] that [other] has in place
  /// of their own.
  Overrides replacing(StudioSetting setting, Overrides other) => Overrides({
    ...without(setting).cells,
    for (final MapEntry(:key, :value) in other.cells.entries)
      if (key.setting == setting) key: value,
  });

  /// These overrides as JSON: per key, each setting's name with its value
  /// as the studio file stores it ([StudioValue.store]). What a build
  /// carries into an app or a web page that cannot read the studio file
  /// ([Overrides.fromJson]).
  Map<String, Map<String, Object>> toJson() {
    final json = <String, Map<String, Object>>{};
    for (final MapEntry(key: (:key, :setting), :value) in cells.entries) {
      (json[key] ??= {})[setting.name] = setting.value.store(value);
    }
    return json;
  }

  static const _equality = MapEquality<StudioCell, Object>();

  @override
  bool operator ==(Object other) =>
      other is Overrides && _equality.equals(other.cells, cells);

  @override
  int get hashCode => _equality.hash(cells);

  @override
  String toString() =>
      "Overrides(${[for (final MapEntry(key: (:key, :setting), :value) in cells.entries) "$key ${setting.name}: ${setting.value.show(value)}"].join(", ")})";
}

/// The cells of an [Overrides] that no play of its deck reaches, from the
/// framework's `unreachedIn`.
@immutable
class UnreachedKeys {
  /// Creates the report of the unreached [cells].
  const UnreachedKeys([this.cells = const []]);

  /// The cells no play reaches, such as a hold of a misspelled stage key.
  final List<StudioCell> cells;

  /// Whether every cell was reached.
  bool get isEmpty => cells.isEmpty;

  /// The keys of the unreached cells of [setting].
  List<String> keysOf(StudioSetting setting) => [
    for (final cell in cells)
      if (cell.setting == setting) cell.key,
  ];

  /// The unreached cells as lines for a report, one per setting that has
  /// any, such as `no stage has the key Launch/lifoff for its hold`.
  List<String> describe() => [
    for (final setting in StudioSetting.values)
      if (keysOf(setting) case final keys when keys.isNotEmpty)
        setting.kind.unreached(setting, keys),
  ];

  /// The unreached keys by the name of their setting, for each setting
  /// that has any.
  Map<String, List<String>> toJson() => {
    for (final setting in StudioSetting.values)
      if (keysOf(setting) case final keys when keys.isNotEmpty)
        setting.name: keys,
  };
}
