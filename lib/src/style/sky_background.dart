import "package:material_ui/material_ui.dart";
import "package:presentor/src/style/sky_look.dart";
import "package:presentor/src/style/tile_canvas.dart";

/// Paints the sky of [look]: its gradient over [area], or over the whole
/// canvas without one.
class SkyPainter extends CustomPainter {
  /// A painter of the sky of [look].
  SkyPainter(this.look, {this.area});

  /// The colours of the sky.
  final SkyLook look;

  /// The rect the gradient spans, in the canvas's units; the whole canvas
  /// when null.
  final Rect? area;

  @override
  void paint(Canvas canvas, Size size) =>
      canvas.drawSky(area ?? Offset.zero & size, look);

  @override
  bool shouldRepaint(SkyPainter old) => old.look != look || old.area != area;
}

/// The sky behind a slide: the gradient of [look], or of [SkyLook.of] the
/// slide theme without one, filling all the room it is given.
class SkyBackground extends StatelessWidget {
  /// A sky that fills its room.
  const SkyBackground({this.look, this.area, super.key});

  /// The colours of the sky; the slide theme's when null.
  final SkyLook? look;

  /// The rect the gradient spans; all the room when null.
  final Rect? area;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.infinite,
    painter: SkyPainter(look ?? SkyLook.of(context), area: area),
  );
}
