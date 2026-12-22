import "package:presentor/presentor.dart";

/// The kinds of sound the talk's beats hit, each picked from the group of
/// its name in the folder's sound library, so a video has its everyday
/// sounds without placing one.
///
/// Give a kind to what the audience sees happen, and leave a beat that
/// only fades or dims without one.
abstract final class Sounds {
  /// Something large moves: the camera, a chart, a whole queue.
  static const whoosh = SoundKind("whoosh", importance: SoundImportance.low);

  /// Something small lands in its place: a label, a marker, a question.
  static const pop = SoundKind("pop");

  /// A line connects or a time is stamped.
  static const click = SoundKind("click", importance: SoundImportance.low);

  /// Something hits hard: the loss, the outage, a conclusion.
  static const impact = SoundKind("impact");

  /// Something climbs, or a question gets its answer.
  static const rise = SoundKind("rise", importance: SoundImportance.low);
}
