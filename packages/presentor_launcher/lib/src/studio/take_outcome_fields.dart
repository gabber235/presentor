import "package:presentor/presentor.dart";
import "package:presentor/takes.dart";

/// What a deck says about an outcome, for the editor of a take.
extension TakeOutcomeFields on TakeOutcome {
  /// The extension of [deck] that knows this outcome, or null.
  TakeOutcomeEditor? editor(Deck deck) => deck.extensions
      .whereType<TakeOutcomeEditor>()
      .where((editor) => editor.describeOutcome(this) != null)
      .firstOrNull;

  /// The fields of the result an editor may change.
  List<StudioParameter<Object>> fields(Deck deck) {
    final declared =
        editor(deck)?.outcomeFields(this) ??
        deck.presenter.outcomeFields[operation] ??
        const [];
    if (declared.map((p) => p.name).toSet().length != declared.length) {
      return const [];
    }
    return declared.where((p) => result.containsKey(p.name)).toList();
  }
}
