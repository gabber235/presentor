part of "script_player.dart";

class _Task {
  _Task(this.frame, this.action);

  final _Frame frame;
  final void Function() action;
}

class _Timer implements Comparable<_Timer> {
  _Timer(this.due, this.order, this.frame, this.action);

  Duration due;
  final int order;
  final _Frame frame;
  final void Function() action;

  @override
  int compareTo(_Timer other) {
    final byTime = due.compareTo(other.due);
    return byTime == 0 ? order.compareTo(other.order) : byTime;
  }
}

/// One script while it plays: its place in the tree of what plays, and what
/// it holds on to until it settles.
abstract class _Frame {
  _Frame(this.player, this.parent, this.id);

  factory _Frame.of(_Frame parent, Script script, String part) {
    final player = parent.player;
    final id = "${parent.id}/$part";
    return switch (script) {
      StepsScript() => _StepsFrame(player, parent, id, script),
      ContextScript() => _ContextFrame(player, parent, id, script),
      ScopedScript() => _ScopeFrame(player, parent, id, script),
      ForkScript() => _ForkFrame(player, parent, id, script),
      FrameScript() => _BoundaryFrame(player, parent, id),
      EmptyScript() => _EmptyFrame(player, parent, id),
      SequenceScript() => _SequenceFrame(player, parent, id, script),
      ParallelScript() => _ParallelFrame(player, parent, id, script),
      WaitScript() => _WaitFrame(player, parent, id, script),
      ConditionScript() => _ConditionFrame(player, parent, id, script),
      DecisionScript() => _DecisionFrame(player, parent, id, script),
      CueScript() => _CueFrame(player, parent, id, script),
      TweenScript<Object?>() => _TweenFrame(player, parent, id, script),
      BoundScript() => _BoundFrame(player, parent, id, script),
      KeyedScript() => _KeyedFrame(player, parent, id, script),
      LoopScript() => _LoopFrame(player, parent, id, script),
      AttachedScript() => _AttachedFrame(player, parent, id, script),
    };
  }

  final ScriptPlayer player;
  final _Frame? parent;
  final String id;
  final children = <_Frame>{};
  final timers = <_Timer>[];
  bool isLive = true;

  _Run get run => parent!.run;
  late final AnimationRef? ref = parent?.scope ?? player.stage;
  AnimationRef? get scope => ref;
  late final _ScopeFrame? clock = parent?.childClock;
  _ScopeFrame? get childClock => clock;
  Duration get time => clock?.local(player._now) ?? player._now;
  Duration deadline(Duration delay) =>
      clock?.outer(time + delay) ?? player._now + delay;

  late final int depth = switch (parent) {
    null => 0,
    final parent => parent.depth + 1,
  };

  void start();

  /// Goes on after [child] settled with [status].
  void onSettled(_Frame child, ScriptStatus status) => settle(status);

  /// Lets go of what only this kind of frame holds.
  void release(ScriptStatus status) {}

  _Frame add(Script script, String part) {
    final child = _Frame.of(this, script, part);
    children.add(child);
    player._push(child);
    return child;
  }

  bool isInside(_Frame other) {
    for (_Frame? frame = this; frame != null; frame = frame.parent) {
      if (identical(frame, other)) return true;
    }
    return false;
  }

  void finish() => settle(ScriptStatus.finished);

  /// Ends this frame with everything in it, and lets its parent go on.
  void settle(ScriptStatus status) {
    if (!isLive) return;
    _close(status);
    final parent = this.parent;
    if (parent == null) return;
    parent.children.remove(this);
    parent.onSettled(this, status);
  }

  /// Cancels this frame at once, for [successor] or for a script of another
  /// player, and lets its parent go on in a step of its own, so an error
  /// there stays with the run it belongs to.
  ///
  /// The loops around it that do not hold [successor] too start no further
  /// round.
  void cut({_Frame? successor}) {
    final parent = this.parent;
    for (var frame = parent; frame != null; frame = frame.parent) {
      if (frame is! _LoopFrame) continue;
      if (successor == null || !successor.isInside(frame)) frame._isOver = true;
    }
    if (parent == null) return settle(ScriptStatus.cancelled);
    _close(ScriptStatus.cancelled);
    parent.children.remove(this);
    player._tasks.add(
      _Task(parent, () => parent.onSettled(this, ScriptStatus.cancelled)),
    );
  }

  void _close(ScriptStatus status) {
    isLive = false;
    for (final child in children.toList().reversed) {
      child._close(ScriptStatus.cancelled);
    }
    children.clear();
    timers
      ..forEach(player._timers.remove)
      ..clear();
    release(status);
  }
}

class _Run extends _Frame {
  _Run(ScriptPlayer player, this.handle) : super(player, null, handle.id);

  final ScriptHandle handle;
  ScriptStatus _settled = ScriptStatus.running;
  Object? error;

  /// The signals it wrote, with its tweens and its decisions.
  final written = <Signal>{};

  /// What came up while it was held.
  final stash = <_Task>[];
  final _heldTimers = <_Timer>[];
  Duration _heldAt = Duration.zero;
  int _holds = 0;

  /// Whether its handle paused it.
  bool isPaused = false;

  /// Whether it is set aside in a [ScriptParking].
  bool isParked = false;

  bool get isHeld => _holds > 0;

  ScriptStatus get status => isLive && isHeld ? ScriptStatus.paused : _settled;

  @override
  _Run get run => this;

  @override
  void start() => add(handle.script, "script");

  void hold() {
    if (_holds++ > 0) return;
    _heldAt = player._now;
    _heldTimers.addAll(
      player._timers.where((timer) => identical(timer.frame.run, this)),
    );
    player._timers.removeAll(_heldTimers);
    player._runChanges++;
    player._emit(
      (order, isReplay) => ScriptPaused(
        at: player._now,
        order: order,
        id: id,
        isReplay: isReplay,
      ),
    );
  }

  void letGo() {
    if (--_holds > 0) return;
    final missed = player._now - _heldAt;
    for (final timer in _heldTimers) {
      if (!timer.frame.isLive) continue;
      timer.due += missed;
      player._timers.add(timer);
    }
    _heldTimers.clear();
    for (final tween in player._tweens) {
      if (identical(tween.run, this)) tween.started += missed;
    }
    player
      .._tasks.addAll(stash.reversed)
      .._seenRevision = null;
    stash.clear();
    player._runChanges++;
    player._emit(
      (order, isReplay) => ScriptResumed(
        at: player._now,
        order: order,
        id: id,
        isReplay: isReplay,
      ),
    );
  }

  void fail(Object error, StackTrace stack) {
    if (!isLive) return;
    this.error = error;
    if (!player._isRepeating) player._errors.add((error, stack));
    settle(ScriptStatus.failed);
  }

  @override
  void release(ScriptStatus status) {
    _settled = status;
    _heldTimers.clear();
    stash.clear();
    player._runs.remove(this);
    player._runChanges++;
    if (identical(player._keys[handle.key], this)) {
      player._keys.remove(handle.key);
    }
    if (player._isRewinding) return;
    player._emit(
      (order, isReplay) => ScriptEnded(
        at: player._now,
        order: order,
        id: id,
        isReplay: isReplay,
        status: status,
      ),
    );
    handle._complete(status);
  }
}

class _StepsFrame extends _Frame {
  _StepsFrame(super.player, super.parent, super.id, this.script);
  final StepsScript script;
  late final Iterator<Script> iterator = script.build().iterator;
  int _index = 0;
  int _count = 0;
  Duration? _last;

  @override
  void start() {
    if (_last != player._now) _count = 0;
    _last = player._now;
    if (++_count > 1000) {
      _count = 0;
      ref?.animator.warnSpinning(run.handle);
      player._deferred.add(_Task(this, start));
      return;
    }
    if (!iterator.moveNext()) return finish();
    add(iterator.current, "${_index++}");
  }

  @override
  void onSettled(_Frame child, ScriptStatus status) => start();
}

class _ContextFrame extends _Frame {
  _ContextFrame(super.player, super.parent, super.id, this.script);
  final ContextScript script;

  @override
  void start() {
    final context = ref;
    if (context == null) {
      throw StateError("This script needs a slide or actor scope");
    }
    add(script.resolve(context), "body");
  }
}

class _ScopeFrame extends _Frame {
  _ScopeFrame(super.player, super.parent, super.id, this.script);
  final ScopedScript script;
  late final Duration _start;

  @override
  AnimationRef get scope => script.ref;

  @override
  _ScopeFrame? get childClock => script.local == null ? clock : this;

  Duration local(Duration moment) =>
      _start + script.local!((clock?.local(moment) ?? moment) - _start);

  Duration outer(Duration moment) {
    final result = _start + script.outer!(moment - _start);
    return clock?.outer(result) ?? result;
  }

  ScriptHandle? _motion;

  @override
  void start() {
    _start = time;
    if (script.span case final span?) {
      _motion = player.play(script.body);
      player._schedule(this, span, finish);
      return;
    }
    add(script.body, "body");
  }

  @override
  void release(ScriptStatus status) {
    if (status == ScriptStatus.finished ||
        player._isDisposed ||
        player._isRewinding) {
      return;
    }
    _motion?.cancel();
    script.onCut?.call();
  }
}

class _ForkFrame extends _Frame {
  _ForkFrame(super.player, super.parent, super.id, this.script);
  final ForkScript script;

  @override
  void start() {
    final scope = ref;
    final body = script.body;
    if (!player._isRepeating) {
      player.play(scope == null ? body : ScopedScript(scope, body), key: body);
    }
    finish();
  }
}

class _BoundaryFrame extends _Frame {
  _BoundaryFrame(super.player, super.parent, super.id);

  @override
  void start() => player._deferred.add(_Task(this, finish));
}

class _EmptyFrame extends _Frame {
  _EmptyFrame(super.player, super.parent, super.id);

  @override
  void start() => finish();
}

class _SequenceFrame extends _Frame {
  _SequenceFrame(super.player, super.parent, super.id, this.script);

  final SequenceScript script;
  int _index = 0;

  @override
  void start() => _next();

  void _next() {
    if (_index == script.steps.length) return finish();
    final index = _index++;
    add(script.steps[index], "$index");
  }

  @override
  void onSettled(_Frame child, ScriptStatus status) => _next();
}

class _ParallelFrame extends _Frame {
  _ParallelFrame(super.player, super.parent, super.id, this.script);

  final ParallelScript script;

  @override
  void start() {
    if (script.branches.isEmpty) return finish();
    for (final (index, branch) in script.branches.indexed.toList().reversed) {
      add(branch, "$index");
    }
  }

  @override
  void onSettled(_Frame child, ScriptStatus status) {
    if (children.isEmpty) finish();
  }
}

class _WaitFrame extends _Frame {
  _WaitFrame(super.player, super.parent, super.id, this.script);

  final WaitScript script;

  @override
  void start() {
    if (script.duration == Duration.zero) return finish();
    player._schedule(this, script.duration, finish);
  }
}

class _ConditionFrame extends _Frame {
  _ConditionFrame(super.player, super.parent, super.id, this.script);

  final ConditionScript script;

  bool get _inStage =>
      player.stage?.animator.isStageScript(run.handle) ?? false;

  @override
  void start() {
    final waiting = player._conditions;
    final background = _inStage ? waiting.indexWhere((f) => !f._inStage) : -1;
    waiting.insert(background < 0 ? waiting.length : background, this);
    player._seenRevision = null;
    if (script.timeout case final timeout?) {
      player._schedule(this, timeout, finish);
    }
  }

  @override
  void release(ScriptStatus status) => player._conditions.remove(this);
}

class _DecisionFrame extends _Frame {
  _DecisionFrame(super.player, super.parent, super.id, this.script);

  final DecisionScript script;

  @override
  void start() {
    final (:writes, :next) = _outcome();
    writes.keys.forEach(player._writers.remove);
    player._emit(
      (order, isReplay) => ScriptDecided(
        at: player._now,
        order: order,
        id: id,
        isReplay: isReplay,
        writes: {
          for (final MapEntry(key: signal, value: data) in writes.entries)
            signal: data.value,
        },
        next: next,
      ),
    );
    if (isLive) add(next, "next");
  }

  ({Map<Signal, SignalData> writes, Script next}) _outcome() {
    player._reached.add(id);
    switch (player._outcomes[id]) {
      case _Decided(:final writes, :final next):
        player._publish(run, writes);
        return (writes: writes, next: next);
      case _Threw(:final error, :final stack):
        Error.throwWithStackTrace(error, stack);
      case _Began() || null:
        return _decide();
    }
  }

  ({Map<Signal, SignalData> writes, Script next}) _decide() {
    final transaction = _Transaction(player.signals);
    try {
      final next = player._deciding(() => script.decide(transaction));
      final writes = transaction._writes;
      player._publish(run, writes);
      player._outcomes[id] = _Decided(writes, next);
      return (writes: writes, next: next);
    } on Object catch (error, stack) {
      player._outcomes[id] = _Threw(error, stack);
      rethrow;
    } finally {
      transaction._isOpen = false;
    }
  }
}

class _Transaction implements ScriptTransaction {
  _Transaction(this._signals);

  final Signals _signals;
  final _writes = <Signal, SignalData>{};
  bool _isOpen = true;

  void _check() {
    if (_isOpen) return;
    throw StateError("This decision is over; its transaction is closed");
  }

  @override
  T read<T>(Signal<T> signal) {
    _check();
    return _signals.read(signal);
  }

  @override
  void set<T>(Signal<T> signal, T value) {
    _check();
    _writes[signal] = signal.dataOf(value);
  }

  @override
  void update<T>(Signal<T> signal, T Function(T value) change) {
    _check();
    final data = _writes[signal] ?? _signals.signalData(signal);
    set(signal, change(data.value as T));
  }
}

class _CueFrame extends _Frame {
  _CueFrame(super.player, super.parent, super.id, this.script);

  final CueScript script;

  @override
  void start() {
    player._emit(
      (order, isReplay) => ScriptCueReached(
        at: player._now,
        order: order,
        id: id,
        isReplay: isReplay,
        payload: script.payload,
      ),
    );
    finish();
  }
}

class _TweenFrame extends _Frame {
  _TweenFrame(super.player, super.parent, super.id, this.script);

  final TweenScript<Object?> script;
  late final SignalData Function(double progress) _track;

  /// When it took over from the move before, in time of the talk.
  Duration _tookOver = Duration.zero;

  /// How long ago it took over, for the sample that is taken.
  Duration _since = Duration.zero;
  late Duration started;
  double? _sampled;

  /// Whether it repeats without an end, so it shows nothing that matters by
  /// itself, and cutting it to its ends would blink.
  late final bool _isEndless = _isInEndlessLoop();

  bool _isInEndlessLoop() {
    for (var frame = parent; frame != null; frame = frame.parent) {
      if (frame is _LoopFrame && frame.script.times == null) return true;
    }
    return false;
  }

  /// Whether the move is cut to its end. A [Duration] tells the time of
  /// something, such as a voice, and moves nothing by itself.
  bool get _isReduced =>
      script is! TweenScript<Duration> &&
      (player._reducesMotion?.call() ?? false);

  bool get _writes =>
      isLive && !run.isHeld && identical(player._writers[script.signal], this);

  bool get isMoving => _writes && _sampled != 1;

  @override
  void start() {
    final before = player._writers[script.signal];
    final below = script.over ?? (script.flows ? before?.inAir : null);
    _tookOver = player._talkTime;
    final track = script.track(
      player.signals,
      _current,
      below: below == null ? null : () => below.valueAfter(_since),
    );
    _track = track.sample;
    started = time;
    player
      .._writers[script.signal] = this
      .._tweens.add(this)
      .._release(player._rivals(player._peers?.overruled, [script.signal]));
    player._emit(
      (order, isReplay) => ScriptMotionStarted(
        at: player._now,
        order: order,
        id: id,
        isReplay: isReplay,
        script: script,
        begin: track.begin,
      ),
    );
    if (!isLive) return;
    final isInstant = script.duration == Duration.zero;
    if (_isReduced) {
      if (sample() case final data?) {
        player._publish(run, {script.signal: data});
      }
      player._noteWriter(run, script.signal);
    } else if (isInstant ||
        script.begin != null ||
        script.over != null ||
        player.signals.signalData(script.signal) is ReactiveSignalData) {
      player._publish(run, {script.signal: sample()!});
    } else {
      _sampled = 0;
      player._noteWriter(run, script.signal);
    }
    if (isInstant) return finish();
    player._schedule(this, script.duration, finish);
  }

  /// The value it starts at, which is taken from the signal only once.
  Object? _current() {
    player._reached.add(id);
    if (player._outcomes[id] case _Began(:final value)) return value;
    final value = player.signals.signalData(script.signal).value;
    player._outcomes[id] = _Began(value);
    return value;
  }

  /// Its data for the player's moment, or null when it has nothing to write.
  SignalData? sample() {
    if (!_writes) return null;
    final isReduced = _isReduced;
    if (isReduced && _isEndless) return null;
    final length = script.duration.inMicroseconds;
    final passed = (time - started).inMicroseconds;
    final progress = isReduced || length == 0
        ? 1.0
        : (passed / length).clamp(0.0, 1.0);
    if (progress == _sampled) return null;
    _sampled = progress;
    _since = player._talkTime - _tookOver;
    return _track(progress);
  }

  /// This move as it would play on from here, or null when it does not move
  /// or follows signals of its own.
  MoveInAir? get inAir {
    if (!isMoving || _isEndless || _isReduced) return null;
    final script = this.script;
    if (script is TweenScript<Duration>) return null;
    final end = _track(1);
    if (end is ReactiveSignalData) return null;
    final pace = player._pace;
    final passed = time - started;
    final since = player._talkTime - _tookOver;
    final length = script.duration;
    return MoveInAir(
      script: script,
      left: (length - passed) * (1 / pace),
      end: end.value,
      valueAfter: (more) {
        _since = since + more;
        final played = passed + more * pace;
        return _track(
          (played.inMicroseconds / length.inMicroseconds).clamp(0.0, 1.0),
        ).value;
      },
    );
  }

  @override
  void release(ScriptStatus status) {
    player._tweens.remove(this);
    if (!identical(player._writers[script.signal], this)) return;
    player._writers.remove(script.signal);
  }
}

class _BoundFrame extends _Frame {
  _BoundFrame(super.player, super.parent, super.id, this.script);

  final BoundScript script;
  late final SignalLayer<Object?> layer;
  bool _isAttached = false;

  @override
  void start() {
    final binding = script.binding;
    for (final other in player._bound) {
      final rival = other.script.binding;
      if (!identical(other.run, run) || isInside(other)) continue;
      if (rival.target != binding.target) continue;
      if (rival.priority != binding.priority) continue;
      throw StateError(
        "Two bindings beside each other, at ${other.id} and $id, both give "
        "${binding.target.debugLabel ?? "a signal"} a value. Give one a "
        "higher priority",
      );
    }
    layer = player.signals.attach(
      binding,
      owner: run.handle._number,
      depth: depth,
    );
    _isAttached = true;
    player._bound.add(this);
    add(script.body, "body");
  }

  @override
  void release(ScriptStatus status) {
    if (!_isAttached) return;
    player._bound.remove(this);
    layer.release();
  }
}

class _KeyedFrame extends _Frame {
  _KeyedFrame(super.player, super.parent, super.id, this.script);

  final KeyedScript script;
  bool _hasStarted = false;

  @override
  void start() {
    player._claim(script.key, this);
    _hasStarted = true;
    player._emit(
      (order, isReplay) => ScriptStarted(
        at: player._now,
        order: order,
        id: id,
        isReplay: isReplay,
        script: script.body,
        key: script.key,
      ),
    );
    if (isLive) add(script.body, "body");
  }

  @override
  void release(ScriptStatus status) {
    if (!_hasStarted) return;
    if (identical(player._keys[script.key], this)) {
      player._keys.remove(script.key);
    }
    if (player._isRewinding) return;
    player._emit(
      (order, isReplay) => ScriptEnded(
        at: player._now,
        order: order,
        id: id,
        isReplay: isReplay,
        status: status,
      ),
    );
  }
}

class _LoopFrame extends _Frame {
  _LoopFrame(super.player, super.parent, super.id, this.script);

  static const _mostIdleRounds = 1000;

  final LoopScript script;
  int _round = 0;
  int _idleRounds = 0;
  Duration? _roundStart;

  /// Whether another script took a key in this loop.
  bool _isOver = false;

  @override
  void start() => _next();

  void _next() {
    if (_isOver) return settle(ScriptStatus.cancelled);
    if (_round == script.times) return finish();
    if (script.times == null &&
        _roundStart == player._now &&
        ++_idleRounds >= _mostIdleRounds) {
      if (player.stage == null) {
        throw StateError(
          "The endless loop at $id takes no time, so it would never let go",
        );
      }
      _idleRounds = 0;
      player._deferred.add(_Task(this, _next));
      return;
    }
    if (_roundStart != player._now) _idleRounds = 0;
    _roundStart = player._now;
    add(script.body, "${_round++}");
  }

  @override
  void onSettled(_Frame child, ScriptStatus status) => _next();
}

class _AttachedFrame extends _Frame {
  _AttachedFrame(super.player, super.parent, super.id, this.script);

  final AttachedScript script;
  late final _Frame _host;
  late int _pending = script.points.length;

  @override
  void start() {
    final span = script.host.duration;
    final points = script.points.indexed;
    for (final (index, point) in points) {
      if (point.progress == 0 || point.progress == 1) continue;
      player._schedule(
        this,
        momentAt(span!, point.progress),
        () => _reach(index, point),
      );
    }
    for (final (index, point) in points.toList().reversed) {
      if (point.progress != 0) continue;
      player._tasks.add(_Task(this, () => _reach(index, point)));
    }
    _host = add(script.host, "host");
  }

  void _reach(int index, ScriptPoint point) {
    player._emit(
      (order, isReplay) => ScriptPointReached(
        at: player._now,
        order: order,
        id: "$id/at$index",
        isReplay: isReplay,
        point: point,
      ),
    );
    if (isLive) add(point.script, "at$index");
  }

  @override
  void onSettled(_Frame child, ScriptStatus status) {
    if (!identical(child, _host)) {
      _pending--;
      return _finishWhenDone();
    }
    if (status == ScriptStatus.cancelled) return settle(status);
    for (final (index, point) in script.points.indexed.toList().reversed) {
      if (point.progress != 1) continue;
      player._tasks.add(_Task(this, () => _reach(index, point)));
    }
    _finishWhenDone();
  }

  void _finishWhenDone() {
    if (_pending == 0 && !_host.isLive) finish();
  }
}
