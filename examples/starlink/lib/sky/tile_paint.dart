/// Drawing the deck's satellites, on top of the sky ingredients of
/// `package:presentor/style.dart`.
library;

import "package:material_ui/material_ui.dart";

extension SatelliteCanvas on Canvas {
  /// A satellite: a body with a solar panel on either side, turned by
  /// [turn] radians and scaled by [scale]; [satelliteHalfWidth] wide at 1.
  void drawSatellite(
    Offset at,
    Color panels,
    Color body, {
    double turn = 0,
    double scale = 1,
  }) {
    final panel = Paint()..color = panels;
    save();
    translate(at.dx, at.dy);
    rotate(turn);
    this.scale(scale);
    drawRRect(
      RRect.fromLTRBR(
        -satelliteHalfWidth,
        -8,
        -13,
        8,
        const Radius.circular(5),
      ),
      panel,
    );
    drawRRect(
      RRect.fromLTRBR(13, -8, satelliteHalfWidth, 8, const Radius.circular(5)),
      panel,
    );
    drawRRect(
      RRect.fromLTRBR(-11, -11, 11, 11, const Radius.circular(7)),
      Paint()..color = body,
    );
    restore();
  }
}

/// Half the width of a satellite with its panels, at scale 1.
const satelliteHalfWidth = 34.0;
