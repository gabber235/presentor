import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A slide template that shows an [image] as large as it fits, with an
/// optional [title] above and [caption] below it.
class ImageSlide extends Slide {
  /// Creates a slide that shows [image].
  ImageSlide({
    required this.id,
    required this.image,
    this.title,
    this.caption,
    this.fit = BoxFit.contain,
  });

  @override
  final String id;

  /// The picture shown.
  final ImageProvider image;

  /// The heading above the picture, if any.
  final String? title;

  /// A line below the picture, if any.
  final String? caption;

  /// How the picture is fitted into the room it has.
  final BoxFit fit;

  @override
  String? get label => title;

  @override
  String? get heading => title;

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final caption = this.caption;
    return SlideFrame(
      child: Column(
        children: [
          if (title != null) ...[
            SlotBox(headingRow, of: runningHeading),
            SizedBox(height: tokens.spacing.lg),
          ],
          Expanded(
            child: Transition(
              properties: _imageTransition,
              child: Image(image: image, fit: fit),
            ),
          ),
          if (caption != null) ...[
            SizedBox(height: tokens.spacing.md),
            Transition(
              properties: _captionTransition,
              child: Text(
                caption,
                textAlign: TextAlign.center,
                style: tokens.caption,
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
      (Entrance.block, [_imageTransition]),
      if (caption != null) (Entrance.item, [_captionTransition]),
    ]);
  }

  late final _imageTransition = TransitionProperties.hidden(
    debugLabel: "image_slide_image",
  );

  late final _captionTransition = TransitionProperties.hidden(
    debugLabel: "image_slide_caption",
  );
}
