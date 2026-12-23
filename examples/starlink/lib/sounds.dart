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
  /// A packet lands in its slot: one clear note, higher the fuller its
  /// queue, so a queue that fills climbs to the note of a full one.
  static const join = NotedSound("join");

  /// A packet leaves through the tap: a soft scrap of dial up on the note of
  /// how full its queue was, so a queue that empties sinks.
  static const send = NotedSound("send");

  /// A [send] of only a few tones, for a queue that empties so fast that the
  /// packets together make the dial up.
  static const blip = NotedSound("blip");

  /// A packet is thrown off the front of its queue and falls away from the
  /// note of how full the queue was.
  static const drop = NotedSound("fall");

  /// A [drop] short enough for a queue that throws out many in a second.
  static const spill = NotedSound("spill");

  /// A burst runs a queue full at once and pours out at its front: one sound
  /// for the whole of it, as its packets are too quick to tell apart.
  static const burst = _Soft("burst");

  /// The number of packets in a queue counts up or down by one.
  static const count = NotedSound("count");

  /// A long queue sinks a step.
  static const sink = NotedSound("sink");

  /// A point lands on a chart, higher the higher it lands.
  static const plot = NotedSound("plot");

  /// A packet knocks on a full queue and is turned away.
  static const bounce = _Soft("bounce");

  /// A packet joins the row of arrivals, and the place of one that never
  /// came.
  static const arrive = _Soft("arrive");
  static const missing = _Soft("missing");

  /// A packet reaches the receiver in both rows at once, or in only the
  /// upper or the lower one.
  static const pairBoth = _Soft("pair_both");
  static const pairUpper = _Soft("pair_upper");
  static const pairLower = _Soft("pair_lower");

  /// The receiver spots that a packet is missing.
  static const notice = _Soft("notice");

  /// A word, a name or a number takes its place.
  static const mark = _Soft("mark");

  /// The rate of a tap counts up as it opens or down as it closes, for the
  /// wide download tap and the smaller upload one. They follow the number,
  /// so they start with it.
  static const openDownload = _Soft("open_download");
  static const openUpload = _Soft("open_upload");
  static const closeDownload = _Soft("close_download");
  static const closeUpload = _Soft("close_upload");

  /// A tap that closes from any width comes down a step.
  static const narrow = NotedSound("notch");

  /// The clock snaps the tap back to narrow.
  static const snap = _Soft("snap");

  /// A radio link reaches up to a satellite or down to earth, and on to
  /// the Internet: points along the line as it draws.
  static const linkUp = _Soft("link_up");
  static const linkDown = _Soft("link_down");
  static const cloud = _Soft("internet");

  /// The subscribers, each by a sound of its own.
  static const house = _Soft("doorbell");
  static const ship = _Soft("horn");
  static const office = _Soft("phone");

  /// A packet of the path scene leaves, lands in a queue or is sent on.
  static const packet = SoundKind("packet", importance: SoundImportance.low);
  static const dispatch = SoundKind(
    "dispatch",
    importance: SoundImportance.low,
  );

  /// A card slides, a clock crosses the slide, a rate dips.
  static const shift = SoundKind("shift", importance: SoundImportance.low);
  static const turn = SoundKind("turn", importance: SoundImportance.low);
  static const dip = SoundKind("notch", importance: SoundImportance.low);

  /// A highlight goes back to ink.
  static const erase = SoundKind(
    "erase",
    importance: SoundImportance.low,
    landing: SoundLanding.start,
  );

  /// The camera or the whole stage moves, or a chart slides in.
  static const whoosh = SoundKind("whoosh", importance: SoundImportance.low);

  /// One small thing moves quickly: a packet shoots off, a chart docks.
  static const swish = SoundKind("swish", importance: SoundImportance.low);

  /// Something small lands in its place: a label, a marker, a question.
  static const pop = SoundKind("pop", importance: SoundImportance.low);

  /// A radio link lights up between a dish and a satellite.
  static const connect = SoundKind("connect");

  /// A box or a highlight snaps on.
  static const click = SoundKind("click", importance: SoundImportance.low);

  /// A time is stamped on a packet.
  static const stamp = SoundKind("stamp", importance: SoundImportance.low);

  /// A clock's hand passes a mark.
  static const tick = SoundKind("tick", importance: SoundImportance.low);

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
  static const check = SoundKind("check", importance: SoundImportance.low);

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

/// A quiet sound on nine notes, each a kind of its own (`join0` to `join8`),
/// so what the ear hears goes up and down with what the eye sees:
/// `Sounds.join.on(3)`.
class NotedSound {
  const NotedSound(this.name);

  final String name;

  /// The highest note: that of a full queue, a note above the one before
  /// for each packet of a queue of eight.
  static const full = 8;

  /// The kind on [note], from 0, an empty queue, to [full].
  SoundKind on(int note) => _Soft("$name${note.clamp(0, full)}");
}

/// A quiet kind whose sounds start on their cue.
class _Soft extends SoundKind {
  const _Soft(super.name)
    : super(importance: SoundImportance.low, landing: SoundLanding.start);
}
