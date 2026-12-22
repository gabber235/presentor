import "package:presentor/presentor.dart";

/// What the framework adds to [Overrides]: which of its cells a play of a
/// deck never reaches.
extension OverridesReach on Overrides {
  /// The cells of these overrides that [play], a play of the deck with
  /// them, never reaches: a hold of no stage, a length of no beat, a time
  /// of no mark, such as a key misspelled or left behind by a rename.
  ///
  /// Knobs are read by what the slides draw, not by the play, so they are
  /// checked only against [knobsRead], the names of the knobs the slides
  /// shown read, when it is given.
  UnreachedKeys unreachedIn(Playthrough play, {Set<String>? knobsRead}) {
    final reached = <StudioKind, Set<String>?>{StudioKind.knob: knobsRead};
    if (cells.keys.any((cell) => cell.setting.kind.scripted)) {
      final stages = reached[StudioKind.stage] = {};
      final beats = reached[StudioKind.beat] = {};
      final marks = reached[StudioKind.mark] = {};
      for (var chapter = 0; chapter < play.slides.length; chapter++) {
        for (final step in play.expectedSteps(chapter)) {
          if (step.key case final key?) stages.add(key);
          for (final beat in step.beats) {
            beats.add(beat.key);
            marks.addAll(beat.marks.keys);
          }
        }
      }
    }
    return UnreachedKeys([
      for (final cell in cells.keys)
        if (reached[cell.setting.kind] case final keys?)
          if (!keys.any((key) => cell.setting.kind.covers(cell.key, key))) cell,
    ]);
  }
}
