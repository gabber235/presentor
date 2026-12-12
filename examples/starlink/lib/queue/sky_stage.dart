/// The stage the queue scenes share from scene 6 on: the sky, the
/// satellite on the left and its queue on a card beside it, with the
/// scene's chart below. Scene 6 shows the card small; the next scene opens
/// it up into the stage, so the talk moves on without a cut.
library;

import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/style.dart";
import "package:starlink/burst/rail_zoom.dart";
import "package:starlink/sky/flight_art.dart";
import "package:starlink/sky/router_art.dart";
import "package:starlink/sky/tile_paint.dart";
import "package:starlink/sky/tile_planet.dart";

/// Where the shared stage's parts stand, in sky canvas units.
abstract final class SkyStage {
  static const satellite = Offset(250, 435);
  static const satelliteScale = 2.0;

  /// The card, and the queue's picture inside it, below the card's label.
  static const card = Rect.fromLTWH(440, 250, 1380, 370);
  static const queue = Rect.fromLTWH(470, 330, 1320, 264);

  /// Where the card's label sits: its left edge and its middle line.
  static const label = Offset(470, 294);

  /// The radius of the card's corners.
  static const cardRadius = 24.0;

  /// How much the card grows downwards to hold a second, smaller queue.
  static const second = 160.0;

  /// The small card of scene 6, before the stage opens: the satellite, the
  /// card, its label, and the box of a queue picture whose rail lies on
  /// scene 6's track.
  static const smallSatellite = Offset(600, 226);
  static const smallCard = Rect.fromLTWH(800, 130, 622, 190);
  static const smallLabel = Offset(830, 174);
  static const smallQueue = Rect.fromLTWH(709.4, 146.8, 832, 166.4);
}

/// How far the satellite, the card and everything on it sit lower while
/// nothing stands below the card, [low] from 0 (in place, above a chart,
/// clock or plane) to 1, so the stage takes the room that is free rather
/// than keeping it for what comes later. A scene raises the stage as the
/// next thing below comes in.
Offset stageLowered(double low) => Offset(0, 140 * low);

/// The stage zoomed in on its queue of eight slots, for the steps in
/// which the queue is all there is to see: a taller card that reaches
/// down into the free room, and a queue picture about a third larger than
/// at rest, so its packets read from the back of the room. A scene zooms
/// back out to its resting places as soon as something else needs room.
abstract final class SkyZoom {
  static const satellite = Offset(250, 640);
  static const card = Rect.fromLTWH(440, 330, 1410, 520);
  static const label = Offset(480, 394);

  /// The size of the card's label, against 26 at rest.
  static const labelSize = 38.0;

  /// The queue picture of eight slots, its rail on the satellite's line
  /// and its tap's rate just inside the card's right edge.
  static const queue = RailPlace(Offset(1452, 640), 108);

  /// Where a row of names under the rail starts, and how much larger it
  /// is drawn than at rest.
  static const names = Offset(480, 722);
  static const namesScale = 1.4;

  /// The stage zoomed in on two queues, one above the other, for a scene
  /// that keeps its chart below the card: the satellite on the upper
  /// queue's line, and the card holding that queue alone until it grows
  /// by [pairSecond] to hold the lower one too. The label is
  /// [labelSize] large, as on the single queue zoom.
  static const pairSatellite = Offset(250, 430);
  static const pairCard = Rect.fromLTWH(440, 230, 1410, 340);
  static const pairLabel = Offset(480, 284);
  static const pairSecond = 220.0;

  /// The upper queue picture of eight slots, its tap's rate just inside
  /// the card's right edge, and the lower one, smaller, its head's right
  /// end flush with the upper one's.
  static const pairQueue = RailPlace(Offset(1480, 430), 100);
  static const pairLower = RailPlace(Offset(1830 - 3.5 * 80, 660), 80);

  /// The middle line of the lower queue's name: left of its rail and a
  /// little above it, clear of the packets that glide in along the rail.
  static const pairLowerLabel = Offset(480, 600);

  /// Where the rates of the chart below the card of the two queues span,
  /// even once the card has grown. Its right end leaves room for the names
  /// of the lines up to [pairRight].
  static const pairPlot = Rect.fromLTRB(170, 815, 1530, 998);

  /// The right edge of the room below the card, which the charts' names
  /// and values keep inside.
  static const pairRight = 1830.0;
}

/// [rest], a card at its resting place, [zoom] of the way to
/// [SkyZoom.card], keeping whatever height [rest] grew by beyond
/// [SkyStage.card].
Rect zoomedCard(Rect rest, double zoom) => Rect.lerp(
  rest,
  Rect.fromLTRB(
    SkyZoom.card.left,
    SkyZoom.card.top,
    SkyZoom.card.right,
    SkyZoom.card.bottom + rest.height - SkyStage.card.height,
  ),
  zoom,
)!;

/// How far the satellite reaches to its right from its centre, where its
/// pointer to the card starts.
double skyDeviceReach(double satelliteScale) =>
    satelliteHalfWidth * 1.6 * satelliteScale + 6;

/// Draws the pointer from the satellite at [satellite] to the left edge of
/// its queue's card at [cardLeft], at [alpha], in sky canvas units.
void drawSkyPointer(
  Canvas canvas, {
  required SkyLook look,
  required Offset satellite,
  required double cardLeft,
  double satelliteScale = SkyStage.satelliteScale,
  double alpha = 1,
}) => canvas.drawLine(
  Offset(cardLeft, satellite.dy),
  satellite + Offset(skyDeviceReach(satelliteScale), 0),
  Paint()
    ..color = look.ink.withValues(alpha: 0.4 * alpha)
    ..strokeWidth = 3
    ..strokeCap = StrokeCap.round,
);

/// Draws the satellite centred on [at], at [alpha], in sky canvas units.
/// As [wired] goes from 0 to 1 it flips over into a router on a cable,
/// whose lights blink to [time].
void drawSkyDevice(
  Canvas canvas, {
  required SkyLook look,
  required double time,
  required Offset at,
  double satelliteScale = SkyStage.satelliteScale,
  double alpha = 1,
  double wired = 0,
}) {
  canvas
    ..save()
    ..translate(at.dx, at.dy);
  // The device turns about its upright axis, and pops a little as it
  // shows its edge: the satellite on its front, the router on its back.
  final turn = wired.clamp(0.0, 1.0) * math.pi;
  final face = math.cos(turn);
  canvas.scale(
    satelliteScale * face.abs(),
    satelliteScale * (1 + 0.12 * math.sin(turn)),
  );
  if (face >= 0) {
    FlightArt(
      look,
      time: time,
      screen: 1,
    ).satellite(canvas, Offset.zero, alpha);
  } else {
    drawRouter(canvas, Offset.zero, look, time: time, alpha: alpha);
  }
  canvas.restore();
}

/// Lays [child] out on the 1920 by 1080 sky canvas, scaled to fill the
/// slide, so a scene can place widgets in sky canvas units.
class SkyCanvasBox extends StatelessWidget {
  const SkyCanvasBox({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => FittedBox(
    alignment: Alignment.topLeft,
    child: SizedBox.fromSize(size: skyCanvas, child: child),
  );
}
