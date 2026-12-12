/// Ingredients for a deck's look, to compose per talk: a sky, tiles, a
/// tile planet, a field of tile stars and beams of dashes, all in the
/// colours of the slide theme.
///
/// Each ingredient is its own painter, widget or canvas stroke, so a talk
/// takes only the pieces it wants. [SkyLook] gathers the colours they
/// share; [SkyLook.of] takes them from the slide theme.
///
/// ```dart
/// final look = SkyLook.of(context);
/// canvas.drawSky(Offset.zero & size, look);
/// stars.draw(canvas, look, time: time);
/// planet.draw(canvas, look, time: time, visible: Offset.zero & size);
/// ```
///
/// Every ingredient draws a moment as a pure function of the time it is
/// given; read that time from a [ClockSignal] so playing, seeking and
/// golden images all show the same picture.
library;

import "package:presentor/presentor.dart";
import "package:presentor/src/style/sky_look.dart";

export "src/style/sky_background.dart";
export "src/style/sky_look.dart";
export "src/style/tile_canvas.dart";
export "src/style/tile_planet.dart";
export "src/style/tile_stars.dart";
