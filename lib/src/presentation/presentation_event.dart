import "package:presentor/script.dart";
import "package:presentor_timing/presentor_timing.dart";

/// Something that happened while a presentation played forward, for a host
/// that sounds, records or follows it ([Presentor.listen]).
sealed class PresentationEvent {
  /// Creates an event, told [isReview] or live.
  const PresentationEvent({required this.isReview});

  /// Whether it happened while the presenter looked back, with the live
  /// visit set aside ([Presentor.parked]).
  final bool isReview;
}

/// A stage, a beat or a mark starts: its key, which it is, and the moment it
/// starts on the clock of [Presentor.elapsed].
///
/// The marks of a beat and its end ([ScriptKey.end]) are told as the beat
/// starts, with their moments still to come, so a sound can start early
/// enough to land on them. A [PresentationWithdrawal] takes back those that
/// are never reached. Each round of a loop tells its beats again, with the
/// round in their keys.
final class PresentationCue extends PresentationEvent {
  /// Creates the event that [cue] starts.
  const PresentationCue(this.cue, {required super.isReview});

  /// What starts, and when.
  final StudioCue cue;
}

/// A beat was cut short, so the cues of [keys] that were told ahead of their
/// moment never come.
final class PresentationWithdrawal extends PresentationEvent {
  /// Creates the event that takes back [keys].
  const PresentationWithdrawal(this.keys, {required super.isReview});

  /// The keys of the marks and ends that are not reached.
  final Set<String> keys;
}

/// Next was pressed on a stage that still moves, just before that plays it to
/// its end at once: what was still to be heard or shown in it has no moment
/// any more.
final class PresentationHurry extends PresentationEvent {
  /// Creates the event that the stage is played to its end at once.
  const PresentationHurry({required super.isReview});
}

/// Something happened in a script the audience sees play: one of a slide or
/// one of [Presentor.scripts].
///
/// Of a slide it is only told what plays forward at its own pace, and how
/// what was told of ends, so a host can stop what it started.
final class PresentationScriptEvent extends PresentationEvent {
  /// Creates the event that [event] happened in [player].
  const PresentationScriptEvent(
    this.player,
    this.event, {
    required super.isReview,
  });

  /// The player the script plays in. Only it knows [ScriptEvent.run].
  final ScriptPlayer player;

  /// What happened, such as a [ScriptCueReached].
  final ScriptEvent event;
}
