import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A picture in its room, cut to the rounded corners of a card.
///
/// With [BoxFit.cover], the default, the picture fills the room and is
/// cropped to it. With any other fit the whole picture shows, as large as
/// fits, and the card is as large as the picture, so the rounded corners
/// are the picture's own.
class PictureCard extends StatelessWidget {
  /// Shows [image] in the room it is given.
  const PictureCard(this.image, {this.fit = BoxFit.cover, super.key});

  /// The picture shown.
  final ImageProvider image;

  /// Whether the picture fills its room, cropped, or shows whole.
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final corners = context.slide.card.borderRadius ?? BorderRadius.zero;
    if (fit == BoxFit.cover) {
      return ClipRRect(
        borderRadius: corners,
        child: SizedBox.expand(
          child: Image(image: image, fit: BoxFit.cover),
        ),
      );
    }
    return ClipRRect(
      borderRadius: corners,
      child: FittedBox(child: Image(image: image)),
    );
  }
}
