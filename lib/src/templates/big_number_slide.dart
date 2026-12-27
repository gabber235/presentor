import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A slide template for one figure that has to land: the [number] as large
/// as fits, in the deck's first colour, with below it the [caption]
/// that says what it counts, next to a [TileWall] that the page edge cuts.
///
/// The number counts up from zero while the slide comes in. Anything
/// around the digits stays as written, so "€ 1.250", "72%" and "3,5 uur"
/// all count. Text without digits is shown as it is.
///
/// ```dart
/// BigNumberSlide(
///   id: "tiles",
///   number: "1,024",
///   caption: "tiles in one planet",
/// );
/// ```
class BigNumberSlide extends Slide {
  /// Creates a slide that shows [number] and what it counts.
  BigNumberSlide({
    required this.id,
    required this.number,
    required this.caption,
  });

  @override
  final String id;

  /// The figure as it should read, such as "72%" or "1,024".
  final String number;

  /// What the figure counts, in a few words.
  final String caption;

  @override
  String get label => "$number $caption";

  @override
  bool get hasFooter => false;

  /// Its wall keeps turning tiles over between clicks.
  @override
  bool get movesWhileWaiting => true;

  /// The line height at which no ink of the display font leaves its line,
  /// so a number that fills its room stays clear of the caption below.
  static const _lineHeight = 1.3;

  /// How long the number takes to count up.
  static const counting = Duration(milliseconds: 1400);

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final spacing = tokens.spacing;
    final paper = Theme.of(context).colorScheme.surface;
    final figures = tokens.display.copyWith(
      color: tokens.readable(tokens.shapes.first, on: paper),
      height: _lineHeight,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return TileWallPage(
      seed: "$number $caption",
      motion: _wall,
      columns: 2,
      child: Padding(
        padding: spacing.page,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 3,
              child: Transition(
                properties: _figure,
                child: FittedBox(
                  alignment: Alignment.bottomLeft,
                  child: Stack(
                    children: [
                      Opacity(opacity: 0, child: Text(number, style: figures)),
                      ConsumerBuilder(
                        builder: (context, ref) => Text(
                          _count.at(ref.watch(_counted)),
                          style: figures,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SizedBox(height: spacing.md),
            Expanded(
              flex: 2,
              child: Transition(
                properties: _words,
                child: SlideFit(
                  largest: 2.2,
                  child: Text(caption, style: tokens.subtitle),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Script> script(AnimationRef ref) => [
    ref.stage(
      "number",
      (ref) => [
        fork(_wall.turn),
        [
          _wall.enter,
          [_figure].enter(Entrance.block),
          _counted(1, counting, from: 0, curve: Curves.easeOutCubic),
          [_words].enter(Entrance.item).delayed(500.ms),
        ].all(),
      ],
    ),
  ];

  late final _wall = TileWallMotion(id);

  late final _count = _Count.parse(number);

  late final _counted = Signal.constant(0.0, debugLabel: "$id counted");

  late final _figure = TransitionProperties.hidden(debugLabel: "$id number");

  late final _words = TransitionProperties.hidden(debugLabel: "$id caption");
}

/// A written figure taken apart, so it can be written again at any share
/// of its value: what stands before and after the digits, the value, and
/// how its thousands and decimals are written.
class _Count {
  const _Count({
    required this.before,
    required this.after,
    required this.value,
    required this.decimals,
    required this.decimalMark,
    required this.groupMark,
    required this.written,
  });

  factory _Count.parse(String written) {
    final match = RegExp(r"\d[\d.,\u00A0 ]*\d|\d").firstMatch(written);
    if (match == null) {
      return _Count(
        before: written,
        after: "",
        value: null,
        decimals: 0,
        decimalMark: "",
        groupMark: "",
        written: written,
      );
    }
    final digits = match[0]!;
    final marks = RegExp(r"[.,\u00A0 ]").allMatches(digits).toList();
    final last = marks.lastOrNull;
    final tail = last == null ? 0 : digits.length - last.end;
    final sameMarks = marks.map((mark) => mark[0]).toSet().length == 1;
    final isDecimal =
        last != null &&
        last[0] != " " &&
        last[0] != "\u00A0" &&
        (tail != 3 || (marks.length > 1 && !sameMarks));
    final decimalMark = isDecimal ? last[0]! : "";
    final groupMark = marks
        .map((mark) => mark[0]!)
        .firstWhere((mark) => mark != decimalMark, orElse: () => "");
    final plain = [
      for (final (index, char) in digits.split("").indexed)
        if (isDecimal && index == last.start)
          "."
        else if (RegExp(r"\d").hasMatch(char))
          char,
    ].join();
    return _Count(
      before: written.substring(0, match.start),
      after: written.substring(match.end),
      value: double.parse(plain),
      decimals: isDecimal ? tail : 0,
      decimalMark: decimalMark,
      groupMark: groupMark,
      written: written,
    );
  }

  final String before;
  final String after;

  /// The value of the digits, or `null` when there are none.
  final double? value;
  final int decimals;
  final String decimalMark;
  final String groupMark;
  final String written;

  /// The figure at [share] of its value, written the way it was given.
  String at(double share) {
    final value = this.value;
    if (value == null || share >= 1) return written;
    final fixed = (value * math.max(0.0, share)).toStringAsFixed(decimals);
    final parts = fixed.split(".");
    final whole = groupMark.isEmpty
        ? parts.first
        : parts.first.replaceAllMapped(
            RegExp(r"\B(?=(\d{3})+$)"),
            (match) => groupMark,
          );
    final rest = decimals == 0 ? "" : "$decimalMark${parts.last}";
    return "$before$whole$rest$after";
  }
}
