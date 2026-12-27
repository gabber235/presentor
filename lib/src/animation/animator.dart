import "dart:core";

import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";

/// The script of an animation: a function that yields what to perform, step by step, given access to the presentation through [AnimationRef].
typedef ScriptGenerator = Iterable<Script> Function(AnimationRef ref);

/// A reference object that connects animation code to the presentation system.
///
/// AnimationRef provides access to the current state of the presentation
/// and methods to modify signals or create new animations. It serves as
/// the bridge between animation definitions and the actual execution environment.
///
/// Used primarily within Slide.script methods to:
/// - Set signal values directly
/// - Create new animations using scripts
/// - Cancel ongoing animations
/// - Build common animation sequences
class AnimationRef {
  /// Creates a reference to [presentor], its [signals] and the [animator]
  /// playing the script, naming what it makes in [scope], such as the
  /// empty scope `""` for a ref that plays no slide.
  const AnimationRef({
    required this.presentor,
    required this.signals,
    required this.animator,
    required this.scope,
  });

  /// The presentation this animation plays in, for its clock and input.
  final Presentor presentor;

  /// The signals the animation reads and writes.
  final Signals signals;

  /// The animator that plays the script.
  final Animator animator;

  /// The scope the stages, beats and loops made through this ref are named
  /// in, or the empty scope `""` outside a slide.
  ///
  /// The animator hands a slide's script a ref in the scope of its slide
  /// ([Slide.id]), such as `Launch`, and the behaviour of an actor one in
  /// the scope of the actor, `@` and its [Actor.name], such as `@queue`. A
  /// stage block hands its body a ref in the scope of the stage, such as
  /// `Launch/liftoff`, and a named loop each round one in the scope of the
  /// round, such as `Launch/liftoff/pulse#3`. What a script starts
  /// later, such as the next step of a sequence or a thread, keeps the
  /// scope of the ref it was made with, so a key follows from where the code
  /// is written, not from when it plays.
  final String scope;

  /// This ref in [scope].
  AnimationRef inScope(String scope) => AnimationRef(
    presentor: presentor,
    signals: signals,
    animator: animator,
    scope: scope,
  );

  /// The key of [name] in [scope] ([ScriptKey.scoped]).
  String keyOf(String name) => ScriptKey.scoped(scope, name);

  /// Stops the run started by yielding fork([script]).
  void cancel(Script script) => animator.cancel(script);

  /// The current value of [signal].
  T read<T>(Signal<T> signal) {
    return signals.read(signal);
  }

  /// Sets [signal] to [value] right away.
  void set<T>(Signal<T> signal, T value) {
    signals.set(signal, value);
  }

  /// Makes [signal] follow the other signals that [derive] reads, and returns its value now.
  T derive<T>(Signal<T> signal, T Function(DerivedSignals) derive) {
    return signals.derive(signal, derive);
  }

  /// Makes [signal] follow the other signals that [compute] reads, given its old value, and returns its value now.
  T compute<T>(
    Signal<T> signal,
    T Function(DerivedSignals signals, T old) compute,
  ) {
    return signals.compute(signal, compute);
  }

  /// Sets [signal] to what [update] makes of its current value.
  void update<T>(Signal<T> signal, T Function(T) update) {
    signals.update(signal, update);
  }

  /// Puts every signal in [signals] back to its default value at once; a
  /// [Knob] goes back to the value it was given.
  ///
  /// Derived and computed signals get their original definition back. Like
  /// [set], this runs while the animation script is read; going back a stage
  /// replays it.
  void reset(Iterable<Signal> signals) {
    for (final signal in signals) {
      _reset(signal);
    }
  }

  void _reset<T>(Signal<T> signal) {
    signals.setSignalData(signal, signals.initialData(signal));
  }

  /// Adds [note] to the speaker notes of the stage being played: what the
  /// presenter says while this part of the animation shows it.
  ///
  /// Like [set], this runs while the animation script is read, so a note
  /// belongs to the stage in which the script reaches it. Write it next to
  /// the motion it explains. The presenter view shows the notes of each
  /// stage; [SlideScript.scriptSteps] reads them all.
  ///
  /// A [secret] note gives an answer away: the presenter view covers it
  /// while the secrets are hidden, and until its step is reached.
  void say(String note, {bool secret = false}) {
    animator.say(note, secret: secret);
  }

  /// Plans [time] for the stage being played: how long the presenter means
  /// to spend on it, from the press that starts it to the next one.
  ///
  /// Like [say], it belongs to the stage in which the script reaches it.
  /// The presenter view compares the plan with the time spent, and the
  /// rehearsal report with the time usually spent. A later plan in the same
  /// stage replaces an earlier one.
  void plan(Duration time) {
    animator.plan(time);
  }

  /// Marks that this stage sets up [thread]: something the audience should
  /// remember until a later stage pays it off with [payOff], such as a clock
  /// that comes back three slides later or questions the talk will answer.
  ///
  /// Like [say], it belongs to the stage in which the script reaches it.
  /// [DeckScript.threads] follows every thread through a deck and finds
  /// those that are never paid off.
  void plant(String thread) {
    animator.mark(thread, payoff: false);
  }

  /// Marks that this stage pays off [thread], set up earlier with [plant].
  void payOff(String thread) {
    animator.mark(thread, payoff: true);
  }

  /// The page of the slide this script plays.
  SlidePage get page =>
      animator.page ??
      (throw StateError("This script plays no slide, so it has no page"));
}

/// Navigates a slide, recording its stage and cue times while [ScriptPlayer]
/// runs the slide, its actors and all detached scripts on one clock.
class Animator {
  /// An animation that plays [generator].
  ///
  /// Going back restores the world to [start] and plays the script again.
  /// Without [start], that is the world as it was at the first tick.
  Animator(
    this.generator, {
    this.start,
    this.pacing = const StagePacing.afterRest(),
    this.page,
    int Function()? origin,
  }) : _originOf = origin;

  ScriptPlayer? _player;
  ScriptHandle? _main;
  final _root = Object();

  /// Whether this play controls the stage the presenter advances.
  @internal
  bool isStageScript(ScriptHandle handle) => identical(handle.key, _root);

  /// The slide player shares signal ownership with live scripts.
  @internal
  Iterable<ScriptPlayer> get openPlayers => [?_player];

  /// Ends the slide and releases all its bindings.
  void releaseScripts() {
    _player?.dispose();
    _player = null;
    _main = null;
    _behaviours.clear();
    _followed = null;
  }

  /// Parks the whole performance while the presenter looks back.
  List<ScriptParking> parkScripts() => [?_player?.park()];

  /// Another play of this animation, standing at the same stage, for a look
  /// back that leaves this one as it is.
  ///
  /// It has played nothing yet: [previousStage], [replay] or [restart] plays
  /// it. The values made with [remember] and the moments the stages were
  /// first entered come along, so what counts from them, such as a
  /// countdown, shows the same in both.
  Animator again() {
    final copy =
        Animator(
            generator,
            start: start,
            pacing: pacing,
            page: page,
            origin: _originOf,
          )
          .._startingSignals = _startingSignals
          .._stage = _stage
          .._remembered.addAll(_remembered);
    for (final (index, stage) in _stages.indexed) {
      copy._record(index).startedAt = stage.startedAt;
    }
    return copy;
  }

  /// The frame of the talk this animation starts on, such as the frame a
  /// [Playthrough] starts its chapter on, asked for when it first plays by
  /// itself; 0 without one.
  ///
  /// Wherever it plays by itself, it ticks on the frames of the talk
  /// ([timeOf] of frames counted from the talk's start), so a stage a
  /// presentation or a film at 60 frames a second reaches on the same
  /// frame sees the same moments to the microsecond.
  late final int origin = _originOf?.call() ?? 0;
  final int Function()? _originOf;

  /// The script this animator plays.
  final ScriptGenerator generator;

  /// The page this animation turns in, when it plays a slide of a deck.
  final SlidePage? page;

  /// When next is pressed on a stage, wherever this animation plays its
  /// stages through by itself: going back, jumping, seeking and
  /// [playThrough].
  ///
  /// Everything that keeps running while a stage waits, such as a
  /// [ClockSignal] or a loop next to the script, runs on until that press,
  /// so the next stage starts from where a look at the waiting stage at
  /// that moment left the world. A next pressed by the presenter
  /// ([nextStage]) presses on the first frame of the talk at or after the
  /// animation's clock, which a presentation keeps on whole frames
  /// ([tickFrames]).
  final StagePacing pacing;

  /// The world this animation starts from, such as the start of its chapter
  /// in a [Playthrough], asked for when going back needs it.
  final Map<Signal, SignalData> Function()? start;

  final _behaviours = <Actor, ScriptHandle?>{};
  Cast? _followed;
  AnimationRef? _world;

  /// The elapsed script time, including stage speed changes.
  Duration get elapsed => _player?.now ?? _elapsed;
  Duration _elapsed = Duration.zero;

  bool get _inMain => identical(_player?.current?.key, _root);

  /// The stage the presenter is at: the index of its record in [_stages].
  int _stage = 0;

  /// The stage the script reads into: the index of the record whose block
  /// the script is in, or whose block it reaches next. Once the script has
  /// closed its last block, this is the slide's exit ([_StageRecord]).
  int _reading = 0;

  Duration _stageTime = Duration.zero;
  AnimatorResult? _lastResult;

  /// How much time of the talk the animation has played. [elapsed] is
  /// what its script plays against, which runs ahead of or behind it once a
  /// stage played at another speed ([StudioSetting.speed]).
  Duration _now = Duration.zero;

  /// How fast [elapsed] runs in the tick being played.
  double _pace = 1;

  Map<Signal, SignalData>? _startingSignals;

  /// One record per stage, by stage, and after the last one the record of
  /// the slide's exit once the script has played it.
  final _stages = <_StageRecord>[];

  final _remembered = <Object?>[];
  int _rememberIndex = 0;

  /// Every key this play of the script has reached.
  final _claimed = <String>{};

  /// The record of [stage], made when first asked for.
  _StageRecord _record(int stage) {
    while (_stages.length <= stage) {
      _stages.add(_StageRecord());
    }
    return _stages[stage];
  }

  /// The stage the animation is at, counting from 0.
  int get stage => _stage;

  /// The scope the script itself plays in ([AnimationRef.scope]): its
  /// slide's id, or the empty scope when it plays no slide.
  String get _rootScope => page?.slide.id ?? "";

  /// Claims [key] for this play of the script.
  ///
  /// Throws a [StateError] naming the key when the play reached it before:
  /// two stages or beats of one name in one scope.
  void claim(String key) {
    if (_claimed.add(key)) return;
    throw StateError(
      'The key "$key" is reached twice in one play of the script. Give '
      "each stage and beat of one scope its own name; rounds of a named "
      "loop are scopes of their own.",
    );
  }

  /// Enters the stage block [name] that [ref] makes ([StageExtension.stage])
  /// and returns its key.
  ///
  /// Throws a [StateError] when the block is not at the top level of the
  /// script, such as inside another stage block, a loop or a thread beside
  /// the script, and when the key was reached before.
  String enterStage(AnimationRef ref, String name) {
    final root = _rootScope;
    final scope = ref.scope;
    if (scope != root || !_inMain) {
      final where = scope == root ? "a thread beside the script" : '"$scope"';
      throw StateError(
        'The stage "$name" opens inside $where. Stage blocks follow one '
        "another at the top of a slide's script.",
      );
    }
    final key = ScriptKey.scoped(root, name);
    claim(key);
    _record(_reading).key = key;
    _cue(ref, key, StudioKind.stage);
    return key;
  }

  /// Tells the presentation of [ref] that [key], of [kind], starts [after]
  /// the moment the next step starts, on its own clock ([Presentor.cue]).
  void _cue(
    AnimationRef? ref,
    String key,
    StudioKind kind, {
    Duration after = Duration.zero,
  }) => ref?.presentor.cue(key, kind, _now - _nextStart - after);

  /// When the step after this one starts, in time of the talk.
  Duration get _nextStart =>
      _now - (_elapsed - (_player?.now ?? _elapsed)).at(_pace);

  /// How fast what starts now plays: at the speed of the stage while its
  /// script plays, and as written once it is at rest.
  double _paceAhead(Signals signals) =>
      _inMain || _lastResult is Running ? _speedOf(signals, _stage) : 1;

  /// How many times as fast as written the [Overrides] in [signals] plays
  /// [stage].
  double _speedOf(Signals signals, int stage) {
    final key = _record(stage).key;
    if (key == null) return 1;
    return signals.overrides.valueOf<double>(StudioSetting.speed, key) ?? 1;
  }

  /// Records that the beat [key] starts now, in the stage being played,
  /// after it waited for [wait], lasting [length], with its [marks] at their times in it, by key, and
  /// the sound kinds it hits by the key of the cue each plays at; and cues
  /// its start, its marks and its end. The times are those of the script;
  /// they are recorded and cued as the talk plays them, at the speed of the
  /// stage.
  ///
  /// Throws a [StateError] when the key was reached before.
  VoidCallback beginBeat(
    String key, {
    required Duration length,
    Duration wait = Duration.zero,
    Map<String, Duration> marks = const {},
    Map<String, SoundKind> sounds = const {},
  }) {
    claim(key);
    final stage = _record(_stage);
    final world = _world;
    final speed = world == null ? 1.0 : _paceAhead(world.signals);
    final beat = ScriptBeat(
      key: key,
      start: _nextStart - _timeAt(stage.pressFrame ?? 0),
      length: length.at(speed),
      wait: wait.at(speed),
      marks: {
        for (final MapEntry(key: mark, :value) in marks.entries)
          mark: value.at(speed),
      },
      sounds: sounds,
      speed: speed,
    );
    final index = stage.beats.length;
    final started = _nextStart;
    stage.beats.add(beat);
    for (final cue in beat.cues) {
      _cue(_world, cue.key, cue.kind, after: cue.at);
    }
    return () {
      final played = _nextStart - started;
      if (played >= beat.length) return;
      final cancelled = {
        for (final cue in beat.cues)
          if (cue.at > played) cue.key,
      };
      stage.beats[index] = ScriptBeat(
        key: key,
        start: beat.start,
        length: played,
        wait: beat.wait,
        marks: Map.of(beat.marks)
          ..removeWhere((key, _) => cancelled.contains(key)),
        sounds: Map.of(beat.sounds)
          ..removeWhere((key, _) => cancelled.contains(key)),
        speed: speed,
        cut: true,
      );
      world?.presentor.withdraw(this, cancelled);
    };
  }

  /// How long the [Overrides] in [signals] holds [stage], or `null` without a
  /// hold for its key.
  Duration? _holdOf(Signals signals, int stage) {
    final key = _record(stage).key;
    return key == null
        ? null
        : signals.overrides.valueOf(StudioSetting.hold, key);
  }

  /// How many frames [stage], which came to rest after [rest] frames,
  /// stays up when it plays by itself, as [pacing] says.
  int _lengthOf(Signals signals, int stage, int rest) => pacing.pressAt(
    rest: rest,
    hold: _holdOf(signals, stage),
    planned: _record(stage).plan,
  );

  /// Adds [note] to the stage the script is playing, as [AnimationRef.say].
  void say(String note, {bool secret = false}) => _record(
    _reading,
  ).notes.add(ScriptNote(note, at: _stageTime, secret: secret));

  /// Plans [time] for the stage the script is playing, as
  /// [AnimationRef.plan].
  // ignore: use_setters_to_change_properties
  void plan(Duration time) => _record(_reading).plan = time;

  /// Marks that the stage the script is playing plants or pays off
  /// [thread], as [AnimationRef.plant] and [AnimationRef.payOff].
  void mark(String thread, {required bool payoff}) {
    final stage = _record(_reading);
    (payoff ? stage.payoffs : stage.plants).add(thread);
  }

  /// The speaker notes of [stage] that the script has reached so far, in the
  /// order they were said.
  List<String> notesAt(int stage) => [
    if (stage < _stages.length)
      for (final note in _stages[stage].notes) note.text,
  ];

  /// Plays this animation through every stage to its end and returns the
  /// notes, the plan and the duration of each stage.
  ///
  /// It plays a frame at a time on the frame grid ([onFrame]), so each
  /// stage has its duration and each note the moment it is said, from the
  /// start of its stage; a stage that still plays at [limit] throws, as in
  /// [finishStage]. Between stages it plays on until next is pressed as
  /// [pacing] says, a whole number of frames after the stage began; a
  /// duration counts only until the stage waits.
  ///
  /// What the script plays after its last stage block, while the slide
  /// leaves, is the slide's exit: the last step carries it as
  /// [ScriptStep.exit], timed on the clock of the last stage, and folds
  /// what it says, plans, plants, pays off, moves and starts into the
  /// last stage.
  ///
  /// [onRest] is called once per stage, when the signals show the stage as
  /// [skipTo] shows it: at its end, before next is pressed for the stage
  /// after it.
  List<ScriptStep> playThrough(
    AnimationRef ref, {
    Duration limit = maxStageTime,
    void Function()? onRest,
  }) {
    late List<ScriptStep> steps;
    playingThrough(
      ref,
      limit: limit,
      onRest: onRest,
      onEnd: (played) => steps = played,
    ).play();
    return steps;
  }

  /// Plays as [playThrough] does, a frame per step of the result, so
  /// whoever reads it can stop between two frames and go on later. [onEnd]
  /// is called with what [playThrough] returns.
  Iterable<void> playingThrough(
    AnimationRef ref, {
    required void Function(List<ScriptStep> steps) onEnd,
    Duration limit = maxStageTime,
    void Function()? onRest,
  }) sync* {
    Iterable<void> playStage() sync* {
      final before = ref.signals.debugValues;
      yield* _finishing(ref, limit: limit);
      _record(_stage)
        ..restFrames = stageFrames
        ..moves = _moved(ref.signals, before);
      if (_lastResult is Waiting) onRest?.call();
    }

    yield* playStage();
    while (_lastResult is Waiting) {
      yield* _holdingAndPressingNext(ref);
      yield* playStage();
    }
    // A slide without a script has one stage, keyed by the slide, which
    // [skipTo] shows at the end of the script.
    if (_reading < 1) {
      onRest?.call();
      _record(0).key ??= page?.slide.id;
    }
    final count = _reading < 1 ? 1 : _reading;
    final exit = count < _stages.length ? _stages[count] : null;
    onEnd([
      for (var stage = 0; stage < count; stage++)
        _stepOf(ref.signals, stage, exit: stage == count - 1 ? exit : null),
    ]);
    releaseScripts();
  }

  /// The step of [stage] as it played, with the slide's [exit], the part
  /// of the script after its last stage block, when [stage] is the last.
  ///
  /// The exit plays when next is pressed on the last stage, so it becomes
  /// the step's [ScriptStep.exit], with its beats and notes moved onto the
  /// clock of the stage, and what it says, plans, plants, pays off, moves
  /// and starts is folded into the step.
  ScriptStep _stepOf(Signals signals, int stage, {_StageRecord? exit}) {
    final record = _stages[stage];
    final rest = record.restFrames!;
    final phase = exit == null ? null : _exitOf(record, exit);
    return ScriptStep(
      notes: [...record.notes, ...?phase?.notes],
      restFrames: rest,
      moves: [
        ...{...record.moves, ...?phase?.moves},
      ]..sort(),
      plants: [...record.plants, ...?exit?.plants],
      payoffs: [...record.payoffs, ...?exit?.payoffs],
      planned: exit?.plan ?? record.plan,
      key: record.key,
      origin: origin,
      startFrame: record.pressFrame ?? 0,
      lengthFrames: _lengthOf(signals, stage, rest),
      hold: _holdOf(signals, stage),
      speed: _speedOf(signals, stage),
      beats: [...record.beats, ...?phase?.beats],
      exit: phase,
    );
  }

  /// The slide's [exit] after the last stage, [last], on the clock of that
  /// stage: from the press that started [last].
  ScriptExit _exitOf(_StageRecord last, _StageRecord exit) {
    final press = exit.pressFrame!;
    final start = _timeAt(press) - _timeAt(last.pressFrame ?? 0);
    return ScriptExit(
      start: start,
      duration: _timeAt(press + (exit.restFrames ?? 0)) - _timeAt(press),
      notes: [
        for (final note in exit.notes)
          ScriptNote(note.text, at: start + note.at, secret: note.secret),
      ],
      beats: [
        for (final beat in exit.beats)
          ScriptBeat(
            key: beat.key,
            start: start + beat.start,
            length: beat.length,
            wait: beat.wait,
            marks: beat.marks,
            sounds: beat.sounds,
            speed: beat.speed,
            cut: beat.cut,
          ),
      ],
      moves: [...exit.moves]..sort(),
    );
  }

  /// The labelled signals of [signals] whose value differs from [before],
  /// with numbers in their labels folded into a family, such as
  /// `packet_*_x` for `packet_3_x` and `packet_4_x`.
  static List<String> _moved(Signals signals, Map<Signal, Object?> before) => {
    for (final MapEntry(key: signal, :value) in signals.debugValues.entries)
      if (signal.debugLabel case final label?
          when value !=
              (before.containsKey(signal)
                  ? before[signal]
                  : signals.initialData(signal).value))
        label.replaceAll(RegExp("[0-9]+"), "*"),
  }.toList();

  /// Whether neither a script nor a running clock needs another tick.
  bool isSettled(Signals signals) =>
      _lastResult != null &&
      !signals.hasRunningClocks &&
      !(_player?.isActive ?? false);

  /// Whether the script waits for the presenter to press next: a stage
  /// has played to the end of its stage block, or the script has ended and
  /// the slide stays up until next.
  bool get waitsForInput => _lastResult is Waiting || _lastResult is Finished;

  /// How long the current stage has played since next was pressed for it,
  /// or since the slide started for the first stage.
  ///
  /// After skipping to the end of a stage, as going back a stage does, it
  /// is how long the stage took to play.
  Duration get stageTime => _stageTime;

  /// How much time of the talk this animation has played, whatever the speed
  /// of its stages.
  Duration get talkTime => _now;

  /// When the stage the script is playing began, in [Presentor.visitTime].
  ///
  /// A stage begins when it is first entered: the first one when the slide
  /// starts, a later one when next is pressed for it or it is skipped to.
  /// Replaying the script, as going back a stage does, gives every stage
  /// the start it had, so anything timed from it, such as a computed signal
  /// of `presentor.visitTime - stageStartedAt`, looks the same as before. Going
  /// back forgets the stages after the one it lands on, so entering one of
  /// them again begins it anew.
  Duration get stageStartedAt {
    final scriptStage = _reading < _stage ? _reading : _stage;
    return _stages[scriptStage].startedAt!;
  }

  /// Closes the stage block whose body the script has just played, and
  /// returns its stage, counting from 0: the script reads on into the
  /// stage after it, which the presenter reaches by pressing next on it.
  int closeStage() => _reading++;

  /// How many stage blocks the script has closed in this play of it.
  int get closedStages => _reading;

  /// Cancels a detached play of [script].
  void cancel(Script script) => _player?.cancelFork(script);

  /// Returns the value [create] made when this point of the animation first
  /// ran.
  ///
  /// Calls are matched by their order since the animation started, so the
  /// replay after going back a stage gets the values of the first run. Use
  /// it for state that must outlive rewinding, such as when a countdown
  /// started.
  T remember<T>(T Function() create) {
    final index = _rememberIndex++;
    if (index < _remembered.length) return _remembered[index] as T;

    final value = create();
    _remembered.add(value);
    return value;
  }

  /// Advances the stage and every actor on the same script clock.
  AnimatorResult tick(AnimationRef ref, Duration deltaTime) {
    _pace = _lastResult is Running ? _speedOf(ref.signals, _stage) : 1;
    final played = deltaTime.at(1 / _pace);
    _elapsed += played;
    _now += deltaTime;
    _stageTime += deltaTime;
    if (start == null) _startingSignals ??= ref.signals.clone();
    ref.signals.tick(played);
    _record(0).startedAt ??= ref.presentor.visitTime;
    _world = ref;
    final root = ref.inScope(_rootScope);
    final player = _player ??= ScriptPlayer(
      root.signals,
      stage: root,
      peers: root.presentor.stagePeersOf(this),
      onStep: () => _followCast(root),
    );
    if (_main == null) {
      player.advance(_elapsed);
      root.presentor.followStageScripts(player);
      _main = player.play(steps(() => generator(root)), key: _root);
    } else {
      _followCast(root);
      player.advance(_elapsed);
    }
    return _lastResult = switch (_main!.status) {
      ScriptStatus.running ||
      ScriptStatus.paused => _reading > _stage ? Waiting() : Running(),
      _ => Finished(),
    };
  }

  void _followCast(AnimationRef ref) {
    final onStage = ref.signals.read(Cast.onStage);
    if (identical(onStage, _followed)) return;
    _followed = onStage;
    final cast = onStage.actors;
    _behaviours.removeWhere((actor, handle) {
      if (cast.contains(actor)) return false;
      if (handle != null) {
        handle.cancel();
        final scope = actorScope(actor);
        _claimed.removeWhere((key) => ScriptKey.isWithin(key, scope));
      }
      return true;
    });
    for (final actor in cast) {
      if (_behaviours.containsKey(actor)) continue;
      final scope = ref.inScope(actorScope(actor));
      final body = actor.behaviour(scope);
      if (body != null) ScriptKey.check(actor.name, "actor name");
      _behaviours[actor] = body == null
          ? null
          : _player!.play(ScopedScript(scope, steps(() => body)), key: actor);
    }
  }

  /// The scope the behaviour of [actor] plays in: `@` and its name, such as
  /// `@queue`, so the beats of its behaviour have keys such as
  /// `@queue/drop#4/fall` in every slide it plays in.
  ///
  /// An actor that plays a behaviour needs a name that can be part of a
  /// key ([ScriptKey.check]), unique among the actors on stage with it.
  static String actorScope(Actor actor) => ScriptKey.actor(actor.name);

  static final _spinWarnings = <String>{};

  /// Forgets which threads were warned about, so a test sees every
  /// warning again.
  @visibleForTesting
  static void debugForgetSpinWarnings() => _spinWarnings.clear();

  /// Warns once for a generator that never lets the clock advance.
  @internal
  void warnSpinning(ScriptHandle handle) {
    if (kReleaseMode) return;
    final page = this.page;
    final where = page == null
        ? "an animation"
        : "slide ${page.index + 1} (${page.slide.id})";
    final key = handle.key;
    final who = key is Actor
        ? 'the behaviour of actor "${key.name}"'
        : identical(key, _root)
        ? "the script"
        : "a thread started by ${key.runtimeType}";
    if (!_spinWarnings.add(key is Actor ? who : "$who in $where")) return;
    final message =
        "Presentor: $who in $where played 1000 steps in one frame without time passing. "
        "Check waitUntil. A step that ends a wait can repeat in the same frame. Wait only while the condition is false, or yield nextFrame.";
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: message,
        library: "presentor",
        context: ErrorDescription("while playing a frame of an animation"),
      ),
    );
  }

  /// Moves to the next stage, playing the current one to its end first when it still animates.
  /// | The next stage begins on the first frame of the talk at or after
  /// | the press ([origin]), so every stage begins on the frame grid.
  /// | Returns whether the animation goes on after it.
  bool nextStage(AnimationRef ref) {
    // While the stage still animates, next plays it to its end first.
    var result = tick(ref, Duration.zero);
    if (result is Running) return _finish(ref) is! Finished;

    final press = _timeAt(_frameFrom(_now));
    if (press > _now) tick(ref, press - _now);
    _startStage(ref, _stage + 1);

    result = tick(ref, Duration.zero);
    return result is! Finished;
  }

  void _startStage(AnimationRef ref, int stage) {
    _stage = stage;
    _stageTime = Duration.zero;
    for (var index = 0; index <= stage; index++) {
      _record(index).startedAt ??= ref.presentor.visitTime;
    }
    _record(stage).pressFrame = _frameFrom(_now);
  }

  void _forgetStagesAfter(int stage) {
    if (_stages.length > stage + 1) _stages.length = stage + 1;
  }

  // Returns true if the stage was changed.
  /// Moves back one stage by replaying the script to the end of the stage before.
  /// | Returns false on the first stage, where there is nothing to go back to.
  bool previousStage(AnimationRef ref) {
    if (_stage == 0) return false;
    _stage--;
    _forgetStagesAfter(_stage);

    // Going back in time is a bit tricky.
    // It is much easier to reset the signals their original value and reset the factories.
    // Then forward the animation until we are waiting again.
    replay(ref);
    return true;
  }

  /// Restores the signals to the start of this animation and plays it again
  /// to the end of the current stage, as [skipTo] plays.
  void replay(AnimationRef ref) {
    _restart(ref);
    _replayTo(ref, _stage);
  }

  /// Plays the script from its start through every stage up to [stage],
  /// each to its end, with next pressed as [pacing] says.
  void _replayTo(AnimationRef ref, int stage) {
    _pressingOnTo(ref, stage).play();
    if (_stage == stage) _finish(ref);
  }

  /// Plays the script from its start to the moment next is pressed for
  /// [stage]: every stage before it to its end and on until next is
  /// pressed as [pacing] says. Stops early at a stage that does not wait
  /// for input.
  Iterable<void> _pressingOnTo(AnimationRef ref, int stage) sync* {
    _startStage(ref, 0);
    while (_stage < stage) {
      yield* _finishing(ref);
      if (_lastResult is! Waiting) return;
      yield* _holdingAndPressingNext(ref);
    }
  }

  /// Plays the stage that came to rest on while the presenter talks, then
  /// starts the stage after it, as pressing next does: until the press
  /// [pacing] gives it.
  ///
  /// Next is pressed a whole number of frames after the stage began, on
  /// the talk's frame grid ([origin]), where a presentation and a film
  /// press it. The clock never runs back at a press.
  ///
  /// [length] is how many frames the stage stays up, or null to work it out
  /// from the moment shown, when that is where the stage came to rest.
  Iterable<void> _holdingAndPressingNext(
    AnimationRef ref, {
    int? length,
  }) sync* {
    final press = _momentOf(
      _stage,
      length ?? _lengthOf(ref.signals, _stage, stageFrames),
    );
    final began = _momentOf(_stage, 0);
    yield* _playingStage(
      ref,
      until: press - began,
      throughWait: true,
      resume: true,
    );
    // A stage that settled early changes nothing while it waits, so its
    // clock runs on to the press without playing.
    if (_now < press) {
      _elapsed += press - _now;
      _player?.advance(_elapsed);
      _now = press;
    }
    _startStage(ref, _stage + 1);
  }

  /// The moment [frames] frames after [stage] began, in time of the talk: on
  /// that frame of the talk ([origin]), since every stage begins on one.
  Duration _momentOf(int stage, int frames) =>
      _timeAt((_record(stage).pressFrame ?? 0) + frames);

  /// The moment of [frame] frames after this animation's start, on the
  /// talk's frame grid ([origin]).
  Duration _timeAt(int frame) => timeOf(origin + frame) - timeOf(origin);

  /// The first frame on the talk's frame grid ([origin]) at or after
  /// [time], both counted from this animation's start.
  int _frameFrom(Duration time) =>
      ((timeOf(origin) + time).inMicroseconds * framesPerSecond + 999999) ~/
          1000000 -
      origin;

  /// How many whole frames of the talk the current stage has played since
  /// its press.
  int get stageFrames => _frameFrom(_now) - (_record(_stage).pressFrame ?? 0);

  /// Plays [frames] whole frames of the talk on, as [tick] does: what a
  /// presentation plays, so its clock stays on the talk's frame grid
  /// ([origin]) and a stage pressed live begins on a frame of it.
  AnimatorResult tickFrames(AnimationRef ref, int frames) {
    final to = _timeAt(_frameFrom(_now) + frames);
    return tick(ref, to - _now);
  }

  /// The first moment on the talk's frame grid ([origin]) after [time],
  /// counted from this animation's start.
  Duration _frameAfter(Duration time) {
    final talk = timeOf(origin);
    return frameAfter(talk + time) - talk;
  }

  /// Plays the current stage to its end, as [finishStage], and returns
  /// whether the script waits for input or ended.
  AnimatorResult _finish(AnimationRef ref) {
    finishStage(ref);
    return _lastResult!;
  }

  /// Puts the signals and the script back to where this animation started,
  /// before its first stage has played. Values made with [remember] stay.
  void restart(AnimationRef ref) {
    _restart(ref);
    _stage = 0;
  }

  void _restart(AnimationRef ref) {
    releaseScripts();
    final world = start?.call() ?? _startingSignals;
    if (world != null) ref.signals.patchAll(world);
    _lastResult = null;
    _elapsed = Duration.zero;
    _now = Duration.zero;
    _stageTime = Duration.zero;
    _reading = 0;
    _rememberIndex = 0;
    for (final stage in _stages) {
      stage.forget();
    }
    _claimed.clear();
  }

  /// Shows [stage] as it was [time] after it began, by playing this
  /// animation again from its start: every earlier stage to its end and on
  /// until its press ([pacing]), then [stage] a frame at a time. [time] is
  /// played as its nearest whole frame ([frameOf]) of the talk after the
  /// press ([origin]).
  ///
  /// Like going back a stage, this restores the signals the animation
  /// started with and runs the script again, so values made with
  /// [remember] stay, but anything else the script does besides setting
  /// signals happens again. When [stage] waits for input before [time],
  /// whatever plays next to the script, such as a loop in the background,
  /// and every [ClockSignal] that runs play on to [time], the way they do
  /// while the presenter talks.
  void seek(AnimationRef ref, {required int stage, required Duration time}) =>
      seeking(ref, stage: stage, time: time).play();

  /// Shows what [seek] shows, a frame per step of the result, so whoever
  /// reads it can stop between two frames and go on later.
  Iterable<void> seeking(
    AnimationRef ref, {
    required int stage,
    required Duration time,
  }) sync* {
    _restart(ref);
    _forgetStagesAfter(stage);
    yield* _pressingOnTo(ref, stage);
    _startStage(ref, stage);
    yield* _playingStage(ref, until: _sinceStage(time), throughWait: true);
  }

  /// [time] after the stage began, as the nearest whole frame of the
  /// talk's frame grid ([origin]).
  Duration _sinceStage(Duration time) =>
      _momentOf(_stage, frameOf(time)) - _momentOf(_stage, 0);

  /// How many frames an animation plays a second.
  ///
  /// Stage lengths, rests and presses are whole frames, counted from a
  /// start, and become time only through [timeOf], so a play, a
  /// presentation and a film press next on the same frame however many
  /// stages came before.
  static const framesPerSecond = 60;

  /// The moment [frame] frames after a start: the whole microsecond at or
  /// below [frame] sixtieths of a second, where a presentation or a film
  /// at 60 frames a second ticks.
  static Duration timeOf(int frame) =>
      Duration(microseconds: frame * 1000000 ~/ framesPerSecond);

  /// The frame nearest to [time] after a start: [timeOf] of it is [time]
  /// on the frame grid.
  static int frameOf(Duration time) =>
      (time.inMicroseconds * framesPerSecond / 1000000).round();

  /// The first moment on the frame grid after [time].
  static Duration frameAfter(Duration time) => timeOf(
    (time.inMicroseconds * framesPerSecond + framesPerSecond - 1) ~/ 1000000 +
        1,
  );

  /// [time] on the frame grid: [timeOf] the nearest frame ([frameOf]).
  ///
  /// [seek] and [playOn] tick on that grid, so moments on it are where
  /// playing on and seeking from the start agree tick for tick.
  static Duration onFrame(Duration time) => timeOf(frameOf(time));

  /// Plays the stage the last [seek] showed on to [time] after it began,
  /// from where it stands, without playing the animation again from its
  /// start. It shows what seeking to [time] shows, for a [time] no earlier
  /// than the moment shown, both as their nearest whole frame ([frameOf]),
  /// at a cost that grows with the time played on instead of with the time
  /// since the start.
  void playOn(AnimationRef ref, Duration time) => _playingStage(
    ref,
    until: _sinceStage(time),
    throughWait: true,
    resume: true,
  ).play();

  /// Plays on from the moment the last [seek] showed to [time] after next is
  /// pressed for [stage], the one shown or a later one, a frame per step of
  /// the result and without playing the animation again from its start. It shows what seeking there shows. [lengths] are how
  /// many frames each stage stays up ([ScriptStep.lengthFrames]), of which
  /// the stage shown must have played no more.
  Iterable<void> playingOnTo(
    AnimationRef ref, {
    required int stage,
    required Duration time,
    required List<int> lengths,
  }) sync* {
    if (stage == _stage) {
      yield* _playingStage(
        ref,
        until: _sinceStage(time),
        throughWait: true,
        resume: true,
      );
      return;
    }
    yield* _playingStage(ref, until: maxStageTime, resume: true);
    while (_stage < stage && _lastResult is Waiting) {
      yield* _holdingAndPressingNext(ref, length: lengths[_stage]);
      if (_stage < stage) yield* _finishing(ref);
    }
    if (_stage < stage) _startStage(ref, stage);
    yield* _playingStage(ref, until: _sinceStage(time), throughWait: true);
  }

  /// The longest a stage may play before it waits for input or the
  /// animation ends.
  ///
  /// Next, going back, jumping and [playThrough] play a stage to its wait
  /// however long it takes; a stage still playing at this time never comes
  /// to rest, such as a script that loops in its own thread instead of next
  /// to it, and is an error.
  static const maxStageTime = Duration(minutes: 10);

  /// Plays the current stage on, a frame at a time, until it waits for
  /// input or the animation ends, and returns how long the stage has played
  /// by then.
  ///
  /// It ticks on the frame grid ([onFrame]), or with a [frame], every
  /// whole [frame] since the stage began, to measure a stage at another
  /// frame rate.
  ///
  /// Throws a [StateError] when the stage still plays at [limit]: a stage
  /// that does not come to rest cannot be played to its end.
  ///
  /// Use it on a copy of the animation, with its own [Signals], to learn how
  /// long a stage takes without changing what is shown.
  Duration finishStage(
    AnimationRef ref, {
    Duration limit = maxStageTime,
    Duration? frame,
  }) {
    _finishing(ref, limit: limit, frame: frame).play();
    return _stageTime;
  }

  Iterable<void> _finishing(
    AnimationRef ref, {
    Duration limit = maxStageTime,
    Duration? frame,
  }) sync* {
    yield* _playingStage(ref, until: limit, frame: frame);
    if (_lastResult is Running) {
      throw StateError(
        "Stage ${_stage + 1} still plays after $limit without waiting for "
        "input or ending. Play what runs on next to the script "
        "(yield ref.loop(...)) instead of in its own thread.",
      );
    }
  }

  /// Plays the current stage a frame at a time until [until], or until it
  /// waits for input or ends. Frames end on the talk's frame grid
  /// ([origin]), or with a [frame], at its whole multiples since the stage
  /// began, so playing on from a moment ticks the way playing from the
  /// start does.
  /// With [throughWait], it plays on past the wait until it [isSettled].
  /// With [resume], it goes on from the last tick instead of starting with
  /// a tick of its own.
  Iterable<void> _playingStage(
    AnimationRef ref, {
    required Duration until,
    Duration? frame,
    bool throughWait = false,
    bool resume = false,
  }) sync* {
    var result = (resume ? _lastResult : null) ?? tick(ref, Duration.zero);
    bool playing() => switch (result) {
      Running() => true,
      Waiting() => throughWait && !isSettled(ref.signals),
      Finished() => false,
    };
    while (playing() && _stageTime < until) {
      final next = frame == null
          ? _frameAfter(_now) - _now + _stageTime
          : frame * (_stageTime.inMicroseconds ~/ frame.inMicroseconds + 1);
      result = tick(ref, (next < until ? next : until) - _stageTime);
      yield null;
    }
  }

  /// Plays this animation on to the end of [stage], as if next had been
  /// pressed on every stage on the way as [pacing] says: a frame at a
  /// time, so everything that keeps time, such as a loop next to the script,
  /// is where an audience would have seen it.
  ///
  /// Stops at the last stage when the animation ends before [stage]. Returns
  /// how many stages the animation has when it played to its end on the
  /// way, and `null` when it stopped at [stage] first.
  int? skipTo(AnimationRef ref, int stage) => _skip(ref, stage);

  /// Plays this animation on, as [skipTo], to the last point where it waits
  /// for input, with every build of that stage shown and before the
  /// animation that ends the slide. Returns how many stages the animation
  /// has.
  int skipToLastStage(AnimationRef ref) => _skip(ref, null)!;

  int? _skip(AnimationRef ref, int? stage) {
    var result = _finish(ref);
    while (result is Waiting && (stage == null || _stage < stage)) {
      _holdingAndPressingNext(ref).play();
      result = _finish(ref);
    }
    if (result is! Finished) return null;
    previousStage(ref);
    return _stage + 1;
  }
}

extension on Duration {
  /// How long this takes at [speed] times the pace.
  Duration at(double speed) => speed == 1
      ? this
      : Duration(microseconds: (inMicroseconds / speed).round());
}

extension on Iterable<void> {
  /// Plays every frame of this at once.
  void play() {
    for (final _ in this) {}
  }
}

/// What one stage of a play of the script came to: the key of its block,
/// when it began and came to rest, and what the script said, planned,
/// planted, paid off, moved and started in it.
///
/// The record after the last stage is the slide's exit: what the script
/// plays once next is pressed on its last stage, such as the slide
/// leaving, which [Animator.playThrough] folds into the last stage.
class _StageRecord {
  /// When the stage was first entered, in [Presentor.visitTime]. It outlives
  /// replays of the script, so going back gives the stage the start it had.
  Duration? startedAt;

  /// The key of the stage's block, the slide's id for the one stage of a
  /// slide without a script, or null for an animation that plays no slide.
  String? key;

  /// The frame of the talk next was pressed for the stage on, counted from
  /// the animation's start, or null for the first stage, which begins at
  /// the start.
  int? pressFrame;

  /// How many frames the stage played from its press until it came to
  /// rest.
  int? restFrames;

  final notes = <ScriptNote>[];
  Duration? plan;
  final plants = <String>[];
  final payoffs = <String>[];
  final beats = <ScriptBeat>[];
  List<String> moves = const [];

  /// Forgets what a play of the script recorded, for a replay; when the
  /// stage was first entered stays.
  void forget() {
    key = null;
    pressFrame = null;
    restFrames = null;
    notes.clear();
    plan = null;
    plants.clear();
    payoffs.clear();
    beats.clear();
    moves = const [];
  }
}

/// What one tick of an [Animator] left the animation doing.
sealed class AnimatorResult {}

/// The animation is still moving.
class Running extends AnimatorResult {}

/// The animation waits for the presenter to press next.
class Waiting extends AnimatorResult {}

/// The script has ended.
class Finished extends AnimatorResult {}
