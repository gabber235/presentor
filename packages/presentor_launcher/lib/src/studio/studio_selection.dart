import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/code_sound.dart";

/// What is selected on the studio's timeline.
sealed class StudioItem {
  const StudioItem();
}

/// The stage of [key] is selected.
final class SelectedStage extends StudioItem {
  /// Selects the stage of [key].
  const SelectedStage(this.key);

  /// The stage's key.
  final String key;

  @override
  bool operator ==(Object other) => other is SelectedStage && other.key == key;

  @override
  int get hashCode => key.hashCode;
}

/// The beat of [key] is selected.
final class SelectedBeat extends StudioItem {
  /// Selects the beat of [key].
  const SelectedBeat(this.key);

  /// The beat's key, with its rounds.
  final String key;

  @override
  bool operator ==(Object other) => other is SelectedBeat && other.key == key;

  @override
  int get hashCode => key.hashCode;
}

/// The clip of [id] is selected.
final class SelectedClip extends StudioItem {
  /// Selects the clip of [id].
  const SelectedClip(this.id);

  /// The clip's id.
  final String id;

  @override
  bool operator ==(Object other) => other is SelectedClip && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// Several clips are selected, to move, note, mute or remove together.
final class SelectedClips extends StudioItem {
  /// Selects the clips of [rounds].
  const SelectedClips(this.rounds);

  /// The key each clip was chosen at, by its id, since a clip on a loop plays
  /// in every round.
  final Map<String, String> rounds;

  @override
  bool operator ==(Object other) =>
      other is SelectedClips && mapEquals(other.rounds, rounds);

  @override
  int get hashCode => Object.hashAllUnordered(rounds.keys);
}

/// A sound the code of the talk plays is selected.
final class SelectedCodeSound extends StudioItem {
  /// Selects the sound of [lane] that comes at [index].
  const SelectedCodeSound(this.lane, this.index);

  /// The lane that plays it.
  final SoundLane lane;

  /// Which of the sounds of its lane it is ([CodeSound.index]).
  final int index;

  @override
  bool operator ==(Object other) =>
      other is SelectedCodeSound && other.lane == lane && other.index == index;

  @override
  int get hashCode => Object.hash(lane, index);
}

/// The note of [id] is selected.
final class SelectedNote extends StudioItem {
  /// Selects the note of [id].
  const SelectedNote(this.id);

  /// The note's id.
  final String id;

  @override
  bool operator ==(Object other) => other is SelectedNote && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// A timing reference shown by both the inspector and timeline.
@immutable
class StudioTarget {
  /// A stage, beat, mark, audio occurrence or the absolute clock.
  const StudioTarget(
    this.key,
    this.at,
    this.label, {
    this.end,
    this.audio,
    this.occurrence,
    this.stage = false,
  });

  /// The key persisted in the clip row.
  final String key;

  /// Start time on the talk clock.
  final Duration at;

  /// Name shown when choosing a target.
  final String label;

  /// Right boundary of a draggable target.
  final Duration? end;

  /// Audio lane of a parent clip.
  final ClipTrack? audio;

  /// The root cue for a repeated parent.
  final String? occurrence;

  /// Whether this belongs on the stage lane.
  final bool stage;
}
