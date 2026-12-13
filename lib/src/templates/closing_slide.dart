import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A slide template that ends a deck.
///
/// Shows a large centered [title] such as "Thank you!", an optional
/// [subtitle] and optional [details] such as contact information or links.
/// A small [PresentorCredit] sits at the bottom edge unless the deck turns
/// it off with `Deck(credit: false)`.
class ClosingSlide extends Slide {
  /// Creates a closing slide with [title].
  ClosingSlide({
    required this.id,
    required this.title,
    this.subtitle,
    this.details = const [],
  });

  @override
  final String id;

  /// The large centered text, such as a thank you.
  final String title;

  /// A line below the title, if any.
  final String? subtitle;

  /// Smaller lines below, such as contact details or links.
  final List<String> details;

  @override
  String get label => title;

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final subtitle = this.subtitle;
    return Stack(
      children: [
        Positioned.fill(child: _content(tokens, subtitle)),
        const Positioned(
          left: 0,
          right: 0,
          bottom: PresentorCredit.bottomInset,
          child: Center(child: PresentorCredit()),
        ),
      ],
    );
  }

  Widget _content(SlideTheme tokens, String? subtitle) {
    return SlideFrame.centered(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Transition(
            properties: _titleTransition,
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: tokens.display,
            ),
          ),
          if (subtitle != null) ...[
            SizedBox(height: tokens.spacing.md),
            Transition(
              properties: _subtitleTransition,
              child: Text(
                subtitle,
                textAlign: TextAlign.center,
                style: tokens.subtitle,
              ),
            ),
          ],
          if (details.isNotEmpty) ...[
            SizedBox(height: tokens.spacing.xl),
            Transition(
              properties: _detailsTransition,
              child: Column(
                spacing: tokens.spacing.xs,
                children: [
                  for (final detail in details)
                    Text(
                      detail,
                      textAlign: TextAlign.center,
                      style: tokens.caption,
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* Reveal.staggered.play(ref, [
      (Entrance.block, [_titleTransition]),
      (
        Entrance.item,
        [
          if (subtitle != null) _subtitleTransition,
          if (details.isNotEmpty) _detailsTransition,
        ],
      ),
    ]);
  }

  late final _titleTransition = TransitionProperties.hidden(
    debugLabel: "closing_slide_title",
  );

  late final _subtitleTransition = TransitionProperties.hidden(
    debugLabel: "closing_slide_subtitle",
  );

  late final _detailsTransition = TransitionProperties.hidden(
    debugLabel: "closing_slide_details",
  );
}
