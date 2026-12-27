import "package:presentor/presentor.dart";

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

  /// Makes a new script for each named round.
  Script loop(String name, Script Function() build, {int? times}) =>
      loopScript(name, (_) sync* {
        yield build();
      }, times: times);

  /// Plays a sequence in a fresh scope per round.
  Script loopScript(String name, ScriptGenerator build, {int? times}) {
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
