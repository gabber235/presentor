import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A slide template that shows one [image] as large as fits, on a card
/// with rounded corners, with an optional [title] above and [caption]
/// below it.
///
/// The whole picture shows, so a diagram is never cropped. With
/// [BoxFit.cover] it fills the room below the title instead. For a photo
/// that fills the whole page, use a [PhotoSlide].
///
/// ```dart
/// ImageSlide(
///   id: "map",
///   title: "Where the tiles go",
///   image: AssetImage("assets/map.png"),
///   caption: "Every dot is one tile",
/// );
/// ```
class ImageSlide extends Slide {
  /// Creates a slide that shows [image].
  ImageSlide({
    required this.id,
    required this.image,
    this.title,
    this.caption,
    this.alt,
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

  /// What the picture shows, in words, for who cannot see it.
  final String? alt;

  /// Whether the whole picture shows or it fills its room, cropped.
  final BoxFit fit;

  @override
  String? get label => title ?? caption;

  @override
  String? get heading => title;

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final caption = this.caption;
    final page = MediaQuery.sizeOf(context);
    final body = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: Transition(
            properties: _picture,
            child: PictureCard(image, fit: fit, alt: alt),
          ),
        ),
        if (caption != null) ...[
          SizedBox(height: tokens.spacing.md),
          Transition(
            properties: _caption,
            child: Text(
              caption,
              textAlign: TextAlign.center,
              style: tokens.small
                  .readableOn(page)
                  .copyWith(color: tokens.muted),
            ),
          ),
        ],
      ],
    );
    if (title == null) return SlideFrame(child: body);
    return SlideFrame.titled(gap: tokens.spacing.lg, child: body);
  }

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield* Reveal.staggered.play(ref, [
      (Entrance.block, [_picture]),
      if (caption != null) (Entrance.item, [_caption]),
    ]);
  }

  late final _picture = TransitionProperties.hidden(debugLabel: "$id picture");

  late final _caption = TransitionProperties.hidden(debugLabel: "$id caption");
}
