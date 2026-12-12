/// The two queues of the link seen from afar, a tile for many packets, as
/// actors on the stage's card: what the scenes about queue management and
/// queue sizes show, and hand on to each other. With them the upload queue
/// up close, which the far uplink takes over from.
library;

import "package:material_ui/material_ui.dart";
import "package:starlink/burst/rail_zoom.dart";
import "package:starlink/queue/queue_actor.dart";
import "package:starlink/queue/queue_director.dart";
import "package:starlink/queue/sky_cast.dart";
import "package:starlink/queue/sky_stage.dart";
import "package:starlink/queue/tap.dart";

/// The uplink queue zoomed out: one tile for 25 packets, 160 tiles for the
/// paper's ≈ 4,000. Its rail shows the front 1,200, so the 1,000 it first
/// grows to fits; seen whole across the card while it grows, then zoomed
/// in on its front once the drops are the point, where the card shows
/// about the front 500.
///
/// Tiles carry no numbers: a tile is many packets, not one.
final farUplink = QueueStage(
  "far_ul",
  capacity: 160,
  shown: 48,
  unit: 25,
  numbered: false,
  arrivalGap: 0.5,
);

/// The downlink queue at the same scale: 15 tiles for ≈ 1,500.
final farDownlink = QueueStage(
  "far_dl",
  capacity: 15,
  unit: 100,
  numbered: false,
  arrivalGap: 0.5,
);
final farDownTap = Tap("far_dl");

/// Where the far queues stand on the sky canvas.
abstract final class FarPlaces {
  /// The slot pitch of a 40 slot queue across the card, for tiles of 100
  /// packets.
  static const pitch = 1320 / 48;

  /// The slot pitch of the uplink zoomed in on its front: as a 20 slot rail
  /// across the card, so the card shows about its front 500 packets.
  static const upPitch = 1320 / 28;

  /// The slot pitch of the uplink's whole rail across the card.
  static const wholePitch = 1320 / (48 + 8);

  /// The uplink in the card's main place; the downlink below it on the
  /// grown card. Both heads line up with the right end of the card's queue
  /// box.
  static const up = RailPlace(Offset(1790 - 3.5 * upPitch, 450), upPitch);
  static const down = RailPlace(Offset(1790 - 3.5 * pitch, 665), pitch);

  /// The uplink's whole rail across the card, its head where [up]'s is,
  /// uncovered up to the left edge of the stage's card at rest.
  static const whole = RailPlace(
    Offset(1790 - 3.5 * wholePitch, 450),
    wholePitch,
    cut: 440,
  );

  /// The middle line of the downlink's name, left of its rail on the grown
  /// card.
  static const downLabel = Offset(470, 627);
}

/// The upload queue up close, eight slots a packet each: in the lower half
/// of the zoomed in stage's card once it has grown; the stage's upload
/// label names it. The far uplink takes over from it.
final nearUplink = QueueStage("near_ul", numbered: false);
final nearUpQueue = QueueActor(
  "upload queue",
  nearUplink,
  SkyZoom.pairLower.on(SkyZoom.pairCard),
  tap: uploadTap,
  colours: const PacketColours.all(PacketTint(4)),
  parent: skyCard,
);

/// The uplink from afar. It comes on where [nearUpQueue] stands, showing
/// as much rail as that queue has, so it can take over from it once that
/// queue is empty and turn out to be much longer.
final farUpQueue = QueueActor(
  "far upload queue",
  farUplink,
  SkyZoom.pairLower.showing(8).on(SkyZoom.pairCard),
  tap: uploadTap,
  colours: const PacketColours.all(PacketTint(4)),
  parent: skyCard,
);

/// The downlink from afar, below the uplink once the card has grown.
final farDownQueue = QueueActor(
  "far download queue",
  farDownlink,
  FarPlaces.down.on(SkyStage.card),
  tap: farDownTap,
  colours: const PacketColours.all(PacketTint(0)),
  parent: skyCard,
);
