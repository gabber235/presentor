part of "script.dart";

/// A script that needs the stage, actors or presentation when it starts.
abstract class ContextScript extends Script {
  /// Creates a script resolved once per play.
  const ContextScript();

  /// Builds the next part at its actual start, in the enclosing scope.
  Script resolve(AnimationRef ref);

  @override
  Duration? get duration => null;

  @override
  Script _scaled(_Scale scale) => this;
}

/// Resolves [build] in the stage or actor that plays it.
Script contextual(Script Function(AnimationRef ref) build) =>
    _BuildScript(build);

final class _BuildScript extends ContextScript {
  const _BuildScript(this.build);
  final Script Function(AnimationRef ref) build;

  @override
  Script resolve(AnimationRef ref) => build(ref);
}

/// Reads one step at a time, so reads between yields see completed writes.
Script steps(Iterable<Script> Function() build) => StepsScript(build);

/// A lazy sequence built by [steps].
final class StepsScript extends Script {
  /// Builds a fresh iterator for every play.
  const StepsScript(this.build);

  /// The steps in order of play.
  final Iterable<Script> Function() build;

  @override
  Duration? get duration => null;

  @override
  Script _scaled(_Scale scale) => this;
}

/// Plays [body] beside the following steps until it ends or is cancelled.
Script fork(Script body) => ForkScript(body);

/// A separate run started by [fork].
final class ForkScript extends Script {
  /// Starts [body] without waiting for it.
  const ForkScript(this.body);

  /// The independent run.
  final Script body;

  @override
  Duration get duration => Duration.zero;

  @override
  Script _scaled(_Scale scale) => this;
}

/// Resumes on the next call to [ScriptPlayer.advance].
const Script nextFrame = FrameScript();

/// A frame boundary in a script.
final class FrameScript extends Script {
  /// Creates a frame boundary.
  const FrameScript();

  @override
  Duration? get duration => null;

  @override
  Script _scaled(_Scale scale) => this;
}

/// Plays [body] with a stage or actor scope and optional clock translation.
final class ScopedScript extends Script {
  /// Uses the enclosing clock unless both translations are provided.
  const ScopedScript(
    this.ref,
    this.body, {
    this.local,
    this.outer,
    this.span,
    this.onCut,
  }) : assert(
         (local == null) == (outer == null),
         "Clock translations must be paired",
       );

  /// The scope inherited by children.
  final AnimationRef ref;

  /// What plays within the scope.
  final Script body;

  /// When present, hands off after this time and lets longer motion finish.
  final Duration? span;

  /// Withdraws pending cues when the enclosing script is cut short.
  final void Function()? onCut;

  /// Maps elapsed time to time inside the script.
  final Duration Function(Duration)? local;

  /// Maps a deadline back to the enclosing clock.
  final Duration Function(Duration)? outer;

  @override
  Duration? get duration => null;

  @override
  Script _scaled(_Scale scale) => this;
}

/// Plays the scripts with a gap between successive starts.
Script stagger(
  Iterable<Script> scripts, {
  Duration stagger = const Duration(milliseconds: 100),
}) => scripts.stagger(stagger: stagger);

Script _sequenceOf(Iterable<Script> scripts) => sequence(scripts);

/// Composition of a group of scripts.
extension ScriptGroup on Iterable<Script> {
  /// Plays every branch at the same time.
  Script all() => parallel(this);

  /// Plays each script after the previous script ends.
  Script sequence() => _sequenceOf(this);

  /// Starts each script [stagger] after the last start.
  Script stagger({Duration stagger = const Duration(milliseconds: 100)}) =>
      parallel([
        for (final (index, script) in indexed) script.delayed(stagger * index),
      ]);
}

/// A script with a lead in or a repeated scope.
extension ScriptTiming on Script {
  /// Waits [delay] before playing this script.
  Script delayed(Duration delay) =>
      delay == Duration.zero ? this : sequence([wait(delay), this]);

  /// Repeats with a separate Studio scope per round.
  Script repeat(String name, {int? times}) =>
      contextual((ref) => ref.loop(name, () => this, times: times));
}
