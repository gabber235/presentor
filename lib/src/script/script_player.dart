import "dart:async";
import "dart:collection";

import "package:flutter/foundation.dart";
import "package:presentor/src/animation/animator.dart";
import "package:presentor/src/core/signal.dart";
import "package:presentor/src/script/script.dart";
import "package:presentor/src/script/script_event.dart";

part "script_frames.dart";
part "script_record.dart";

/// One play of a script, from [ScriptPlayer.play].
///
/// It stays the same play when the player seeks: its [status] is the one at
/// the player's position.
class ScriptHandle {
  ScriptHandle._(this._player, this._number, this.script, this.key);

  final ScriptPlayer _player;
  final int _number;

  /// What it plays.
  final Script script;

  /// What it is keyed by, or null.
  final Object? key;

  /// What its events are known by. A player never uses an id twice.
  String get id => "#$_number";

  _Run? _run;
  bool _isAbandoned = false;
  final _done = Completer<ScriptStatus>();

  /// How far it is at the player's position.
  ScriptStatus get status =>
      _run?.status ??
      (_isAbandoned ? ScriptStatus.cancelled : ScriptStatus.pending);

  /// What it threw, when it [ScriptStatus.failed].
  Object? get error => _run?.error;

  /// Completes with how it ended, the first time it does. It never completes
  /// with an error.
  Future<ScriptStatus> get done => _done.future;

  /// Cuts it short, with everything it started that has not finished.
  ///
  /// What it wrote stays, and its bindings are taken away. Given the moment
  /// [at] which this was asked, the player first plays up to there, and what
  /// was due at exactly that moment no longer happens. A moment the player
  /// has passed already counts as now.
  void cancel({Duration? at}) {
    if (status.isSettled) return;
    _player
      .._playUpTo(at)
      .._submit(_CancelEntry(this));
  }

  /// Holds it where it is, with its bindings, until [resume].
  void pause() {
    if (!status.isSettled) _player._submit(_PauseEntry(this));
  }

  /// Lets it go on from where it was paused.
  void resume() {
    if (!status.isSettled) _player._submit(_ResumeEntry(this));
  }

  void _complete(ScriptStatus status) {
    if (!_done.isCompleted) _done.complete(status);
  }
}

/// The plays that were set aside with [ScriptPlayer.park], and the picture
/// they left.
class ScriptParking {
  ScriptParking._(this._player, this._continuing);

  final ScriptPlayer _player;
  final Set<ScriptHandle> _continuing;
  var _runs = <_Run>[];
  var _values = <Signal, SignalData>{};
  var _writers = <Signal, _TweenFrame>{};
  bool _isParked = false;

  /// Whether there is something to come back to.
  bool get isParked => _isParked;

  /// The plays that are parked here.
  List<ScriptHandle> get runs => [for (final run in _runs) run.handle];

  /// Goes back: every signal a script wrote gets the value it had when
  /// parking, and the plays go on from the phase they were in.
  ///
  /// The signals in [keep] hold on to what they are now, such as a score that
  /// was corrected in the meantime. A play started since keeps going, so
  /// cancel it first when it should not.
  void resume({Iterable<Signal> keep = const []}) =>
      _player._submit(_ReturnEntry(this, {...keep}));

  /// Gives up on coming back, and cancels the parked plays.
  void discard() => _player._submit(_DiscardEntry(this));
}

/// The other players a [ScriptPlayer] shares its signals and keys with, so
/// that together they keep one mover per signal and one script per key.
///
/// The players keep their own clocks. Each function is asked at the moment it
/// matters, so whoever owns the players stays the only one to hold them. A
/// player on other [Signals] is never touched.
@internal
class ScriptPeers {
  /// Creates the peers of one player.
  const ScriptPeers({
    required this.all,
    required this.overruled,
    this.obeyed = _none,
  });

  /// Everyone it shares with. What it takes up again after
  /// [ScriptPlayer.park] it takes back from all of them.
  final Iterable<ScriptPlayer> Function() all;

  /// Those that lose a signal or a key to what this player starts now.
  final Iterable<ScriptPlayer> Function() overruled;

  /// Those this player leaves their signals and keys to when it plays on,
  /// such as after it was rebuilt beside them.
  final Iterable<ScriptPlayer> Function() obeyed;

  static Iterable<ScriptPlayer> _none() => const [];
}

/// Plays scripts on [signals], all of them on one clock.
///
/// The player has no timer: whoever owns it calls [advance] with the time,
/// as often as it wants a picture. Everything that lies between two calls
/// happens in order and at its own exact moment, so a late frame changes
/// nothing but what was seen. Call [advance] with the present time before
/// [play] too, when the player rested.
///
/// It notifies its listeners when a play starts, ends or is held, and when
/// [isActive], [isAnimating] or [nextDue] changes, so its owner can stop
/// ticking and start again.
///
/// The player remembers what it was asked and what every decision chose,
/// unless it was made to keep no record. With that, [seek] rebuilds any position in silence, and playing on from
/// there repeats the same decisions, and tells their cues again. The first
/// thing asked of it in the middle of its record starts a new course from
/// there, and drops the rest of the record.
///
/// Values it did not write are not part of the record. Change a signal that
/// scripts write through an [act] while a talk plays, so that seeking knows
/// of it.
class ScriptPlayer extends ChangeNotifier {
  /// Creates a player at time zero with nothing to play.
  ///
  /// Without [keepsRecord] it forgets every play once it is over, so it can
  /// play for hours, and [seek] cannot go back.
  ScriptPlayer(
    this.signals, {
    bool keepsRecord = true,
    @internal ScriptPeers? peers,
    @internal this.stage,
    @internal this.onStep,
    @internal bool Function()? reducesMotion,
    @internal ({Duration time, double pace}) Function()? talk,
  }) : _reducesMotion = reducesMotion,
       _talk = talk,
       _peers = peers,
       _keepsRecord = keepsRecord && stage == null;

  /// What the scripts read and write.
  final Signals signals;

  final ScriptPeers? _peers;
  final bool _keepsRecord;

  /// Whether every move is cut to its end now, null for never.
  final bool Function()? _reducesMotion;

  /// The time of the talk at the moment [now], and how fast the scripts play
  /// in it. Without one the scripts are the talk.
  final ({Duration time, double pace}) Function()? _talk;

  Duration get _talkTime => _talk?.call().time ?? _now;
  double get _pace => _talk?.call().pace ?? 1;

  final _landing = <ScriptHandle>{};

  /// Whether next, pressed now while [main] plays, goes straight on
  /// to what comes next.
  @internal
  bool isFlowing(ScriptHandle main) =>
      _movesOf(main).any((move) => move.script.flows);

  Iterable<MoveInAir> _movesOf(ScriptHandle? main) => _tweens
      .where(
        (tween) =>
            identical(tween.run.handle, main) ||
            _landing.contains(tween.run.handle),
      )
      .map((tween) => tween.inAir)
      .nonNulls;

  /// Everything that [main] moves now and what still lands from stages
  /// before, to [land] after the stage has ended. What was landing stands at
  /// its end then.
  @internal
  List<MoveInAir> takeOff(ScriptHandle? main) {
    final moves = _movesOf(main).toList();
    final landing = _landing.toList();
    _landing.clear();
    for (final handle in landing) {
      handle.cancel();
    }
    signals.batch(() {
      for (final move in moves) {
        if (move.script.over == null) continue;
        signals.publish({
          move.script.signal: move.script.signal.dataOf(move.end),
        });
      }
    });
    return moves;
  }

  /// Lets [moves] play on to where their signals now stand.
  @internal
  void land(List<MoveInAir> moves) {
    _landing.removeWhere((handle) => handle.status.isSettled);
    if (moves.isEmpty) return;
    _landing.add(
      play(
        [for (final move in moves) move.script.landing(move, signals)].all(),
      ),
    );
  }

  /// The root scope for a player driven by a slide.
  @internal
  final AnimationRef? stage;

  /// Checks actor membership after writes and before the next step.
  @internal
  final void Function()? onStep;

  final _deferred = <_Task>[];
  _Run? _current;

  /// The run whose script is being read.
  @internal
  ScriptHandle? get current => _current?.handle;

  /// Stops a detached script by the object that started it.
  @internal
  void cancelFork(Script body) {
    final run = _keys[body];
    if (run != null) run.run.handle.cancel();
  }

  final _listeners = <void Function(ScriptEvent)>[];
  final _errors = <(Object, StackTrace)>[];
  final _requests = Queue<_Entry>();

  final _log = <_Entry>[];
  final _outcomes = <String, _Outcome>{};
  final _origins = <Signal, SignalData>{};
  int _recordedSteps = 0;
  int _plays = 0;

  Duration _now = Duration.zero;
  int _cursor = 0;
  int _steps = 0;
  int _order = 0;
  int _scheduled = 0;
  final _reached = <String>{};
  final _runs = <_Run>[];
  final _tasks = <_Task>[];
  final _timers = SplayTreeSet<_Timer>();
  final _tweens = <_TweenFrame>[];
  final _writers = <Signal, _TweenFrame>{};
  final _conditions = <_ConditionFrame>[];
  final _bound = <_BoundFrame>[];
  final _keys = <Object, _Frame>{};

  int? _seenRevision;
  bool _isFollowingSignals = false;
  bool _isDriving = false;
  bool _isDeciding = false;
  bool _isQuiet = false;
  bool _isRewinding = false;
  bool _isRepeating = false;
  bool _isDisposed = false;
  int _runChanges = 0;
  (bool, bool, Duration?, int) _told = (false, false, null, 0);

  /// The position on the player's clock.
  Duration get now => _now;

  /// Whether time changes anything, so the player has to be advanced.
  ///
  /// It is false while every play waits for a condition or is held.
  bool get isActive =>
      _deferred.isNotEmpty ||
      nextDue != null ||
      (_conditions.isNotEmpty && signals.hasRunningClocks);

  /// Whether a signal moves now, so every frame looks different. When the
  /// player [isActive] but this is false, nothing happens before [nextDue].
  bool get isAnimating => _tweens.any((tween) => tween.isMoving);

  /// When the next thing happens that is known now, or null for nothing.
  Duration? get nextDue {
    final timer = _timers.isEmpty ? null : _timers.first.due;
    final entry = _cursor < _log.length ? _log[_cursor].at : null;
    if (timer == null || entry == null) return timer ?? entry;
    return entry < timer ? entry : timer;
  }

  /// Whether the player repeats what it recorded, because it was sought back
  /// and did not reach the end of its record again.
  bool get isReplaying => _cursor < _log.length || _steps < _recordedSteps;

  /// The plays that did not end yet, oldest first.
  List<ScriptHandle> get runs => [for (final run in _runs) run.handle];

  /// Calls [listener] with everything that happens while playing, at the
  /// moment it does. The function that comes back stops it.
  ///
  /// A seek tells nothing but one [ScriptSought]. A listener may call [play]
  /// and cancel; that takes effect before the next thing happens.
  void Function() listen(void Function(ScriptEvent event) listener) {
    void entry(ScriptEvent event) => listener(event);
    _listeners.add(entry);
    return () => _listeners.remove(entry);
  }

  /// Starts [script] now, beside whatever plays, and plays it up to the first
  /// moment that takes time before returning.
  ///
  /// With a [key] it first cuts short whatever plays under an equal key. An
  /// error of the script is thrown here when it comes at once, and from
  /// [advance] later on; the script is cancelled then and the others play on.
  ScriptHandle play(Script script, {Object? key}) {
    _checkUsable();
    if (_isDeciding) {
      throw StateError(
        "A decision cannot play a script itself. Return it instead, so it "
        "belongs to the script that decides",
      );
    }
    final handle = ScriptHandle._(this, ++_plays, script, key);
    _submit(_PlayEntry(handle));
    return handle;
  }

  /// Plays on to [absoluteTime] on the player's clock, through everything
  /// that is due up to and including that moment.
  void advance(Duration absoluteTime) {
    _checkUsable();
    if (absoluteTime < _now) {
      throw ArgumentError.value(
        absoluteTime,
        "absoluteTime",
        "Lies before $_now; use seek to go back",
      );
    }
    _checkIdle("advance");
    _giveWay();
    if (stage != null) {
      _seenRevision = absoluteTime == _now ? null : signals.revision;
    }
    final waiting = _waitingForFrame;
    _drive(absoluteTime);
    if (waiting > 0 && !_isDisposed) _submit(_FrameEntry(waiting));
  }

  /// How many tasks go on in the frame that comes now. In a replay the
  /// record tells when they did.
  int get _waitingForFrame => isReplaying ? 0 : _deferred.length;

  /// Goes to [position] without telling what lies between.
  ///
  /// Everything up to and including [position] has happened then, and what
  /// comes later is still to come. Nothing recorded is decided again. What
  /// lies past the record is decided on the way, in silence.
  void seek(Duration position) {
    _checkUsable();
    if (position.isNegative) {
      throw ArgumentError.value(position, "position", "Must not be negative");
    }
    _checkIdle("seek");
    if (position == _now) return;
    if (position < _now && !_keepsRecord) {
      throw StateError(
        "This player keeps no record to go back to $position in",
      );
    }
    final from = _now;
    _isQuiet = true;
    try {
      signals.batch(() {
        if (position < _now) _rewind();
        final waiting = _waitingForFrame;
        _playTo(position);
        if (waiting == 0) return;
        _requests.add(_FrameEntry(waiting));
        _playTo(position);
      });
    } finally {
      _isQuiet = false;
    }
    _isRepeating = false;
    _tell(ScriptSought(at: _now, order: _order, from: from));
    _finishDrive();
  }

  /// Sets every play aside but those in [except], with its phase and the
  /// values the scripts wrote, until [ScriptParking.resume].
  ///
  /// The bindings of the parked plays are lifted. Other scripts can play in
  /// the meantime, such as those of an earlier slide that is looked at again.
  ScriptParking park({Iterable<ScriptHandle> except = const []}) {
    final parking = ScriptParking._(this, {...except});
    _submit(_ParkEntry(parking));
    return parking;
  }

  /// Forgets what was recorded after this position, so playing on decides
  /// anew.
  void takeOver() {
    if (!isReplaying) return;
    for (final entry in _log.skip(_cursor)) {
      if (entry is! _PlayEntry) continue;
      entry.handle
        .._isAbandoned = true
        .._complete(ScriptStatus.cancelled);
    }
    _log.length = _cursor;
    _outcomes.removeWhere((id, _) => !_reached.contains(id));
    _recordedSteps = _steps;
    _seenRevision = null;
  }

  /// Cancels everything that plays and lets go of the signals. What the
  /// scripts wrote stays.
  @override
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    for (final run in _runs.reversed.toList()) {
      run.settle(ScriptStatus.cancelled);
    }
    for (final entry in [..._log, ..._requests]) {
      if (entry is _PlayEntry) entry.handle._complete(ScriptStatus.cancelled);
    }
    _requests.clear();
    _tasks.clear();
    _deferred.clear();
    _listeners.clear();
    _followSignals();
    super.dispose();
  }

  void _checkUsable() {
    if (_isDisposed) throw StateError("This player is disposed");
  }

  void _checkIdle(String what) {
    if (!_isDriving) return;
    throw StateError("Cannot $what from within the player");
  }

  void _playUpTo(Duration? moment) {
    if (moment == null || moment <= _now || _isDriving) return;
    _checkUsable();
    _drive(moment, isInclusive: false);
  }

  void _submit(_Entry entry) {
    _checkUsable();
    _requests.add(entry);
    if (!_isDriving) _drive(_now);
  }

  void _drive(Duration target, {bool isInclusive = true}) {
    _playTo(target, isInclusive: isInclusive);
    _finishDrive();
  }

  void _playTo(Duration target, {bool isInclusive = true}) {
    _isDriving = true;
    try {
      while (_next(target, isInclusive: isInclusive)) {}
      if (_isDisposed) return;
      _moveTo(target);
      if (stage != null) _seenRevision = null;
      while (_next(target, isInclusive: isInclusive)) {}
    } finally {
      _isDriving = false;
      if (!_keepsRecord) {
        _reached.clear();
        _outcomes.clear();
      }
    }
  }

  void _finishDrive() {
    if (_isDisposed) return;
    _followSignals();
    final state = (isActive, isAnimating, nextDue, _runChanges);
    if (state != _told) {
      _told = state;
      notifyListeners();
    }
    if (_errors.isEmpty) return;
    final [(error, stack), ...others] = [..._errors];
    _errors.clear();
    for (final (error, stack) in others) {
      _report(error, stack, "while playing a script");
    }
    Error.throwWithStackTrace(error, stack);
  }

  static void _report(Object error, StackTrace stack, String what) =>
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: "presentor",
          context: ErrorDescription(what),
        ),
      );

  /// Does the next thing that is due by [target], and says whether there was
  /// any.
  bool _next(Duration target, {required bool isInclusive}) {
    if (_isDisposed) return false;
    bool isDue(Duration moment) =>
        moment < target || (isInclusive && moment == target);

    if (_requests.isNotEmpty) {
      _accept(_requests.removeFirst());
      return true;
    }
    if (_cursor < _log.length && _log[_cursor].step == _steps) {
      final entry = _log[_cursor];
      if (!isDue(entry.at)) return false;
      _moveTo(entry.at);
      _cursor++;
      _isRepeating = true;
      entry.apply(this);
      return true;
    }
    if (_tasks.isNotEmpty) {
      final task = _tasks.removeLast();
      if (!task.frame.isLive) return true;
      if (task.frame.run.isHeld) {
        task.frame.run.stash.add(task);
        return true;
      }
      _step(task.frame, task.action);
      return true;
    }
    if (_resolveCondition()) return true;
    if (_timers.isEmpty || !isDue(_timers.first.due)) return false;
    final timer = _timers.first;
    _moveTo(timer.due);
    if (!_timers.remove(timer)) return true;
    _step(timer.frame, timer.action);
    return true;
  }

  void _step(_Frame frame, void Function() action) {
    _current = frame.run;
    _steps++;
    _isRepeating = _steps <= _recordedSteps;
    try {
      action();
      onStep?.call();
    } on Object catch (error, stack) {
      frame.run.fail(error, stack);
    } finally {
      _current = null;
    }
    if (_steps > _recordedSteps) _recordedSteps = _steps;
  }

  /// Records [entry] at this position and does what it asks.
  void _accept(_Entry entry) {
    if (!entry.isNeeded(this)) return;
    takeOver();
    _isRepeating = false;
    entry
      ..at = _now
      ..step = _steps;
    if (_keepsRecord) _log.add(entry);
    _cursor = _log.length;
    entry.apply(this);
  }

  bool _resolveCondition() {
    if (_conditions.isEmpty || isReplaying) return false;
    if (_seenRevision == signals.revision) return false;
    for (final frame in _conditions.toList()) {
      if (frame.run.isHeld) continue;
      try {
        if (!_deciding(() => frame.script.condition(signals.read))) continue;
        _accept(_ConditionEntry(frame.id));
      } on Object catch (error, stack) {
        _accept(_FailEntry(frame.run.handle, error, stack));
      }
      _seenRevision = null;
      return true;
    }
    _seenRevision = signals.revision;
    return false;
  }

  T _deciding<T>(T Function() decide) {
    _isDeciding = true;
    try {
      return decide();
    } finally {
      _isDeciding = false;
    }
  }

  void _followSignals() {
    final shouldFollow =
        stage == null && _conditions.isNotEmpty && !_isDisposed;
    if (shouldFollow == _isFollowingSignals) return;
    _isFollowingSignals = shouldFollow;
    shouldFollow
        ? signals.activity.addListener(_onSignals)
        : signals.activity.removeListener(_onSignals);
  }

  void _onSignals() {
    if (_isDriving || _isDisposed || _isQuiet || isReplaying) return;
    if (_seenRevision == signals.revision) return;
    try {
      _drive(_now);
    } on Object catch (error, stack) {
      _report(error, stack, "while a script followed a signal");
    }
  }

  /// Moves the clock to [moment], where nothing is due before, and every
  /// moving signal along with it.
  void _moveTo(Duration moment) {
    _now = moment;
    final writes = <_TweenFrame, SignalData>{};
    final failures = <_FailEntry>[];
    void attempt(_TweenFrame tween, void Function() move) {
      try {
        move();
      } on Object catch (error, stack) {
        failures.add(_FailEntry(tween.run.handle, error, stack));
      }
    }

    for (final tween in _tweens) {
      attempt(tween, () {
        if (tween.sample() case final data?) writes[tween] = data;
      });
    }
    try {
      signals.publish({
        for (final MapEntry(key: tween, value: data) in writes.entries)
          tween.script.signal: data,
      });
    } on Object {
      for (final MapEntry(key: tween, value: data) in writes.entries) {
        attempt(tween, () => signals.publish({tween.script.signal: data}));
      }
    }
    if (!isReplaying) failures.forEach(_accept);
  }

  void _publish(_Run run, Map<Signal, SignalData> writes) {
    for (final signal in writes.keys) {
      _noteWriter(run, signal);
    }
    final rivals = _rivals(_peers?.overruled, writes.keys);
    signals.publish(writes);
    _release(rivals);
  }

  Iterable<ScriptPlayer> _sharing(Iterable<ScriptPlayer> Function()? peers) {
    if (peers == null || _isQuiet) return const [];
    return [
      for (final peer in peers())
        if (!identical(peer, this) &&
            !peer._isDisposed &&
            identical(peer.signals, signals))
          peer,
    ];
  }

  /// The tweens of [peers] that move one of [moved] now, by their player.
  ///
  /// A parked one is left out: it moves nothing, and comes back with its
  /// parking.
  Map<ScriptPlayer, Map<Signal, String>> _rivals(
    Iterable<ScriptPlayer> Function()? peers,
    Iterable<Signal> moved,
  ) {
    final rivals = <ScriptPlayer, Map<Signal, String>>{};
    for (final peer in _sharing(peers)) {
      final tweens = {
        for (final signal in moved)
          if (peer._writers[signal] case final tween? when !tween.run.isParked)
            signal: tween.id,
      };
      if (tweens.isNotEmpty) rivals[peer] = tweens;
    }
    return rivals;
  }

  void _release(Map<ScriptPlayer, Map<Signal, String>> rivals) {
    for (final MapEntry(key: peer, value: tweens) in rivals.entries) {
      peer._yield(_ReleaseEntry(tweens));
    }
  }

  /// Does what another player asks. An error in a script of this one is not
  /// the other's, so it is reported here.
  void _yield(_Entry entry) {
    try {
      _submit(entry);
    } on Object catch (error, stack) {
      _report(error, stack, "while a script gave way to another");
    }
  }

  /// The id of the play that writes [signal] at this very moment, or null.
  @internal
  String? writing(Signal signal) =>
      _isDriving ? (_current ?? _writers[signal]?.run)?.handle.id : null;

  /// Whether a player it overrules moves [signal].
  @internal
  bool isRivalled(Signal signal) =>
      _rivals(_peers?.overruled, [signal]).isNotEmpty;

  /// Takes [signals] from the players it overrules, as moving them would.
  @internal
  void overrule(Iterable<Signal> signals) =>
      _release(_rivals(_peers?.overruled, signals));

  /// Leaves the signals and keys that the peers it obeys hold to them.
  void _giveWay() {
    for (final peer in _sharing(_peers?.obeyed)) {
      final lost = {
        for (final MapEntry(key: signal, value: tween) in _writers.entries)
          if (peer._writers[signal] case final other? when !other.run.isParked)
            signal: tween.id,
      };
      if (lost.isNotEmpty) _submit(_ReleaseEntry(lost));
      for (final MapEntry(:key, value: frame) in _keys.entries.toList()) {
        final other = peer._keys[key];
        if (other == null || other.run.isParked) continue;
        _submit(_ReplaceEntry(key, frame.id));
      }
    }
  }

  void _noteWriter(_Run run, Signal signal) {
    _origins.putIfAbsent(signal, () => signals.signalData(signal).copy());
    run.written.add(signal);
  }

  void _push(_Frame frame) => _tasks.add(_Task(frame, frame.start));

  void _schedule(_Frame frame, Duration delay, void Function() action) {
    final timer = _Timer(frame.deadline(delay), _scheduled++, frame, action);
    frame.timers.add(timer);
    _timers.add(timer);
  }

  /// Lets [frame] have [key], and cuts short what had it.
  void _claim(Object key, _Frame frame) {
    final holder = _keys[key];
    if (holder != null && frame.isInside(holder)) {
      throw StateError("A script keyed $key cannot replace itself from within");
    }
    holder?.cut(successor: frame);
    _keys[key] = frame;
    for (final peer in _sharing(_peers?.overruled)) {
      final other = peer._keys[key];
      if (other != null) peer._yield(_ReplaceEntry(key, other.id));
    }
  }

  void _emit(ScriptEvent Function(int order, bool isReplay) create) {
    final order = _order++;
    if (_isQuiet || _listeners.isEmpty) return;
    _tell(create(order, _isRepeating));
  }

  void _tell(ScriptEvent event) {
    for (final listener in _listeners.toList()) {
      try {
        listener(event);
      } on Object catch (error, stack) {
        _report(error, stack, "while telling of $event");
      }
    }
  }

  /// Goes back to the start of the record, with every signal the scripts
  /// wrote at the value it had before.
  void _rewind() {
    _isRewinding = true;
    try {
      for (final run in _runs.reversed.toList()) {
        run.settle(ScriptStatus.cancelled);
      }
    } finally {
      _isRewinding = false;
    }
    for (final entry in _log) {
      entry.reset();
    }
    signals.publish({
      for (final MapEntry(key: signal, value: data) in _origins.entries)
        signal: data.copy(),
    });
    _tasks.clear();
    _deferred.clear();
    _writers.clear();
    _reached.clear();
    _now = Duration.zero;
    _cursor = 0;
    _steps = 0;
    _order = 0;
    _scheduled = 0;
    _seenRevision = null;
  }
}
