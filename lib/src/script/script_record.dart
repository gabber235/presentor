part of "script_player.dart";

/// What a step chose, so that it is not chosen again.
sealed class _Outcome {}

final class _Decided extends _Outcome {
  _Decided(this.writes, this.next);

  final Map<Signal, SignalData> writes;
  final Script next;
}

final class _Threw extends _Outcome {
  _Threw(this.error, this.stack);

  final Object error;
  final StackTrace stack;
}

final class _Began extends _Outcome {
  _Began(this.value);

  final Object? value;
}

/// Something asked of the player from outside its scripts, in the record.
///
/// It happened at [at], after [step] steps of the scripts. The number of
/// steps places it exactly between what was due at the same moment.
sealed class _Entry {
  late Duration at;
  late int step;

  /// Whether there is anything to do and record.
  bool isNeeded(ScriptPlayer player) => true;

  void apply(ScriptPlayer player);

  /// Forgets what [apply] did, before it is applied again.
  void reset() {}
}

final class _PlayEntry extends _Entry {
  _PlayEntry(this.handle);

  final ScriptHandle handle;

  @override
  void apply(ScriptPlayer player) {
    final run = _Run(player, handle);
    handle._run = run;
    player._runs.add(run);
    player._runChanges++;
    if (handle.key case final key?) player._claim(key, run);
    player._emit(
      (order, isReplay) => ScriptStarted(
        at: player._now,
        order: order,
        id: run.id,
        isReplay: isReplay,
        script: handle.script,
        key: handle.key,
      ),
    );
    player._push(run);
  }

  @override
  void reset() => handle._run = null;
}

sealed class _RunEntry extends _Entry {
  _RunEntry(this.handle);

  final ScriptHandle handle;

  @override
  bool isNeeded(ScriptPlayer player) => handle._run?.isLive ?? false;

  @override
  void apply(ScriptPlayer player) {
    if (handle._run case final run? when run.isLive) change(run);
  }

  void change(_Run run);
}

final class _CancelEntry extends _RunEntry {
  _CancelEntry(super.handle);

  @override
  void change(_Run run) => run.settle(ScriptStatus.cancelled);
}

final class _FailEntry extends _RunEntry {
  _FailEntry(super.handle, this.error, this.stack);

  final Object error;
  final StackTrace stack;

  @override
  void change(_Run run) => run.fail(error, stack);
}

final class _PauseEntry extends _RunEntry {
  _PauseEntry(super.handle);

  @override
  bool isNeeded(ScriptPlayer player) =>
      super.isNeeded(player) && !handle._run!.isPaused;

  @override
  void change(_Run run) {
    run
      ..isPaused = true
      ..hold();
  }
}

final class _ResumeEntry extends _RunEntry {
  _ResumeEntry(super.handle);

  @override
  bool isNeeded(ScriptPlayer player) =>
      super.isNeeded(player) && handle._run!.isPaused;

  @override
  void change(_Run run) {
    run
      ..isPaused = false
      ..letGo();
  }
}

/// A frame came, in which the first [count] tasks that waited for one go on.
final class _FrameEntry extends _Entry {
  _FrameEntry(this.count);

  final int count;

  @override
  void apply(ScriptPlayer player) {
    final waiting = player._deferred;
    player._tasks.addAll(waiting.take(count).toList().reversed);
    waiting.removeRange(0, count);
  }
}

final class _ConditionEntry extends _Entry {
  _ConditionEntry(this.id);

  final String id;

  @override
  void apply(ScriptPlayer player) {
    for (final frame in player._conditions) {
      if (frame.id != id) continue;
      player._tasks.add(_Task(frame, frame.finish));
      return;
    }
  }
}

/// Another player moves the signals of [tweens] from here on, which these
/// tweens, by their id, no longer do.
final class _ReleaseEntry extends _Entry {
  _ReleaseEntry(this.tweens);

  final Map<Signal, String> tweens;

  bool _isWriter(ScriptPlayer player, Signal signal) =>
      player._writers[signal]?.id == tweens[signal];

  @override
  bool isNeeded(ScriptPlayer player) =>
      tweens.keys.any((signal) => _isWriter(player, signal));

  @override
  void apply(ScriptPlayer player) {
    for (final signal in tweens.keys) {
      if (_isWriter(player, signal)) player._writers.remove(signal);
    }
  }
}

/// Another player plays under [key] from here on, which cuts short the
/// script [id] that had it.
final class _ReplaceEntry extends _Entry {
  _ReplaceEntry(this.key, this.id);

  final Object key;
  final String id;

  @override
  bool isNeeded(ScriptPlayer player) => player._keys[key]?.id == id;

  @override
  void apply(ScriptPlayer player) {
    if (isNeeded(player)) player._keys[key]!.cut();
  }
}

final class _ParkEntry extends _Entry {
  _ParkEntry(this.parking);

  final ScriptParking parking;

  @override
  void apply(ScriptPlayer player) {
    final runs = [
      for (final run in player._runs)
        if (!run.isParked && !parking._continuing.contains(run.handle)) run,
    ];
    parking
      .._isParked = true
      .._runs = runs
      .._values = {
        for (final signal in player._origins.keys)
          signal: player.signals.signalData(signal).copy(),
      }
      .._writers = {
        for (final MapEntry(key: signal, value: tween)
            in player._writers.entries)
          if (runs.contains(tween.run)) signal: tween,
      };
    player.signals.batch(() {
      for (final run in runs) {
        run
          ..isParked = true
          ..hold();
        for (final frame in player._bound) {
          if (frame.run == run) frame.layer.suspend();
        }
      }
    });
  }

  @override
  void reset() => parking._isParked = false;
}

final class _ReturnEntry extends _Entry {
  _ReturnEntry(this.parking, this.keep);

  final ScriptParking parking;
  final Set<Signal> keep;

  /// What the signals in [keep] held on the first return.
  Map<Signal, SignalData>? _kept;

  @override
  bool isNeeded(ScriptPlayer player) => parking._isParked;

  @override
  void apply(ScriptPlayer player) {
    parking._isParked = false;
    final signals = player.signals;
    final kept = _kept ??= {
      for (final signal in keep) signal: signals.signalData(signal).copy(),
    };
    final untouched = {
      ...keep,
      for (final handle in parking._continuing) ...?handle._run?.written,
    };
    final restored = {
      for (final MapEntry(key: signal, value: origin)
          in player._origins.entries)
        if (!untouched.contains(signal))
          signal: (parking._values[signal] ?? origin).copy(),
    };
    signals.batch(() {
      signals.publish({
        ...restored,
        for (final MapEntry(key: signal, value: data) in kept.entries)
          if (player._origins.containsKey(signal)) signal: data.copy(),
      });
      restored.keys.forEach(player._writers.remove);
      for (final MapEntry(key: signal, value: tween)
          in parking._writers.entries) {
        if (restored.containsKey(signal) && tween.isLive) {
          player._writers[signal] = tween;
        }
      }
      for (final run in parking._runs) {
        if (run.isLive) _wake(player, run);
      }
    });
    player._release(
      player._rivals(player._peers?.all, [
        for (final signal in parking._writers.keys)
          if (player._writers.containsKey(signal)) signal,
      ]),
    );
  }

  void _wake(ScriptPlayer player, _Run run) {
    run
      ..isParked = false
      ..letGo();
    try {
      for (final frame in player._bound) {
        if (frame.run == run) frame.layer.resume();
      }
    } on Object catch (error, stack) {
      run.fail(error, stack);
    }
  }
}

final class _DiscardEntry extends _Entry {
  _DiscardEntry(this.parking);

  final ScriptParking parking;

  @override
  bool isNeeded(ScriptPlayer player) => parking._isParked;

  @override
  void apply(ScriptPlayer player) {
    parking._isParked = false;
    for (final run in parking._runs) {
      run.settle(ScriptStatus.cancelled);
    }
  }
}
