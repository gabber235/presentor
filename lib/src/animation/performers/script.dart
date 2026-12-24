import "package:presentor/presentor.dart";
import "package:presentor/src/script/script.dart" show momentAt;

/// Plays a [Script] from the script of a slide.
extension PlayScriptExtension on AnimationRef {
  /// Plays [script] on the clock of the animation, and goes on when all of it
  /// has finished.
  ///
  /// ```dart
  /// yield* ref.stage("award", (ref) sync* {
  ///   yield* ref.play(award(answer), name: "cheer");
  /// });
  /// ```
  ///
  /// It plays the same live, in a film and in a play of the deck without
  /// widgets, since the animation drives it. Its cues reach the listeners of
  /// [Presentor.addScriptListener] while the audience watches it play, and
  /// nobody when a position is shown again. What a presenter starts in
  /// the middle of a stage goes through [Presentor.scripts] instead.
  ///
  /// With `yield` instead of `yield*` it plays beside what follows, until
  /// the slide ends, which is where an endless [Script.loop] belongs. A
  /// [waitUntil] that waits for the audience needs a timeout: without one,
  /// a play of the deck that nobody answers never gets past it.
  ///
  /// A [name] gives a script whose duration is known a key of its own, as a
  /// [Beat] has: the studio can change its length, and move the named
  /// positions on it ([Script.at]) by their marks.
  ScriptPerformerFactory play(Script script, {String? name}) =>
      ScriptPerformerFactory(
        ref: this,
        script: script,
        key: name == null ? null : keyOf(ScriptKey.check(name, "script name")),
      );
}

/// Plays [script] as a step of an animation. Made by
/// [PlayScriptExtension.play].
class ScriptPerformerFactory extends PerformerFactory {
  /// Creates the step that plays [script] in [ref], known by [key].
  const ScriptPerformerFactory({
    required this.ref,
    required this.script,
    this.key,
  });

  /// The animation it plays in.
  final AnimationRef ref;

  /// What it plays.
  final Script script;

  /// The key of its beat, or null for a script without one.
  final String? key;

  @override
  Iterator<Performer> get iterator => ScriptPerformer(ref, script, key);
}

/// The running state of a [ScriptPerformerFactory].
class ScriptPerformer implements TimedPerformer {
  /// Creates the state of a play of [script] that has not begun.
  ScriptPerformer(this.ref, this.script, this.key);

  /// The animation it plays in.
  final AnimationRef ref;

  /// What it plays.
  final Script script;

  /// The key of its beat, or null for a script without one.
  final String? key;

  ScriptPlayer? _player;
  Duration? _start;
  Duration? _endedAt;
  Duration? _finishedAt;
  bool _isDormant = false;

  AnimatorTime get _time => ref.animator.animatorTime;

  @override
  Performer get current =>
      _isDormant ? const DormantPerformer() : const EmptyPerformer();

  @override
  Duration? get finishedAt => _finishedAt;

  @override
  void startAt(Duration start) => _start ??= start;

  @override
  bool moveNext() {
    if (_finishedAt != null) return false;
    final start = _start ??= _time.nextStart;
    final player = (_player ??= _begin())..advance(_time.elapsed - start);

    final endedAt = _endedAt;
    if (endedAt != null) {
      ref.animator.closeScripts(player);
      _finishedAt = _time.endedAt(start + endedAt);
      return false;
    }
    _isDormant = !player.isActive;
    if (!_isDormant) _time.playing();
    return true;
  }

  ScriptPlayer _begin() {
    final script = key == null ? this.script : _timed(key!);
    return ref.animator.openScripts(ref)
      ..listen((event) {
        if (event is ScriptEnded && event.id == event.run) _endedAt = event.at;
      })
      ..play(script);
  }

  /// The script with the times the [Overrides] give [key] and its marks,
  /// recorded as a beat when its duration is known.
  Script _timed(String key) {
    final overrides = ref.signals.overrides;
    final length = overrides.valueOf<Duration>(StudioSetting.length, key);
    final script = length == null ? this.script : this.script.lasting(length);
    final (span, points) = switch (script) {
      AttachedScript(:final host, :final points) => (host.duration, points),
      _ => (script.duration, const <ScriptPoint>[]),
    };
    if (span == null || span <= Duration.zero) {
      ref.animator.claim(key);
      return script;
    }

    final marks = <String, Duration>{};
    final moved = <ScriptPoint>[];
    for (final point in points) {
      final name = point.name;
      if (name == null || point.progress <= 0 || point.progress >= 1) {
        moved.add(point);
        continue;
      }
      final mark = ScriptKey.mark(key, name);
      final at = overrides.valueOf<Duration>(StudioSetting.at, mark);
      if (at != null && (at <= Duration.zero || at >= span)) {
        throw ArgumentError.value(at, mark, "Must lie inside its $span");
      }
      marks[mark] = at ?? momentAt(span, point.progress);
      moved.add(
        at == null
            ? point
            : ScriptPoint(
                at.inMicroseconds / span.inMicroseconds,
                point.script,
                name: name,
              ),
      );
    }
    ref.animator.beginBeat(key, length: span, marks: marks);
    return script is AttachedScript
        ? AttachedScript(script.host, moved)
        : script;
  }
}
