import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Two things side by side, one row per property: a card with a header per
/// thing (each in its own shape colour) and a label before each row, such
/// as MAC against IP or IPv4 against IPv6.
///
/// The card and every row arrive on their own, so a script can bring the
/// rows in with what the presenter says ([enter]). Show it with
/// [ComparisonTable], or as a whole slide with [ComparisonSlide].
class Comparison {
  /// Creates a comparison called [name] of [left] and [right], one row per entry of [rows].
  Comparison(
    String name, {
    required this.left,
    required this.right,
    required this.rows,
  }) : card = TransitionProperties.hidden(debugLabel: "$name card"),
       rowEntrances = TransitionProperties.hiddenList(
         rows.length,
         label: "$name row",
       );

  /// The header of the left column.
  final String left;

  /// The header of the right column.
  final String right;

  /// Every row: its label, the left value and the right value.
  final List<(String, String, String)> rows;

  /// The card with the headers.
  final TransitionProperties card;

  /// One entrance per row of [rows].
  final List<TransitionProperties> rowEntrances;

  /// The card lands, then each row rises in [apart] after the one before.
  ArrivingScript enter({Duration apart = const Duration(milliseconds: 1400)}) =>
      [
        [card].enter(Entrance.frame),
        for (final row in rowEntrances)
          [row].enter(Entrance.item).arrivesAfter(apart),
      ].inTurn();
}

/// A [Comparison] as a card of [width], as high as its rows.
class ComparisonTable extends StatelessWidget {
  /// Creates a card that shows [table].
  const ComparisonTable(this.table, {this.width = 1240, super.key});

  /// The comparison shown.
  final Comparison table;

  /// The width of the card in logical pixels.
  final double width;

  @override
  Widget build(BuildContext context) => Transition(
    properties: table.card,
    child: SlideCard(
      width: width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Line(label: "", left: table.left, right: table.right, header: true),
          for (final (index, (label, left, right)) in table.rows.indexed)
            Transition(
              properties: table.rowEntrances[index],
              child: _Line(
                label: label,
                left: left,
                right: right,
                divider: index > 0,
              ),
            ),
        ],
      ),
    ),
  );
}

class _Line extends StatelessWidget {
  const _Line({
    required this.label,
    required this.left,
    required this.right,
    this.header = false,
    this.divider = false,
  });

  final String label;
  final String left;
  final String right;
  final bool header;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final style = header
        ? tokens.heading.copyWith(fontSize: 34)
        : tokens.small.copyWith(fontSize: 30);
    TextStyle headed(int shape) => header
        ? style.copyWith(
            color: tokens.readable(tokens.shape(shape), on: tokens.surface),
          )
        : style;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        border: divider
            ? Border(
                top: BorderSide(
                  color: tokens.ink.withValues(alpha: 0.08),
                  width: 2,
                ),
              )
            : null,
      ),
      child: Row(
        children: [
          SizedBox(
            width: 220,
            child: Text(label, style: tokens.caption.copyWith(fontSize: 28)),
          ),
          Expanded(child: Text(left, style: headed(0))),
          Expanded(child: Text(right, style: headed(1))),
        ],
      ),
    );
  }
}
