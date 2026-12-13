import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A slide template that compares two things side by side in a
/// [ComparisonTable]: a header per thing in [left] and [right], and one row
/// per property in [rows].
///
/// The [title] enters first, then the card with the headers, then the rows,
/// following [reveal].
class ComparisonSlide extends Slide {
  /// Creates a comparison of [left] and [right], one row per entry of [rows] as (property, left value, right value).
  ComparisonSlide({
    required this.id,
    required this.title,
    required String left,
    required String right,
    required List<(String, String, String)> rows,
    this.reveal = Reveal.perClick,
  }) : comparison = Comparison(title, left: left, right: right, rows: rows);

  @override
  final String id;

  /// The heading of the slide.
  final String title;

  /// The table the slide shows, built from the headers and rows.
  final Comparison comparison;

  /// How the parts enter: together, one after another, or one per click.
  final Reveal reveal;

  @override
  String get label => title;

  @override
  String get heading => title;

  @override
  Widget build(BuildContext context) =>
      SlideFrame.titled(child: Center(child: ComparisonTable(comparison)));

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* reveal.play(ref, [
      (Entrance.frame, [comparison.card]),
      (Entrance.item, comparison.rowEntrances),
    ]);
  }
}
