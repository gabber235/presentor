import "package:flutter/widgets.dart";

/// A text whose words rise from behind their own line one after another,
/// each cut off by the line it stands on, and leave upwards the same way. A
/// word fades the further it is from its place, so no slivers of its letters
/// stay behind at the line.
///
/// [shown] runs from 0, where every word is still below its line, through 1,
/// where the text rests and looks like a [Text], to 2, where every word has
/// gone up. The text keeps its size all along.
///
/// ```dart
/// RisingText("Merry Christmas", shown: ref.watch(wish), style: tokens.display)
///
/// yield* ref(wish(1, 600.ms, curve: Curves.linear)); // in
/// yield* ref(wish(2, 400.ms, curve: Curves.linear)); // out
/// ```
///
/// Each word eases by itself, so move [shown] at a constant speed.
class RisingText extends StatelessWidget {
  /// [text] on its way in or out, as far as [shown] says.
  const RisingText(
    this.text, {
    required this.shown,
    this.style,
    this.align = WrapAlignment.start,
    this.stagger = 0.4,
    super.key,
  }) : assert(shown >= 0 && shown <= 2, "shown runs from 0 to 2"),
       assert(stagger >= 0 && stagger < 1, "stagger is a share of the way");

  /// The text; its words rise in reading order.
  final String text;

  /// How far the text is: 0 below its lines, 1 at rest, 2 gone above.
  final double shown;

  /// The style of the text.
  final TextStyle? style;

  /// How the lines are aligned.
  final WrapAlignment align;

  /// The share of the way by which the last word starts after the first. At
  /// 0 all words rise as one line, for a short text that changes often.
  final double stagger;

  @override
  Widget build(BuildContext context) {
    final words = text.split(" ");
    return Semantics(
      label: text,
      child: ExcludeSemantics(
        child: Wrap(
          alignment: align,
          children: [
            for (final (index, word) in words.indexed)
              _word(
                index == words.length - 1 ? word : "$word ",
                words.length == 1 ? 0 : index / (words.length - 1),
              ),
          ],
        ),
      ),
    );
  }

  Widget _word(String word, double turn) {
    final child = Text(word, style: style, softWrap: false);
    if (shown == 1) return child;
    final leaving = shown > 1;
    final run = leaving ? shown - 1 : shown;
    final share = ((run - turn * stagger) / (1 - stagger)).clamp(0.0, 1.0);
    final height = leaving
        ? -Curves.easeInCubic.transform(share)
        : 1 - Curves.easeOutCubic.transform(share);
    return ClipRect(
      child: FractionalTranslation(
        translation: Offset(0, height * 1.05),
        child: Opacity(opacity: 1 - height * height, child: child),
      ),
    );
  }
}
