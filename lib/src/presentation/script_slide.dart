import "package:presentor/presentor.dart";

/// A stop of a [ScriptSlide]: [script] plays when the presenter gets there,
/// then the slide waits for next.
class ScriptStage {
  /// Creates the stage [name] that plays [script], by default one that shows
  /// at once.
  const ScriptStage(
    this.name, {
    this.script = nothing,
    this.beside = const [],
    this.notes = const [],
    this.plan,
  });

  /// The name of the stage, unique in its slide. With the slide's id it is
  /// the key its times and recordings are kept by, such as `Launch/liftoff`,
  /// so it stays the same when stages move ([StageExtension.stage]).
  final String name;

  /// What plays before the stage waits for next.
  final Script script;

  /// What plays next to the [script] and on through the stages after it,
  /// until the slide ends, such as an endless [Script.loop].
  final List<Script> beside;

  /// What the presenter says, as [AnimationRef.say].
  final List<String> notes;

  /// How long the presenter means to spend here, as [AnimationRef.plan].
  final Duration? plan;
}

/// A slide that lists its [stages] instead of yielding them.
///
/// ```dart
/// class Launch extends ScriptSlide {
///   @override
///   String get id => "Launch";
///
///   @override
///   List<ScriptStage> get stages => [
///     ScriptStage("liftoff", script: height.tween(1, 1.seconds)),
///     ScriptStage("orbit", script: caption.tween(1, 300.ms)),
///   ];
/// }
/// ```
///
/// Each script is played as [PlayScriptExtension.play] plays it, under the
/// name [scriptName] in its stage, so `Launch/liftoff/script` is the beat
/// the studio retimes.
abstract class ScriptSlide extends Slide {
  /// Creates a slide.
  const ScriptSlide();

  /// The name every stage's script has in its stage.
  static const scriptName = "script";

  /// The stops of this slide, in order. Every play of the slide asks for
  /// them once, so they are the same for each. What depends on the state of
  /// the talk is decided inside a script, with [act].
  List<ScriptStage> get stages;

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    for (final stage in stages) {
      yield* ref.stage(stage.name, (ref) sync* {
        stage.notes.forEach(ref.say);
        if (stage.plan case final plan?) ref.plan(plan);
        for (final script in stage.beside) {
          yield ref.play(script);
        }
        yield* ref.play(stage.script, name: scriptName);
      });
    }
  }
}
