import "package:presentor/presentor.dart";
import "package:presentor/takes.dart";

/// What a deck says about an outcome, for the editor of a take.
extension TakeOutcomeFields on TakeOutcome {
  /// The extension of [deck] that knows this outcome, or null.
  TakeOutcomeEditor? editor(Deck deck) => deck.extensions
      .whereType<TakeOutcomeEditor>()
      .where((editor) => editor.describeOutcome(this) != null)
      .firstOrNull;

  /// What an editor may change of the result: the controls whose knobs are
  /// all in it, by the name of a field. None when two knobs have one name.
  List<StudioControl> controls(Deck deck) {
    final declared =
        editor(deck)?.outcomeFields(this) ??
        deck.presenter.outcomeFields[operation] ??
        const [];
    final knobs = {for (final control in declared) ...control.knobs};
    if (knobs.map((knob) => knob.name).toSet().length != knobs.length) {
      return const [];
    }
    return [
      for (final control in declared)
        if (control.knobs.every((knob) => result.containsKey(knob.name)))
          control,
    ];
  }
}
