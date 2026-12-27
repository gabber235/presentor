import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A slide template that compares two things side by side: a column per
/// thing, headed by [left] and [right] in a colour of their own, and one
/// row per property in [rows].
///
/// The two columns fill the page below the [title] and every text has the
/// same size, the largest at which the longest fits. On a narrow page the
/// name of each property stands above its row instead of before it.
///
/// The headers come first, then the rows, following [reveal]: one per
/// click by default, so each property can be talked about.
///
/// ```dart
/// ComparisonSlide(
///   id: "compare",
///   title: "Sea or land",
///   left: "Sea",
///   right: "Land",
///   rows: [("Colour", "Blue", "Green"), ("Tiles", "Waves", "Hills")],
/// );
/// ```
class ComparisonSlide extends Slide {
  /// Creates a comparison of [left] and [right], one row per entry of [rows] as (property, left value, right value).
  ComparisonSlide({
    required this.id,
    required this.title,
    required String left,
    required String right,
    required List<(String, String, String)> rows,
    this.reveal = Reveal.perClick,
  }) : comparison = Comparison(id, left: left, right: right, rows: rows);

  @override
  final String id;

  /// The heading of the slide.
  final String title;

  /// The headers, the rows and their entrances.
  final Comparison comparison;

  /// How the parts enter: together, one after another, or one per click.
  final Reveal reveal;

  @override
  String get label => title;

  @override
  String get heading => title;

  /// The width below which the name of a property stands above its row.
  static const _narrow = 1100.0;

  /// The most room the headers take in height.
  static const _header = 170.0;

  /// The share of a row the name of its property takes when it stands
  /// above the row.
  static const _nameShare = 0.3;

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final spacing = tokens.spacing;
    final rows = comparison.rows;
    return SlideFrame.titled(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final room = constraints.biggest;
          final stacked = room.width < _narrow;
          final gap = spacing.sm;
          final names = stacked ? 0.0 : room.width * 0.22;
          final header = math.min(room.height / (rows.length + 1), _header);
          final cell = Size(
            (room.width - names - gap * (stacked ? 1 : 2)) / 2,
            (room.height - header) / rows.length,
          );
          final pad = math.min(
            spacing.lg,
            cell.height * (stacked ? 0.08 : 0.16),
          );
          final base = DefaultTextStyle.of(context).style;
          final inside = Size(
            cell.width - pad * 2,
            cell.height * (stacked ? 1 - _nameShare : 1) - pad * 2,
          );
          final body = base.merge(tokens.body);
          final value = body.fitting(
            [
              for (final (_, left, right) in rows) ...[left, right],
            ],
            inside,
            largest: tokens.largestUnderHeading(body),
          );
          final head = value
              .fitting(
                [comparison.left, comparison.right],
                Size(inside.width, header - pad * 2),
                largest: 1,
              )
              .copyWith(fontWeight: FontWeight.w700);
          final name = base
              .merge(tokens.heading)
              .fitting(
                [for (final (name, _, _) in rows) name],
                stacked
                    ? Size(room.width, cell.height * _nameShare * 0.7)
                    : Size(names - pad, inside.height),
                largest: value.fontSize! / tokens.heading.fontSize!,
              );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: header,
                child: Transition(
                  properties: comparison.card,
                  child: _ComparisonRow(
                    names: names,
                    gap: gap,
                    padding: pad,
                    left: comparison.left,
                    right: comparison.right,
                    style: head,
                    place: _Place.header,
                  ),
                ),
              ),
              for (final (index, (label, left, right)) in rows.indexed)
                Expanded(
                  child: Transition(
                    properties: comparison.rowEntrances[index],
                    child: _ComparisonRow(
                      names: names,
                      gap: gap,
                      padding: pad,
                      name: label,
                      nameStyle: name,
                      left: left,
                      right: right,
                      style: value,
                      place: index == rows.length - 1
                          ? _Place.last
                          : _Place.middle,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield* reveal.play(ref, [
      (Entrance.frame, [comparison.card]),
      (Entrance.item, comparison.rowEntrances),
    ]);
  }
}

/// Where a row stands in its column, which decides its corners and fill.
enum _Place { header, middle, last }

/// One row of a [ComparisonSlide]: the name of the property and the two
/// values, each in the colour of its column.
class _ComparisonRow extends StatelessWidget {
  const _ComparisonRow({
    required this.names,
    required this.gap,
    required this.padding,
    required this.left,
    required this.right,
    required this.style,
    required this.place,
    this.name,
    this.nameStyle,
  });

  /// The width of the column of names, or 0 when names stand above.
  final double names;
  final double gap;
  final double padding;
  final String left;
  final String right;
  final TextStyle style;
  final _Place place;
  final String? name;
  final TextStyle? nameStyle;

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final radius = tokens.card.borderRadius ?? BorderRadius.zero;
    final corner = radius.resolve(Directionality.of(context)).topLeft;
    Widget cell(String text, int column) {
      final color = tokens.shape(column);
      final header = place == _Place.header;
      return Expanded(
        child: Container(
          padding: EdgeInsets.all(padding),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: header ? color : tokens.tintOf(color),
            borderRadius: BorderRadius.vertical(
              top: header ? corner : Radius.zero,
              bottom: place == _Place.last ? corner : Radius.zero,
            ),
            border: place == _Place.header
                ? null
                : Border(
                    top: BorderSide(
                      color: color.withValues(alpha: 0.35),
                      width: 2,
                    ),
                  ),
          ),
          child: Text(
            text,
            style: header ? style.copyWith(color: tokens.textOn(color)) : style,
          ),
        ),
      );
    }

    final name = this.name;
    final values = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap,
      children: [cell(left, 0), cell(right, 1)],
    );
    if (names == 0) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (name != null)
            Expanded(
              flex: 3,
              child: Align(
                alignment: Alignment.bottomLeft,
                child: Text(name, style: nameStyle, maxLines: 1),
              ),
            ),
          Expanded(flex: name == null ? 1 : 7, child: values),
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap,
      children: [
        SizedBox(
          width: names,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(name ?? "", style: nameStyle),
          ),
        ),
        Expanded(child: values),
      ],
    );
  }
}
