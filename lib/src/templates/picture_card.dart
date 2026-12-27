import "dart:math" as math;

import "package:flutter/rendering.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A picture in its room, cut to the rounded corners of a card.
///
/// With [BoxFit.cover], the default, the picture fills the room and is
/// cropped to it. With any other fit the whole picture shows in the middle
/// of the room, as large as fits, also when that is larger than the
/// picture itself, and the rounded corners are the picture's own.
///
/// [alt] says what the picture shows to who cannot see it.
class PictureCard extends StatelessWidget {
  /// Shows [image] in the room it is given.
  const PictureCard(this.image, {this.fit = BoxFit.cover, this.alt, super.key});

  /// The picture shown.
  final ImageProvider image;

  /// What the picture shows, in words, for who cannot see it.
  final String? alt;

  /// Whether the picture fills its room, cropped, or shows whole.
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final corners = context.slide.card.borderRadius ?? BorderRadius.zero;
    if (fit == BoxFit.cover) {
      return ClipRRect(
        borderRadius: corners,
        child: SizedBox.expand(
          child: Image(image: image, fit: BoxFit.cover, semanticLabel: alt),
        ),
      );
    }
    return Center(
      child: ClipRRect(
        borderRadius: corners,
        child: _WholePicture(
          child: Image(image: image, fit: BoxFit.fill, semanticLabel: alt),
        ),
      ),
    );
  }
}

/// Gives its child the largest box of the child's own shape that fits.
class _WholePicture extends SingleChildRenderObjectWidget {
  const _WholePicture({required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderWholePicture();
}

class _RenderWholePicture extends RenderProxyBox {
  /// The largest size of the shape of [child] that [constraints] allow,
  /// or the smallest size allowed while the child has no shape yet.
  Size _sizeFor(RenderBox child, BoxConstraints constraints) {
    final own = child.getDryLayout(const BoxConstraints());
    final room = constraints.biggest;
    if (own.isEmpty || !room.isFinite) return constraints.constrain(own);
    final scale = math.min(room.width / own.width, room.height / own.height);
    return constraints.constrain(own * scale);
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final child = this.child;
    if (child == null) return constraints.smallest;
    return _sizeFor(child, constraints);
  }

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    size = _sizeFor(child, constraints);
    child.layout(BoxConstraints.tight(size));
  }
}
