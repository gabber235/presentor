import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_time.dart";

/// A sound the code of a talk plays on a [lane], from when the lane takes it
/// until it plays something else, falls silent or the sound is over.
@immutable
class CodeSound {
  /// Plays [bed] on [lane] from [start] to [end].
  const CodeSound({
    required this.lane,
    required this.index,
    required this.bed,
    required this.start,
    required this.end,
    required this.tracks,
  });

  /// The lane that plays it.
  final SoundLane lane;

  /// Which of the sounds of its lane it is, which stays when a time changes.
  final int index;

  /// What the code asks for.
  final SoundBed bed;

  /// When its lane takes it.
  final Duration start;

  /// When its lane lets go of it, or it is over.
  final Duration end;

  /// Its tracks, with the name of the sound each plays and whether that sound
  /// is there.
  final List<({SoundTrack track, String name, bool found})> tracks;

  /// The kind of clip it stands beside on the timeline.
  ClipTrack get track => switch (lane.part) {
    LiveSoundPart.voice => ClipTrack.voice,
    LiveSoundPart.effects => ClipTrack.sound,
    LiveSoundPart.music => ClipTrack.music,
  };

  /// Whether none of its tracks can play.
  bool get isSilent => tracks.every((track) => !track.found);

  /// The names of its sounds, unless the talk keeps them secret.
  String get name => bed.secret
      ? "Secret sound"
      : [for (final track in tracks) audioTitle(track.name)].join(", ");
}

/// The sounds the code of a talk plays, from what its lanes hold.
extension CodeSounds on List<LaneMoment> {
  /// Every sound of every lane up to [end], with its tracks as [find] finds
  /// them.
  List<CodeSound> soundsUntil(
    Duration end, {
    required FoundBed Function(SoundBed bed, SoundLane lane) find,
  }) => [
    for (final lane in SoundLane.all)
      for (final (index, held) in _heldBy(lane, end).indexed)
        _soundOf(lane, index, held, find(held.bed, lane)),
  ];

  Iterable<({SoundBed bed, Duration start, Duration end})> _heldBy(
    SoundLane lane,
    Duration end,
  ) sync* {
    var (bed, start) = (null as SoundBed?, Duration.zero);
    for (final moment in this) {
      final next = moment.beds[lane];
      if (next == bed) continue;
      if (bed != null && moment.at > start) {
        yield (bed: bed, start: start, end: moment.at);
      }
      (bed, start) = (next, moment.at);
    }
    if (bed != null && end > start) yield (bed: bed, start: start, end: end);
  }

  static CodeSound _soundOf(
    SoundLane lane,
    int index,
    ({SoundBed bed, Duration start, Duration end}) held,
    FoundBed found,
  ) {
    final (:bed, :start, :end) = held;
    final program = found.selection?.program;
    final over = switch (program?.rounds) {
      final rounds? =>
        start + program!.startOf(rounds - 1) + program.lengthOf(rounds - 1),
      null => end,
    };
    return CodeSound(
      lane: lane,
      index: index,
      bed: bed,
      start: start,
      end: over < end ? over : end,
      tracks: [
        for (final track in bed.tracks)
          switch (found.tracks.indexOf(track)) {
            -1 => (track: track, name: track.name, found: false),
            final at => (
              track: track,
              name: program!.sources[at].sound.name,
              found: true,
            ),
          },
      ],
    );
  }
}
