import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A slide template with a [title] above two columns of equal width.
///
/// [left] and [right] can be any widget. The title enters first, then the
/// columns following [reveal].
class TwoColumnSlide extends Slide {
  /// Creates a slide with [title] above [left] and [right].
  TwoColumnSlide({
    required this.id,
    required this.title,
    required this.left,
    required this.right,
    this.reveal = Reveal.staggered,
  });

  @override
  final String id;

  /// The heading of the slide.
  final String title;

  /// The content of the left column.
  final Widget left;

  /// The content of the right column.
  final Widget right;

  /// How the parts enter: together, one after another, or one per click.
  final Reveal reveal;

  @override
  String get label => title;

  @override
  String get heading => title;

  @override
  Widget build(BuildContext context) {
    final gap = context.slide.spacing.xl;
    return SlideFrame.titled(
      gap: gap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Transition(properties: _leftTransition, child: left),
          ),
          SizedBox(width: gap),
          Expanded(
            child: Transition(properties: _rightTransition, child: right),
          ),
        ],
      ),
    );
  }

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* reveal.play(ref, [
      (Entrance.block, [_leftTransition]),
      (Entrance.block, [_rightTransition]),
    ]);
  }

  late final _leftTransition = TransitionProperties.hidden(
    debugLabel: "two_column_slide_left",
  );

  late final _rightTransition = TransitionProperties.hidden(
    debugLabel: "two_column_slide_right",
  );
}
