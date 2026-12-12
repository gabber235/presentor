import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// The page of a slide: the paper, with the theme's [SlideBackground] over
/// it when there is one, and the slide's picture on top when it has one, and the [SlideFooter] over its bottom margin when
/// [Slide.hasFooter] is set.
///
/// Every slide is drawn through this widget, by its [SlidePage], so a slide
/// looks the same everywhere.
class SlideSurface extends StatelessWidget {
  /// Creates the page of [slide], the slide at [index] in its deck.
  const SlideSurface({
    required this.slide,
    required this.index,
    this.child,
    this.title,
    super.key,
  });

  /// The slide whose page this is.
  final Slide slide;

  /// Where [slide] is in its deck, counting from 0.
  final int index;

  /// The name of the deck, shown in the footer.
  final String? title;

  /// The picture of [slide], or null when it has none.
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final page = Stack(
      fit: StackFit.expand,
      children: [
        ?child,
        if (slide.hasFooter)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SlideFooter(number: index + 1, title: title),
          ),
      ],
    );
    final background = SlideBackground.maybeOf(context);
    return SlideScope(
      slide: slide,
      child: Material(
        color: Theme.of(context).colorScheme.surface,
        child: background == null
            ? page
            : Stack(
                fit: StackFit.expand,
                children: [background.builder(context), page],
              ),
      ),
    );
  }
}

/// The slide whose page the widgets below it are part of, such as the
/// deck's heading row, which keeps room for that slide's [Slide.heading].
///
/// The actors the world draws over the pages are part of no page, so they
/// find none.
class SlideScope extends InheritedWidget {
  /// Marks the widgets in [child] as part of the page of [slide].
  const SlideScope({required this.slide, required super.child, super.key});

  /// The slide whose page the widgets below are part of.
  final Slide slide;

  /// The slide whose page [context] is part of, or null outside a page.
  static Slide? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SlideScope>()?.slide;

  @override
  bool updateShouldNotify(SlideScope oldWidget) => slide != oldWidget.slide;
}

/// The footer of a slide: the deck [title] on the left and the slide
/// [number] on the right as colored bits, the most significant first.
class SlideFooter extends StatelessWidget {
  /// Creates the footer for slide [number].
  const SlideFooter({required this.number, this.title, super.key});

  /// The slide number, counting from 1.
  final int number;

  /// The name of the deck, or `null` for no title.
  final String? title;

  /// The fewest bits the number is shown with.
  static const minBits = 8;

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final page = tokens.spacing.page;
    final caption = tokens.caption.copyWith(fontSize: 22);
    final bits = math.max(minBits, number.bitLength);
    final off = tokens.muted.withValues(alpha: 0.35);
    return Semantics(
      label: "Slide $number",
      child: Padding(
        padding: EdgeInsets.fromLTRB(page.left, 0, page.right, 30),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            if (title case final title?)
              Expanded(
                child: Text(
                  title,
                  style: caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              )
            else
              const Spacer(),
            // Small canvases, such as tests and previews, shrink the bits
            // instead of overflowing.
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: ExcludeSemantics(
                  child: Row(
                    spacing: 6,
                    children: [
                      for (var bit = bits - 1; bit >= 0; bit--)
                        Container(
                          key: ValueKey("footer_bit_$bit"),
                          width: 14,
                          height: 14,
                          decoration: (number >> bit).isOdd
                              ? BoxDecoration(
                                  color:
                                      tokens.shapes[bit % tokens.shapes.length],
                                  borderRadius: BorderRadius.circular(3),
                                )
                              : BoxDecoration(
                                  borderRadius: BorderRadius.circular(3),
                                  border: Border.all(color: off, width: 2),
                                ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
