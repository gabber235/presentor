import "package:presentor/presentor.dart";
import "package:presentor_timing/takes.dart";

/// Optional [PresentationExtension] support for reviewing a result in Studio.
abstract interface class TakeOutcomeEditor {
  /// A summary to display and search, or null for another extension's result.
  String? describeOutcome(TakeOutcome outcome);

  /// Editable fields of this result. All other fields stay as recorded.
  List<StudioParameter<Object>> outcomeFields(TakeOutcome outcome);

  /// Explains the effect of replacing [outcome] in [before] with the draft
  /// in [after]. The editor blocks the change when a problem is reported.
  OutcomeReview reviewOutcome(
    Deck deck,
    ResolvedOutcome outcome,
    ResolvedTake before,
    ResolvedTake after,
  );
}

/// The changes shown with a draft replay, or why it cannot be saved.
typedef OutcomeReview = ({String? problem, List<String> changes});
