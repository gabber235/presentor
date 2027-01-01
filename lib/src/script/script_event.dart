import "package:presentor/src/core/signal.dart";
import "package:presentor/src/script/script.dart";

/// How far a played script got.
enum ScriptStatus {
  /// It has not started at the player's position.
  pending,

  /// It plays.
  running,

  /// It is held where it is, by its handle or because it is parked.
  paused,

  /// It played to its end.
  finished,

  /// It was cut short.
  cancelled,

  /// It threw, and was cut short because of it.
  failed;

  /// Whether nothing of the script plays anymore.
  bool get isSettled => switch (this) {
    pending || running || paused => false,
    finished || cancelled || failed => true,
  };
}

/// Something that happened in a player, with the exact moment it did.
///
/// Playing the same recorded stretch again gives equal [at], [order] and
/// [id]s.
sealed class ScriptEvent {
  /// Creates an event of the script at [id].
  const ScriptEvent({
    required this.at,
    required this.order,
    required this.id,
    required this.isReplay,
  });

  /// The moment on the player's clock, which can lie before the time the
  /// player was asked to advance to.
  final Duration at;

  /// Its place among all events, which tells events at the same moment apart.
  final int order;

  /// The script it happened in: the [run] and the way down from there, with
  /// `/` between the parts.
  final String id;

  /// Whether the player reached this moment before and is repeating it.
  final bool isReplay;

  /// The id of the play it belongs to, as in [ScriptHandle.id].
  String get run => id.split("/").first;

  /// Whether this event happened in the script [scope] or in a part of it.
  bool isWithin(String scope) => id == scope || id.startsWith("$scope/");

  /// What only this kind of event tells, by name.
  Map<String, Object?> get _details => const {};

  @override
  String toString() {
    final place = id.isEmpty ? "at $at" : "$id at $at";
    final details = [
      for (final MapEntry(:key, :value) in _details.entries)
        if (value != null) ", $key: $value",
    ];
    return "$_name($place${details.join()})";
  }

  String get _name => switch (this) {
    ScriptStarted() => "ScriptStarted",
    ScriptEnded() => "ScriptEnded",
    ScriptPaused() => "ScriptPaused",
    ScriptResumed() => "ScriptResumed",
    ScriptDecided() => "ScriptDecided",
    ScriptMotionStarted() => "ScriptMotionStarted",
    ScriptPointReached() => "ScriptPointReached",
    ScriptCueReached() => "ScriptCueReached",
    ScriptSought() => "ScriptSought",
  };
}

/// A play, or a keyed part of one, started.
final class ScriptStarted extends ScriptEvent {
  /// Creates the event for the start of [script].
  const ScriptStarted({
    required super.at,
    required super.order,
    required super.id,
    required super.isReplay,
    required this.script,
    required this.key,
  });

  /// What started.
  final Script script;

  /// What it is keyed by, or null for a play without a key.
  final Object? key;

  @override
  Map<String, Object?> get _details => {"key": key};
}

/// A play, or a keyed part of one, is over. Whatever still sounds or shows
/// for a cue [ScriptEvent.isWithin] it can be released when [status] is not
/// [ScriptStatus.finished].
final class ScriptEnded extends ScriptEvent {
  /// Creates the event for an end with [status].
  const ScriptEnded({
    required super.at,
    required super.order,
    required super.id,
    required super.isReplay,
    required this.status,
  });

  /// How it ended.
  final ScriptStatus status;

  @override
  Map<String, Object?> get _details => {"status": status.name};
}

/// A play is held where it is.
final class ScriptPaused extends ScriptEvent {
  /// Creates the event for a pause.
  const ScriptPaused({
    required super.at,
    required super.order,
    required super.id,
    required super.isReplay,
  });
}

/// A held play goes on.
final class ScriptResumed extends ScriptEvent {
  /// Creates the event for the end of a pause.
  const ScriptResumed({
    required super.at,
    required super.order,
    required super.id,
    required super.isReplay,
  });
}

/// A decision was made and its writes are published.
final class ScriptDecided extends ScriptEvent {
  /// Creates the event for a decision that wrote [writes] and chose [next].
  const ScriptDecided({
    required super.at,
    required super.order,
    required super.id,
    required super.isReplay,
    required this.writes,
    required this.next,
  });

  /// The values it published.
  final Map<Signal<Object?>, Object?> writes;

  /// What it chose to play.
  final Script next;

  @override
  Map<String, Object?> get _details => {
    "writes": {
      for (final MapEntry(key: signal, :value) in writes.entries)
        signal.debugLabel ?? "a signal": value,
    },
  };
}

/// A signal started to move.
final class ScriptMotionStarted extends ScriptEvent {
  /// Creates the event for a [script] that starts at [begin].
  const ScriptMotionStarted({
    required super.at,
    required super.order,
    required super.id,
    required super.isReplay,
    required this.script,
    required this.begin,
  });

  /// The move, with its signal, end and duration.
  final TweenScript<Object?> script;

  /// The value the move starts at.
  final Object? begin;

  @override
  Map<String, Object?> get _details => {
    "signal": script.signal.debugLabel,
    "from": begin,
    "takes": script.duration,
  };
}

/// A position attached with [Script.at] was reached.
final class ScriptPointReached extends ScriptEvent {
  /// Creates the event for reaching [point].
  const ScriptPointReached({
    required super.at,
    required super.order,
    required super.id,
    required super.isReplay,
    required this.point,
  });

  /// The position.
  final ScriptPoint point;

  @override
  Map<String, Object?> get _details => {
    "progress": point.progress,
    "name": point.name,
  };
}

/// A [cue] was reached.
final class ScriptCueReached extends ScriptEvent {
  /// Creates the event for a cue that carries [payload].
  const ScriptCueReached({
    required super.at,
    required super.order,
    required super.id,
    required super.isReplay,
    required this.payload,
  });

  /// What the cue asks for.
  final Object payload;

  @override
  Map<String, Object?> get _details => {"payload": payload};
}

/// The player moved to another position without playing what lies between, so
/// whatever followed it has to be placed anew.
final class ScriptSought extends ScriptEvent {
  /// Creates the event for a jump away from [from].
  const ScriptSought({
    required super.at,
    required super.order,
    required this.from,
  }) : super(id: "", isReplay: false);

  /// Where the player was before.
  final Duration from;

  @override
  Map<String, Object?> get _details => {"from": from};
}
