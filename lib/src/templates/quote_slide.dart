import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A slide template that shows a [quote] with an optional [attribution].
///
/// The quote is centered with an accent bar on its left, and the
/// attribution appears below it after the quote has entered.
class QuoteSlide extends Slide {
  /// Creates a slide that shows [quote].
  QuoteSlide({
    required this.id,
    required this.quote,
    this.attribution,
    this.maxWidth = 1100,
  });

  @override
  final String id;

  /// The quoted text.
  final String quote;

  /// Who said it, shown below the quote, if anyone.
  final String? attribution;

  /// The widest the quote may be laid out, in logical pixels.
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final attribution = this.attribution;
    return SlideFrame.centered(
      maxWidth: maxWidth,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Transition(
              properties: _quoteTransition,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: tokens.accent,
                  shape: const StadiumBorder(),
                ),
                child: const SizedBox(width: 6),
              ),
            ),
            SizedBox(width: tokens.spacing.lg),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Transition(
                    properties: _quoteTransition,
                    child: Text(
                      quote,
                      style: tokens.display.copyWith(
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                  if (attribution != null) ...[
                    SizedBox(height: tokens.spacing.lg),
                    Transition(
                      properties: _attributionTransition,
                      child: Text(attribution, style: tokens.caption),
                    ),
                  ],
                ],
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
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* Reveal.staggered.play(ref, [
      (Entrance.block, [_quoteTransition]),
      if (attribution != null) (Entrance.item, [_attributionTransition]),
    ]);
  }

  late final _quoteTransition = TransitionProperties.hidden(
    debugLabel: "quote_slide_quote",
  );

  late final _attributionTransition = TransitionProperties.hidden(
    debugLabel: "quote_slide_attribution",
  );
}
