import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";

/// The keys a play of a talk reaches, by kind, from the JSON of its
/// timeline (`presentor deck timeline --json`): what `presentor studio set`
/// may set.
class StudioKeys {
  /// Creates the keys of [stages], [beats] and [marks].
  const StudioKeys({
    required this.stages,
    required this.beats,
    required this.marks,
  });

  /// Reads the keys of a timeline's JSON.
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
    return StudioKeys(stages: stages, beats: beats, marks: marks);
  }

  /// Every stage key.
  final Set<String> stages;

  /// Every beat key, with the round of each loop.
  final Set<String> beats;

  /// Every mark key, with the round of each loop.
  final Set<String> marks;

  /// What [key] names: a stage, a beat or a mark. A key without the rounds
  /// of its loops names it in every round.
  ///
  /// Throws a [FormatException] naming the nearest keys when no stage,
  /// beat or mark has [key].
  StudioKind kindOf(String key) {
    for (final (kind, reached) in [
      (StudioKind.stage, stages),
      (StudioKind.beat, beats),
      (StudioKind.mark, marks),
    ]) {
      if (reached.any(
        (found) => found == key || ScriptKey.withoutRounds(found) == key,
      )) {
        return kind;
      }
    }
    throw FormatException(
      'No stage, beat or mark of the talk has the key "$key". Nearest: '
      "${nearest(key).join(", ")}",
    );
  }

  /// The [count] keys closest to [key] by edit distance, also without
  /// their rounds.
  List<String> nearest(String key, {int count = 5}) {
    final all = {
      for (final found in [...stages, ...beats, ...marks]) ...{
        found,
        ScriptKey.withoutRounds(found),
      },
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
