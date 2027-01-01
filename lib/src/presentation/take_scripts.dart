import "package:flutter/foundation.dart";
import "package:presentor/script.dart";
import "package:presentor/src/presentation/take_recorder.dart";
import "package:presentor_timing/takes.dart";

/// What a decision of a script means for a take: the [operation], a name and
/// a version such as `prize.draw@1`, its [result] as JSON, and the choices
/// its [motion] was made with.
typedef TakeDecision = ({
  String operation,
  Map<String, Object?> result,
  Map<String, Object?>? motion,
});

/// Records the decisions of the scripts a [ScriptPlayer] plays.
///
/// A decision writes signals, which have no name that lasts, so [describe]
/// says what it means. What a script moves between decisions follows from
/// them and is not recorded.
class TakeScripts implements TakeSource {
  /// Records the decisions of [player] that [describe] has a meaning for;
  /// null leaves a decision out.
  const TakeScripts(this.player, {required this.describe});

  /// The player of the scripts.
  final ScriptPlayer player;

  /// Says what a decision means, or null for one that no take needs.
  final TakeDecision? Function(ScriptDecided decided) describe;

  @override
  String get name => "scripts";

  @override
  Object? get initial => null;

  @override
  VoidCallback record(TakeRecorder recorder) {
    final started = <String, String>{};
    return player.listen((event) {
      if (event.isReplay) return;
      switch (event) {
        case ScriptDecided():
          final decision = describe(event);
          if (decision == null) return;
          started[event.id] = recorder.accept(
            operation: decision.operation,
            result: decision.result,
            origin: TakeOrigin.script,
            motion: decision.motion,
          );
        case ScriptEnded(:final status):
          final ended = [
            for (final id in started.keys)
              if (id == event.id || id.startsWith("${event.id}/")) id,
          ];
          for (final id in ended) {
            final outcome = started.remove(id)!;
            if (status != ScriptStatus.finished) {
              recorder.cancel(outcome, reason: status.name);
            }
          }
        case ScriptSought():
          recorder.liveOnly("The scripts were moved to another moment");
        case ScriptStarted() ||
            ScriptPaused() ||
            ScriptResumed() ||
            ScriptMotionStarted() ||
            ScriptPointReached() ||
            ScriptCueReached():
      }
    });
  }
}
