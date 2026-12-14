import "package:presentor/presentor.dart";

/// What the framework adds to [Overrides]: which of its entries a play of a
/// deck never reaches.
extension OverridesReach on Overrides {
  /// The entries of these overrides that [play], a play of the deck with
  /// them, never reaches: a hold of no stage, a length of no beat, a time
  /// of no mark, such as a key misspelled or left behind by a rename.
  ///
  /// Knobs are read by what the slides draw, not by the play, so they are
  /// checked only against [knobsRead], the names of the knobs the slides
  /// shown read, when it is given.
  UnreachedKeys unreachedIn(Playthrough play, {Set<String>? knobsRead}) {
    final stages = <String>{};
    final beatKeys = <String>{};
    final markKeys = <String>{};
    final times = beats.isNotEmpty || marks.isNotEmpty || holds.isNotEmpty;
    for (var chapter = 0; times && chapter < play.slides.length; chapter++) {
      for (final step in play.steps(chapter)) {
        if (step.key case final key?) stages.add(key);
        for (final beat in step.beats) {
          beatKeys.add(beat.key);
          markKeys.addAll(beat.marks.keys);
        }
      }
    }
    List<String> missing(Map<String, Object?> entries, Set<String> reached) => [
      for (final entry in entries.keys)
        if (!reached.any((key) => ScriptKey.covers(entry, key))) entry,
    ];
    return UnreachedKeys(
      knobs: [
        if (knobsRead != null)
          for (final knob in knobs.keys)
            if (!knobsRead.contains(knob)) knob,
      ],
      beats: missing(beats, beatKeys),
      marks: missing(marks, markKeys),
      holds: missing(holds, stages),
    );
  }
}
