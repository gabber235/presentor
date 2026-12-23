import "package:presentor/presentor.dart";

/// The kinds of sound the talk's beats hit, each picked from the group of
/// its name in the folder's sound library, so a video has its everyday
/// sounds without placing one.
///
/// Give a kind to what the audience sees happen, and leave a beat that
/// only fades or dims without one. Cue it at the moment it is seen: where a
/// move is `fastest`, where a label `lands`, where a light is `lit`. A
/// sound that runs along with the picture is cued where that `starts`.
abstract final class Sounds {
  static const packet = SoundKind("packet", importance: SoundImportance.low);
  static const dispatch = SoundKind(
    "dispatch",
    importance: SoundImportance.low,
  );
  static const settle = SoundKind("settle", importance: SoundImportance.low);
  static const front = SoundKind("front", importance: SoundImportance.low);
  static const tail = SoundKind(
    "rebound",
    importance: SoundImportance.low,
    landing: SoundLanding.start,
  );
  static const loss = SoundKind("loss", importance: SoundImportance.low);
  static const rapid = SoundKind("scatter", importance: SoundImportance.low);
  static const shift = SoundKind("shift", importance: SoundImportance.low);
  static const turn = SoundKind("turn", importance: SoundImportance.low);
  static const dip = SoundKind("notch", importance: SoundImportance.low);
  static const sketch = SoundKind(
    "sketch",
    importance: SoundImportance.low,
    landing: SoundLanding.start,
  );
  static const linkUp = SoundKind(
    "uplink",
    importance: SoundImportance.low,
    landing: SoundLanding.start,
    ending: SoundEnding.beat,
  );
  static const linkDown = SoundKind(
    "downlink",
    importance: SoundImportance.low,
    landing: SoundLanding.start,
    ending: SoundEnding.beat,
  );
  static const cloud = SoundKind(
    "cloud",
    importance: SoundImportance.low,
    landing: SoundLanding.start,
    ending: SoundEnding.beat,
  );
  static const stack = SoundKind(
    "stacking",
    importance: SoundImportance.low,
    landing: SoundLanding.start,
  );
  static const lift = SoundKind(
    "lift",
    importance: SoundImportance.low,
    landing: SoundLanding.start,
  );
  static const shut = SoundKind(
    "shut",
    importance: SoundImportance.low,
    landing: SoundLanding.start,
  );
  static const narrow = SoundKind(
    "narrow",
    importance: SoundImportance.low,
    landing: SoundLanding.start,
  );
  static const drain = SoundKind(
    "drain",
    importance: SoundImportance.low,
    landing: SoundLanding.start,
  );
  static const recede = SoundKind(
    "recede",
    importance: SoundImportance.low,
    landing: SoundLanding.start,
  );
  static const burst = SoundKind(
    "burst",
    importance: SoundImportance.low,
    landing: SoundLanding.start,
  );
  static const reset = SoundKind(
    "reset",
    importance: SoundImportance.low,
    landing: SoundLanding.start,
  );
  static const roll = SoundKind(
    "roll",
    importance: SoundImportance.low,
    landing: SoundLanding.start,
  );
  static const fold = SoundKind(
    "fold",
    importance: SoundImportance.low,
    landing: SoundLanding.start,
  );
  static const erase = SoundKind(
    "erase",
    importance: SoundImportance.low,
    landing: SoundLanding.start,
  );
  static const arrows = SoundKind(
    "arrows",
    importance: SoundImportance.low,
    landing: SoundLanding.start,
    ending: SoundEnding.beat,
  );

  /// The camera or the whole stage moves, or a chart slides in.
  static const whoosh = SoundKind("whoosh", importance: SoundImportance.low);

  /// One small thing moves quickly: a packet shoots off, a chart docks.
  static const swish = SoundKind("swish", importance: SoundImportance.low);

  /// Something small lands in its place: a label, a marker, a question.
  static const pop = SoundKind("pop");

  /// A radio link lights up between a dish and a satellite.
  static const connect = SoundKind("connect");

  /// A box or a highlight snaps on.
  static const click = SoundKind("click", importance: SoundImportance.low);

  /// A time is stamped on a packet.
  static const stamp = SoundKind("stamp");

  /// A clock's hand passes a mark.
  static const tick = SoundKind("tick", importance: SoundImportance.low);

  /// A packet is thrown out of its queue.
  static const drop = SoundKind("drop", importance: SoundImportance.low);

  /// Packets stack up until a queue is full.
  static const fill = SoundKind(
    "fill",
    importance: SoundImportance.low,
    landing: SoundLanding.start,
  );

  /// A tap opens wide.
  static const open = SoundKind(
    "open",
    importance: SoundImportance.low,
    landing: SoundLanding.start,
  );

  /// A tap closes.
  static const close = SoundKind("close", importance: SoundImportance.low);

  /// A line of a chart draws itself: one stroke, over once the line is
  /// there.
  static const draw = SoundKind(
    "draw",
    importance: SoundImportance.low,
    landing: SoundLanding.start,
    ending: SoundEnding.beat,
  );

  /// A line keeps climbing.
  static const rise = SoundKind(
    "rise",
    importance: SoundImportance.low,
    landing: SoundLanding.start,
  );

  /// Something hits hard: the loss, a conclusion.
  static const impact = SoundKind("impact");

  /// The connection breaks.
  static const glitch = SoundKind("glitch");

  /// A question gets its answer and is ticked off.
  static const check = SoundKind("check");

  /// Everything lights up at once: both queues, every link on the planet.
  static const pulse = SoundKind("pulse");

  /// The video call opens.
  static const call = SoundKind("call");

  /// The airliner glides in or flies off.
  static const plane = SoundKind(
    "plane",
    importance: SoundImportance.low,
    landing: SoundLanding.start,
  );

  /// The view pulls out over the earth for the credit.
  static const swell = SoundKind("swell", landing: SoundLanding.start);
}
