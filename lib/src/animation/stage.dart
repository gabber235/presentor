import "package:presentor/presentor.dart";
import "package:presentor/src/animation/animator.dart";
import "package:presentor/src/script/script.dart" show ScopedScript;

/// A presenter stop and scoped repetitions within a slide.
extension StageExtension on AnimationRef {
  /// Plays [body] in a named scope, then waits for the next press.
  Script stage(String name, ScriptGenerator body) {
    ScriptKey.check(name, "stage name");
    return contextual((_) {
      final child = inScope(animator.enterStage(this, name));
      return ScopedScript(
        child,
        steps(() sync* {
          yield* body(child);
          final closed = animator.closeStage();
          yield waitUntil((_) => animator.stage > closed);
        }),
      );
    });
  }

  /// Plays [build] again and again: [times] times, or until it is cancelled.
  ///
  /// Every round runs [build] anew in a scope of its own, such as `pulse#3`,
  /// so its beats have keys of their own and it can choose something else
  /// each time. To play one and the same script again, use [Script.loop].
  ///
  /// ```dart
  /// yield fork(ref.loop("pulse", (ref) => [glow.pulse(1.seconds)]));
  /// ```
  Script loop(String name, ScriptGenerator build, {int? times}) {
    ScriptKey.check(name, "loop name");
    return contextual((_) {
      var index = 0;
      return contextual((_) {
        final round = inScope(keyOf(ScriptKey.round(name, ++index)));
        return ScopedScript(round, steps(() => build(round)));
      }).loop(times: times);
    });
  }
}
