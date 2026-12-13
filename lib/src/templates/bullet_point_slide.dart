import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A slide template for displaying a title with bullet points.
///
/// The title sits in the top left with the bullets below it, limited to
/// [maxWidth] so lines stay easy to read.
///
/// The title is the running heading ([RunningHeading]) and the bullets come in as items
/// of a list ([Entrance.item]), following [reveal]: by default the bullets
/// follow once the title reads; with [Reveal.perClick] the first bullet
/// comes with the title and every next one waits for a click.
class BulletPointSlide extends Slide {
  /// Creates a slide with [title] above [bullets].
  BulletPointSlide({
    required this.id,
    required this.title,
    required this.bullets,
    this.reveal = Reveal.staggered,
    this.maxWidth = 1400,
    this.bulletStyle,
  });

  @override
  final String id;

  /// The heading of the slide.
  final String title;

  /// The bullet points, one line each, in order.
  final List<String> bullets;

  /// How the parts enter: together, one after another, or one per click.
  final Reveal reveal;

  /// The widest the bullets may be laid out, in logical pixels.
  final double maxWidth;

  /// The style of the bullets, or the theme's body style without one.
  final TextStyle? bulletStyle;

  @override
  String get label => title;

  @override
  String get heading => title;

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    return SlideFrame.titled(
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: tokens.spacing.lg,
            children: [
              for (final (index, bullet) in bullets.indexed)
                Transition(
                  properties: _bulletTransitions[index],
                  child: Bullet(
                    bullet,
                    leading: BulletMarker.shape(seed: "$title $index"),
                    gap: tokens.spacing.md,
                    style: bulletStyle,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* reveal.play(ref, [(Entrance.item, _bulletTransitions)]);
  }

  late final List<TransitionProperties> _bulletTransitions = List.generate(
    bullets.length,
    (i) =>
        TransitionProperties.hidden(debugLabel: "bullet_point_slide_bullet_$i"),
  );
}
