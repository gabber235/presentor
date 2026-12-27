import "package:presentor_timing/src/placed_clip.dart";
import "package:presentor_timing/src/sound_kind.dart";
import "package:presentor_timing/src/sound_library.dart";
import "package:presentor_timing/src/studio_clip.dart";
import "package:presentor_timing/src/takes/take.dart";
import "package:presentor_timing/src/takes/take_resolved.dart";

/// The sound of a take: the clips the talk had then, placed on the cues the
/// performance reached rather than on those of a planned play.
extension TakeSound on ResolvedTake {
  /// The clips on the output clock, in the order they start. [kinds] are the
  /// sounds the talk's code gives its cues and [library] is what they pick
  /// from.
  ///
  /// Every visit plays its own sounds. A voice stops when the performance
  /// moves on, and so does every effect when it jumps or goes back; one that
  /// was still to come never starts. Music plays on across visits, over the
  /// seam of one that is cut. A clip at a fixed time of the planned film has
  /// no place in a performance and stays silent.
  List<PlacedClip> placeSound({
    Map<String, SoundKind> kinds = const {},
    SoundLibrary library = SoundLibrary.none,
  }) {
    final clips = take.manifest.studio.clips;
    final byId = {for (final clip in clips) clip.id: clip};
    bool follows(PlacedClip placed) =>
        placed.kind != null ||
        placed.clip.rootIn(byId)?.key != StudioClip.fixed;
    List<PlacedClip> placed(List<StudioCue> cues) => [
      for (final clip in placeClips(
        cues,
        clips,
        kinds: kinds,
        library: library,
        length: length,
      ))
        if (follows(clip) && clip.start < length && clip.end > Duration.zero)
          clip,
    ];

    return [
      for (final (index, segment) in segments.indexed)
        for (final clip in placed(cuesOf(segment)))
          if (!clip.clip.track.playsOn && clip.start < segment.end)
            if (_stopsWith(segment, segments.elementAtOrNull(index + 1), clip))
              clip.handedOver(segment.end)
            else
              clip,
      for (final clip in placed(cues))
        if (clip.clip.track.playsOn) clip,
    ]..sort((a, b) => a.start.compareTo(b.start));
  }

  static bool _stopsWith(
    TakeSegment segment,
    TakeSegment? next,
    PlacedClip clip,
  ) {
    if (next == null || clip.end <= segment.end) return false;
    return next.visit.entry != VisitEntry.next ||
        clip.clip.track == ClipTrack.voice ||
        clip.clip.track == ClipTrack.narration;
  }
}
