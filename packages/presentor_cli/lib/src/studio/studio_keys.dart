import "package:presentor_timing/presentor_timing.dart";

/// The keys a play of a talk reaches, by kind, from the JSON of its
/// timeline (`presentor deck timeline --json`): what `presentor studio set`
/// may set.
class StudioKeys {
  /// Creates the keys of each kind; a kind missing has none.
  const StudioKeys(this.byKind);

  /// Reads the keys of a timeline's JSON: its stages, beats and marks.
  factory StudioKeys.fromTimeline(Map<String, Object?> json) {
    final stages = <String>{};
    final beats = <String>{};
    final marks = <String>{};
    for (final slide in (json["slides"]! as List).cast<Map>()) {
      for (final stage in (slide["stages"]! as List).cast<Map>()) {
        if (stage["key"] case final String key) stages.add(key);
        for (final beat in (stage["beats"]! as List).cast<Map>()) {
          beats.add(beat["key"] as String);
          for (final mark in (beat["marks"]! as List).cast<Map>()) {
            marks.add(mark["key"] as String);
          }
        }
      }
    }
    return StudioKeys({
      StudioKind.stage: stages,
      StudioKind.beat: beats,
      StudioKind.mark: marks,
    });
  }

  /// Every key of each kind, with the round of each loop.
  final Map<StudioKind, Set<String>> byKind;

  /// Whether [key] names something of [kind]; a key without the rounds of
  /// its loops names it in every round.
  bool reaches(StudioKind kind, String key) => (byKind[kind] ?? const {}).any(
    (found) => found == key || ScriptKey.withoutRounds(found) == key,
  );

  /// What [key] names, or null when nothing has it.
  StudioKind? kindOf(String key) => [
    for (final kind in StudioKind.values)
      if (reaches(kind, key)) kind,
  ].firstOrNull;

  /// Throws a [FormatException] saying why when [setting] cannot be set
  /// for [key]: no play reaches [key] (naming the nearest keys), or it
  /// names another kind, whose settings it names.
  void check(String key, StudioSetting setting) {
    if (reaches(setting.kind, key)) return;
    if (setting == StudioSetting.knob) {
      throw FormatException(
        'The studio file has no value for "$key" yet. Change that setting in '
        "Studio first",
      );
    }
    if (kindOf(key) case final kind?) {
      final settings = [
        for (final other in StudioSetting.values)
          if (other.kind == kind) other.name,
      ];
      throw FormatException(
        '"$key" is a ${kind.name}, which has no ${setting.name}; a '
        "${kind.name} takes ${settings.join(" or ")}",
      );
    }
    final near = nearest(key);
    throw FormatException(
      'No ${setting.kind.name} of the talk has the key "$key". '
      "${near.isEmpty ? "presentor studio show lists every key." : "Nearest: ${near.join(", ")}"}",
    );
  }

  /// The [count] keys closest to [key] by edit distance, also without
  /// their rounds.
  List<String> nearest(String key, {int count = 5}) {
    final all = {
      for (final keys in byKind.values)
        for (final found in keys) ...{found, ScriptKey.withoutRounds(found)},
    }.toList()..sort();
    final distance = {for (final found in all) found: _distance(key, found)};
    all.sort((a, b) => distance[a]!.compareTo(distance[b]!));
    return all.take(count).toList();
  }

  static int _distance(String a, String b) {
    var previous = List<int>.generate(b.length + 1, (index) => index);
    for (var i = 1; i <= a.length; i++) {
      final current = [i, ...List.filled(b.length, 0)];
      for (var j = 1; j <= b.length; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        current[j] = [
          previous[j] + 1,
          current[j - 1] + 1,
          previous[j - 1] + cost,
        ].reduce((x, y) => x < y ? x : y);
      }
      previous = current;
    }
    return previous[b.length];
  }
}
