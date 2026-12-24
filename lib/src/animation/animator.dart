import "dart:core";

import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";

/// The script of an animation: a function that yields what to perform, step by step, given access to the presentation through [AnimationRef].
typedef AnimationGenerator = Iterable<Performer> Function(AnimationRef ref);

/// A reference object that connects animation code to the presentation system.
///
/// AnimationRef provides access to the current state of the presentation
/// and methods to modify signals or create new animations. It serves as
/// the bridge between animation definitions and the actual execution environment.
///
/// Used primarily within Slide.animation methods to:
/// - Set signal values directly
/// - Create new animations using Choreographers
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
  /// round, such as `Launch/liftoff/pulse#3`. What a choreographer starts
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

  /// Stops the thread that [factory] started, such as a loop playing next to the script.
  void cancel(PerformerFactory factory) {
    animator.cancel(factory);
  }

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
  /// stage; [SlideScript.script] reads them all.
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

  /// To make sure that you can use `yield*` with this. We make it a sequence which will just flatten the result.
  SequencePerformerFactory call(Choreographer choreographer) {
    return SequencePerformerFactory(performers: [choreographer.generate(this)]);
  }

  /// The page of the slide this script plays.
  SlidePage get page =>
      animator.page ??
      (throw StateError("This script plays no slide, so it has no page"));
}

/// The core animation execution engine responsible for running animations.
///
/// Animator manages the lifecycle of animations, including:
/// - Tracking animation progress through time
/// - Managing animation stages for navigation
/// - Handling state for rewinding/fast-forwarding animations
/// - Processing different types of performers
/// - Maintaining animation state through "factories"
///
/// It maintains a separation between animation definition and execution,
/// allowing animations to be designed declaratively but run imperatively.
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

  /// A player for a script that the thread being played starts, on the
  /// signals of [ref]. The thread owns it: it is let go when the thread
  /// ends, is cancelled or plays again from the start.
  @internal
  ScriptPlayer openScripts(AnimationRef ref) {
    final player = ScriptPlayer(
      ref.signals,
      peers: ref.presentor.stagePeersOf(this),
    );
    ref.presentor.followStageScripts(player);
    (_playing ?? _factories[null])!.scripts.add(player);
    return player;
  }

  /// The players of the scripts it plays now, made with [openScripts].
  @internal
  Iterable<ScriptPlayer> get openPlayers => [
    for (final thread in _factories.values) ...thread.scripts,
  ];

  /// Lets go of [player], made with [openScripts], once its script ended.
  @internal
  void closeScripts(ScriptPlayer player) {
    for (final thread in _factories.values) {
      thread.scripts.remove(player);
    }
    player.dispose();
  }

  /// Cancels every script this animation plays, for when it is left. What
  /// the scripts wrote stays, and their bindings are lifted.
  void releaseScripts() {
    for (final thread in _factories.values) {
      thread.release();
    }
  }

  /// Sets aside every script this animation plays, with its bindings, until
  /// what comes back is resumed.
  List<ScriptParking> parkScripts() => [
    for (final thread in _factories.values)
      for (final player in thread.scripts) player.park(),
  ];

  /// Takes the thread that [factory] started out of play.
  void _drop(PerformerFactory? factory) =>
      _factories.remove(factory)?.release();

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
  final AnimationGenerator generator;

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

  /// Every thread that plays, by the factory that started it: the script
  /// itself under null, first, then the others in the order they started.
  final _factories = <PerformerFactory?, _Thread>{};

  /// The thread of the behaviour of every actor on stage, or null for an
  /// actor that has none.
  final _behaviours = <Actor, PerformerFactory?>{};

  /// The cast whose behaviours play.
  Cast? _followed;

  /// The clock the timed performers of this animation play against.
  late final AnimatorTime animatorTime = AnimatorTime._(this);

  /// What the tick being played plays on, or null before the first tick.
  AnimationRef? _world;

  /// The thread whose step is being played.
  _Thread? _playing;

  /// The threads whose last step left them waiting for a [Milestone], in
  /// the order they came to wait.
  final _waiting = <_Thread>{};

  /// The threads a wait of which ended after their turn in this tick, in
  /// the order the waits ended. They play on within the tick.
  final _woken = <_Thread>{};

  /// [Signals.revision] when the animator last looked at what the threads
  /// wait for, and when it last looked at the cast, or null before it ever
  /// did.
  int? _noticed;
  int? _castSeen;

  /// The number of the tick being played, and how many turns it gave to
  /// threads whose wait another thread ended.
  int _tick = 0;
  int _wakes = 0;

  /// The stage the presenter is at: the index of its record in [_stages].
  int _stage = 0;

  /// The stage the script reads into: the index of the record whose block
  /// the script is in, or whose block it reaches next. Once the script has
  /// closed its last block, this is the slide's exit ([_StageRecord]).
  int _reading = 0;

  Duration _stageTime = Duration.zero;
  AnimatorResult? _lastResult;

  /// How much time of the talk the animation has played. [animatorTime] is
  /// what its script plays against, which runs ahead of or behind it once a
  /// stage played at another speed ([StudioSetting.speed]).
  Duration _now = Duration.zero;

  /// How fast [animatorTime] runs in the tick being played.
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
    if (scope != root || _playing?.key != null) {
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
      _now -
      (animatorTime.steady(animatorTime.elapsed) -
              animatorTime.steady(animatorTime.nextStart))
          .at(_pace);

  /// How fast what starts now plays: at the speed of the stage while its
  /// script plays, and as written once it is at rest.
  double _paceAhead(Signals signals) =>
      _playing?.key == null || _lastResult is Running
      ? _speedOf(signals, _stage)
      : 1;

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
  void beginBeat(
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
    stage.beats.add(beat);
    for (final cue in beat.cues) {
      _cue(_world, cue.key, cue.kind, after: cue.at);
    }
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

  /// Whether ticking on would change nothing in [signals], the signals this
  /// animation plays on: at the last tick the script waited for input or
  /// had ended, nothing played next to it but scripts that wait for a signal
  /// ([DormantPerformer]), and no [ClockSignal] runs, since
  /// every tick runs the clocks on as well.
  bool isSettled(Signals signals) =>
      !signals.hasRunningClocks &&
      switch (_lastResult) {
        Waiting() || Finished() => _factories.values.every(
          (thread) => thread.key == null || thread.isDormant,
        ),
        Running() => _factories.values.every((thread) => thread.isDormant),
        null => false,
      };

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

  /// Stops the thread that [factory] started.
  void cancel(PerformerFactory factory) => _drop(factory);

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

  /// Plays the animation on by [deltaTime].
  ///
  /// Every timed step that ends within this time is played to its end, and
  /// the step after it starts at the exact moment it ended, so chains of
  /// steps keep their timing whatever the frame rate. Each bare frame a
  /// script yields still takes a tick of its own.
  ///
  /// Computed signals play on by the same time first, so whatever plays the
  /// animation, live or headless, plays them with it.
  ///
  /// The script plays first, then every thread next to it in the order
  /// they started. A thread that waits for the world to get somewhere
  /// ([AnimatorTime.reachedAt]) does not wait for its next turn: when a
  /// step of any thread gets the world there, the wait ends at the moment
  /// of that step, and its thread plays on from that moment within this
  /// tick, after the turn of the thread that ended it. So a hand over from
  /// one thread to another through a signal takes no time at any frame
  /// rate, whichever of the two plays first. What only the tick moves, such
  /// as a clock, gets there at the time of the tick.
  ///
  /// Threads that keep ending each other's waits without any time passing
  /// would never end a tick, so a tick gives at most a thousand such turns;
  /// a wait that ends after those plays on in the next tick, still from the
  /// moment it ended.
  ///
  /// [deltaTime] is time of the talk. A stage that plays at another speed
  /// ([StudioSetting.speed]) plays more or less of its script in it, until
  /// it comes to rest.
  AnimatorResult tick(AnimationRef ref, Duration deltaTime) {
    _pace = _lastResult is Running ? _speedOf(ref.signals, _stage) : 1;
    final played = deltaTime.at(1 / _pace);
    animatorTime.elapsed += played;
    _now += deltaTime;
    _stageTime += deltaTime;

    if (start == null) _startingSignals ??= ref.signals.clone();
    ref.signals.tick(played);
    _record(0).startedAt ??= ref.presentor.visitTime;

    _world = ref;
    _tick++;
    _wakes = 0;
    final script = _factories.putIfAbsent(
      null,
      () => _Thread(null, generator(ref.inScope(_rootScope)).iterator),
    );

    // What changed since the script last played, such as a clock that ran
    // on or an actor a thread next to it brought on stage, changed at the
    // time of this tick.
    _playing = script;
    _notice(ref, animatorTime.elapsed);
    _play(script, ref);
    _playBackgroundThreads(ref);

    return _lastResult!;
  }

  /// Looks at the world after the thread being played may have changed it
  /// at [moment]: ends every wait whose [Milestone] the world has reached,
  /// at [moment], and when the script is the one that plays, follows the
  /// cast. A thread whose wait ends after its turn in this tick is played
  /// on within it ([_play]).
  ///
  /// It looks after everything that can change the world, so a milestone
  /// that is reached now was reached by what happened since the last look.
  void _notice(AnimationRef ref, Duration bentMoment) {
    final moment = animatorTime.steady(bentMoment);
    final byScript = _playing?.key == null;
    if (_waiting.isEmpty && !byScript) return;

    final revision = ref.signals.revision;
    if (byScript && revision != _castSeen) {
      _castSeen = revision;
      _followCast(ref, moment);
    }
    if (_waiting.isEmpty || revision == _noticed) return;
    _noticed = revision;

    _waiting.removeWhere((thread) => !_plays(thread));
    for (final thread in _waiting) {
      for (final milestone in thread.milestones) {
        if (milestone._reachedAt != null || !milestone.reached()) continue;
        milestone._reachedAt = moment;
        if (thread.turn == _tick) _woken.add(thread);
      }
    }
  }

  /// Notes that the thread being played waits for [milestone].
  void _await(Milestone milestone) {
    final thread = _playing;
    if (thread == null) return;
    thread.milestones.add(milestone);
    _waiting.add(thread);
  }

  /// Whether [thread] still plays: it has not ended, been cancelled or
  /// been started again.
  bool _plays(_Thread thread) => identical(_factories[thread.key], thread);

  /// Starts the behaviour of every actor that came on stage, from [moment],
  /// and ends the behaviour of every actor that left ([Actor.behaviour]).
  ///
  /// The animator follows the cast after every step of the script, so an
  /// actor the script brings on stage starts at the moment of that step,
  /// and at the start of every tick, for an actor another thread brought on
  /// stage in the tick before.
  void _followCast(AnimationRef ref, Duration moment) {
    final onStage = ref.signals.read(Cast.onStage);
    if (identical(onStage, _followed)) return;
    _followed = onStage;

    final cast = onStage.actors;
    _behaviours.removeWhere((actor, thread) {
      if (cast.contains(actor)) return false;
      if (thread == null) return true;
      _drop(thread);
      final scope = actorScope(actor);
      _claimed.removeWhere((key) => ScriptKey.isWithin(key, scope));
      return true;
    });
    for (final actor in cast) {
      if (_behaviours.containsKey(actor)) continue;
      final script = actor.behaviour(ref.inScope(actorScope(actor)));
      if (script != null) ScriptKey.check(actor.name, "actor name");
      final thread = script == null ? null : _Behaviour(script);
      _behaviours[actor] = thread;
      if (thread != null) {
        _factories[thread] = _Thread(thread, thread.iterator, start: moment);
      }
    }
  }

  /// The scope the behaviour of [actor] plays in: `@` and its name, such as
  /// `@queue`, so the beats of its behaviour have keys such as
  /// `@queue/drop#4/fall` in every slide it plays in.
  ///
  /// An actor that plays a behaviour needs a name that can be part of a
  /// key ([ScriptKey.check]), unique among the actors on stage with it.
  static String actorScope(Actor actor) => ScriptKey.actor(actor.name);

  /// Plays every thread next to the main one, including the threads they
  /// start during this tick, which play from this tick on, as threads the
  /// main one starts do. A thread cancelled during the tick stops at once.
  void _playBackgroundThreads(AnimationRef ref) {
    final played = <PerformerFactory>{};
    while (true) {
      final waiting = [
        for (final MapEntry(:key, :value) in _factories.entries)
          if (key != null && !played.contains(key)) (key, value),
      ];
      if (waiting.isEmpty) return;
      for (final (factory, thread) in waiting) {
        played.add(factory);
        if (_plays(thread)) _play(thread, ref);
      }
    }
  }

  /// Gives [thread] its turn in this tick, then plays on every thread
  /// whose wait a step ended after its own turn, and the threads those
  /// wake in turn, in the order their waits ended.
  void _play(_Thread thread, AnimationRef ref) {
    _turn(thread, ref);
    while (_woken.isNotEmpty) {
      final woken = _woken.first;
      _woken.remove(woken);
      // A thread that played on by itself has taken the end of its wait.
      if (!_plays(woken) || !woken.milestones.any(_reached)) continue;
      if (_wakes == _maxWakesPerTick) {
        _woken.clear();
        return;
      }
      _wakes++;
      _turn(woken, ref);
    }
  }

  static bool _reached(Milestone milestone) => milestone._reachedAt != null;

  /// Plays [thread] up to the current time, keeps what the script came to,
  /// and takes a thread next to it that ended out of play.
  void _turn(_Thread thread, AnimationRef ref) {
    thread.turn = _tick;
    final result = _playThread(thread, ref);
    if (thread.key == null) {
      _lastResult = result;
    } else if (result is Finished && _plays(thread)) {
      _drop(thread.key);
    }
  }

  /// Plays [thread] up to the current time: every timed step that ends by
  /// then plus the step after it. A step that is not timed, such as a bare
  /// [FramePerformer], still takes a tick of its own.
  AnimatorResult _playThread(_Thread thread, AnimationRef ref) {
    // Its turn plays on from the moment it starts at, when that is not the
    // time of the tick.
    animatorTime._handoff = thread.start;
    thread.start = null;
    var result = _tickFactory(thread, ref);

    // A thread of steps that take no time, such as a loop of sets, never
    // catches up with the clock, so it plays on in the next tick.
    for (var step = 1; step < _maxStepsPerTick; step++) {
      if (result is! Running || !animatorTime._endedOnly) return result;
      result = _tickFactory(thread, ref);
    }
    if (result is Running && animatorTime._endedOnly) _warnSpinning(thread);
    return result;
  }

  /// The behaviours and threads [_warnSpinning] warned about, so each is
  /// warned about once.
  static final _spinWarnings = <String>{};

  /// Forgets which threads were warned about, so a test sees every
  /// warning again.
  @visibleForTesting
  static void debugForgetSpinWarnings() => _spinWarnings.clear();

  /// Warns, once per behaviour or per thread of a slide and in debug and
  /// profile builds only, that [thread] played the most steps one frame allows without
  /// time passing: it repeats a step that ends a wait and yields nothing
  /// that takes time, so it plays that step a thousand times every frame.
  ///
  /// The timing stays as it is; the warning only tells the author.
  void _warnSpinning(_Thread? thread) {
    if (kReleaseMode) return;
    final page = this.page;
    final where = page == null
        ? "an animation"
        : "slide ${page.index + 1} (${page.slide.id})";
    final key = thread?.key;
    final who = switch (key) {
      null => "the script",
      _Behaviour() =>
        [
              for (final MapEntry(key: actor, value: behaviour)
                  in _behaviours.entries)
                if (identical(behaviour, key))
                  "the behaviour of actor \"${actor.name}\"",
            ].firstOrNull ??
            "an actor's behaviour",
      _ => "a thread started by ${key.runtimeType}",
    };
    final message =
        "Presentor: $who in $where played $_maxStepsPerTick steps in one "
        "frame without time passing. A step that ends a wait (waitUntil, "
        "waitFor) takes no time, so a loop that ends a wait and then yields "
        "without time passing repeats until this cap, every frame. Wait "
        "only while the condition is false, for example "
        "`while (condition()) { ...; yield const EmptyPerformer(); }` after "
        "the waitUntil, or yield a step that takes real time.";
    // A behaviour plays in every slide its actor is on stage in; it is
    // one mistake, so it is warned about once.
    if (!_spinWarnings.add(key is _Behaviour ? who : "$who in $where")) return;
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: message,
        library: "presentor",
        context: ErrorDescription("while playing a frame of an animation"),
      ),
    );
  }

  AnimatorResult _tickFactory(_Thread thread, AnimationRef ref) {
    animatorTime
      .._playing = false
      .._ended = false
      .._awaited = false;
    _playing = thread;
    // The step says again what the thread still waits for.
    if (thread.milestones.isNotEmpty) {
      thread.milestones.clear();
      _waiting.remove(thread);
    }

    final plays = thread.steps.moveNext();
    // Only a wait, or the cast after a step of the script, looks at what a
    // step changed; without them a step costs no look.
    final watched = _waiting.isNotEmpty || thread.key == null;
    // What the script did on its way to this step, it did at the moment it
    // had got to.
    if (watched) _notice(ref, animatorTime.nextStart);
    thread.isDormant = plays && thread.steps.current is DormantPerformer;
    if (!plays) return Finished();

    final result = _perform(thread.steps.current, ref);
    // Frames of moves that still play show the time of the tick.
    if (watched) {
      _notice(
        ref,
        animatorTime._playing ? animatorTime.elapsed : animatorTime.nextStart,
      );
    }
    return result;
  }

  AnimatorResult _perform(Performer performer, AnimationRef ref) {
    switch (performer) {
      case EmptyPerformer():
        break;
      case WaitingPerformer():
        return Waiting();
      case MultiPerformer():
        for (final element in performer.performers) {
          _perform(element, ref);
        }
      case FramePerformer():
        final at = performer.at;
        if (at == null) {
          performer.apply(ref);
        } else {
          // The frames before it in this step show the time of the tick.
          _notice(ref, animatorTime.elapsed);
          performer.apply(ref);
          _notice(ref, at);
        }
      case PerformerFactory():
        final steps = performer.iterator;
        _factories[performer] = _Thread(performer, steps);
        if (steps is TimedPerformer) {
          steps.startAt(animatorTime.steady(animatorTime.nextStart));
        }
        // Starting a thread takes no time, so the script plays on.
        animatorTime._startedThread();
    }
    return Running();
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
      animatorTime.elapsed += press - _now;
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
    _factories.clear();
    _behaviours.clear();
    _followed = null;
    _waiting.clear();
    _woken.clear();
    _noticed = null;
    _castSeen = null;
    final world = start?.call() ?? _startingSignals;
    if (world != null) ref.signals.patchAll(world);
    _lastResult = null;
    animatorTime.elapsed = Duration.zero;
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

/// The most steps one thread plays in a single smooth tick.
const _maxStepsPerTick = 1000;

/// The most turns one tick gives to threads whose wait another thread
/// ended, so threads that keep waking each other cannot hang it.
const _maxWakesPerTick = 1000;

/// One thread of an animation: the script of a slide, or what plays next
/// to it.
class _Thread {
  _Thread(this.key, this.steps, {this.start});

  /// The factory that started it, or null for the script itself.
  final PerformerFactory? key;
  final Iterator<Performer> steps;

  /// The moment its first turn starts from, or null for the time of the
  /// tick that plays it.
  Duration? start;

  /// What its last step left it waiting for.
  final milestones = <Milestone>[];

  /// The tick of its last turn.
  int turn = 0;

  /// The players of the scripts it plays ([Animator.openScripts]).
  final scripts = <ScriptPlayer>{};

  /// Whether its last step only waits for a signal to change.
  bool isDormant = false;

  /// Lets go of what it plays, as it is taken out of play.
  void release() {
    for (final player in scripts) {
      player.dispose();
    }
    scripts.clear();
  }
}

/// Somewhere the world gets to, which a thread waits for, such as a queue
/// that is full: [reached] says whether the world is there.
///
/// A wait asks [AnimatorTime.reachedAt] when its milestone was reached,
/// and ends at that moment.
class Milestone {
  /// Creates a milestone that is reached once [reached] returns true.
  Milestone(this.reached);

  /// Whether the world is there. It only reads: signals, mostly.
  final bool Function() reached;

  Duration? _reachedAt;
}

/// What one tick of an [Animator] left the animation doing.
sealed class AnimatorResult {}

/// The animation is still moving.
class Running extends AnimatorResult {}

/// The animation waits for the presenter to press next.
class Waiting extends AnimatorResult {}

/// The script has ended.
class Finished extends AnimatorResult {}

/// A blueprint for creating animation performers.
///
/// Choreographers define what an animation should do without actually
/// executing it. They act as factories for Performers that will carry out
/// the actual animation work during runtime.
///
/// Choreographers enable:
/// - Reusable animation definitions that can be composed
/// - Just-in-time creation of animation performers with access to current state
/// - Declarative animation design with runtime parameter resolution
/// - Building complex animations through composition (e.g., chaining with .to())
///
/// They separate animation design (what should happen) from animation
/// execution (how it happens frame by frame).
// ignore: one_member_abstracts
abstract class Choreographer {
  /// Creates a choreographer.
  const Choreographer();

  /// A choreographer that does nothing for [duration], for example as a
  /// pause inside `[a, Choreographer.wait(1.seconds), b].sequence()`.
  ///
  /// In an animation script, use `ref.waitFor` instead.
  static Choreographer wait(Duration duration) =>
      WaitForChoreographer(duration: duration);

  /// Creates the performer that plays this animation in [ref].
  Performer generate(AnimationRef ref);
}

/// The base class for all animation execution units.
///
/// Performers represent discrete pieces of animation work that the Animator
/// processes during each tick. They vary from simple actions (setting a value)
/// to complex stateful animations (tweening over time) or control flow
/// (waiting for input).
///
/// The Performer hierarchy enables:
/// - Consistent animation execution model for different animation types
/// - Composable animations through MultiPerformer and PerformerFactory
/// - Clear separation between animation definition and execution
/// - Runtime stateful animation tracking (for tweens, etc.)
sealed class Performer {
  const Performer();
}

/// A performer that does nothing.
///
/// Used as a placeholder or when an animation step should be consumed while doing nothing.
class EmptyPerformer extends Performer {
  /// Creates a performer that does nothing.
  const EmptyPerformer();
}

/// A performer that does nothing until a signal changes: ticking on without
/// one would leave everything as it is, so the presentation can rest.
class DormantPerformer extends EmptyPerformer {
  /// Creates a performer that waits for a signal.
  const DormantPerformer();
}

/// A performer that pauses animation until user interaction.
///
/// When the Animator encounters this performer, it will return a Waiting
/// result, signaling that animation should pause until nextStage() is called.
/// This creates interactive points in the presentation.
class WaitingPerformer extends Performer {
  /// Creates a pause until the presenter presses next.
  const WaitingPerformer();
}

/// A performer that groups multiple performers to be executed sequentially.
///
/// Allows composing multiple animation actions to be processed within
/// a single animation tick, behaving as a single logical unit.
class MultiPerformer extends Performer {
  /// Groups [performers] into one step.
  const MultiPerformer({required this.performers});

  /// The performers played within one tick.
  final List<Performer> performers;
}

/// A performer that applies a specific change to the animation state.
///
/// FramePerformers represent the lowest level of animation actions -
/// they directly modify signals or other state through their apply() method.
/// These are often created by other performers (like TweenPerformer) to
/// enact individual frames of a longer animation.
abstract class FramePerformer extends Performer {
  /// Creates a frame performer.
  const FramePerformer();

  /// The moment this frame shows, when the step that made it knows: the
  /// last frame of a move shows where the move ended, at the time it ended.
  /// Null for the time of the tick, as for a frame of a move in flight.
  ///
  /// A wait that this frame ends, ends at this moment ([Animator.tick]).
  Duration? get at => null;

  /// Makes this frame's change to the signals in [ref].
  void apply(AnimationRef ref);
}

/// A special performer that generates sequences of other performers.
///
/// PerformerFactories are both performers and iterables. When processed by
/// the Animator, they don't directly perform an action but instead create
/// an iterator of performers that the Animator will process over time.
///
/// This allows complex, stateful animations (like tweens) to:
/// - Generate frames on demand
/// - Track internal animation state
/// - Create time-based animation sequences
abstract class PerformerFactory extends Performer with Iterable<Performer> {
  /// Creates a performer factory.
  const PerformerFactory();
}

/// An iterator of performers that is driven by [AnimatorTime] and can be
/// chained without losing time.
///
/// When a timed performer finishes inside a sequence, the next timed performer
/// is started at the exact moment the previous one ended instead of on the
/// tick after it, so long chains of animations do not drift.
abstract interface class TimedPerformer implements Iterator<Performer> {
  /// The animator time at which this performer completed, or `null` while it
  /// is still running or when the end time is unknown.
  Duration? get finishedAt;

  /// Starts this performer at [start] instead of at its first tick.
  ///
  /// Has no effect once the performer has started.
  void startAt(Duration start);
}

/// The clock of an animation, which its timed performers play against.
///
/// Besides the time, it carries what happens in the thread the animator is
/// playing. Timed performers say through [endedAt] whether they have ended
/// or are still [playing]. While a step only reports ended ones, the
/// animator plays the thread on within the same tick, so timed steps that
/// take no time and steps that ended between two ticks do not cost a frame
/// each, and the step after it starts at [nextStart], the moment it ended,
/// instead of at the tick after it.
///
/// Starting a thread takes no time either. Anything else a thread yields,
/// such as a bare [FramePerformer] or an [EmptyPerformer], reports nothing
/// and takes one tick, as it always has.
///
/// A step that waits for the world asks [reachedAt] when it got there.
class AnimatorTime {
  /// A clock on its own, which nothing plays threads against: a wait asks
  /// it about its milestone at every tick.
  AnimatorTime() : _animator = null;

  AnimatorTime._(Animator this._animator);

  /// The animator that plays threads against this clock.
  final Animator? _animator;

  /// How much time the animation has played.
  Duration elapsed = Duration.zero;

  Duration? _handoff;
  bool _playing = false;
  bool _ended = false;

  /// Whether the last step only reported timed performers that ended.
  bool get _endedOnly => _ended && !_playing;

  /// When a performer that starts now begins: the moment the step before it
  /// ended, when that was in the current tick, and otherwise [elapsed].
  Duration get nextStart => _handoff ?? elapsed;

  /// Reports that a timed performer is still playing at [elapsed].
  void playing() => _playing = true;

  /// Maps a moment of the bent clock being played to steady time, and
  /// back, while [playBent] plays; null on the steady clock.
  Duration Function(Duration)? _toSteady;
  Duration Function(Duration)? _toBent;

  /// [moment] of the clock being played, on the steady clock: the same
  /// moment, unless [playBent] plays a bent clock.
  ///
  /// A thread started on a bent clock starts at the steady moment, so it
  /// keeps steady time ([Beat]).
  Duration steady(Duration moment) => _toSteady?.call(moment) ?? moment;

  /// Plays [body] on a bent clock: [elapsed] and the moment the next step
  /// starts read as [toBent] makes of them, and a moment [body] hands on,
  /// such as the end of a move, goes back to this clock through
  /// [toSteady], the inverse of [toBent].
  ///
  /// [toBent] must keep the order of moments, so a bent move still plays
  /// forward. What [body] starts or reaches, such as a thread next to it or
  /// a milestone it waits for, keeps steady time.
  T playBent<T>({
    required Duration Function(Duration) toBent,
    required Duration Function(Duration) toSteady,
    required T Function() body,
  }) {
    final steadyElapsed = elapsed;
    final steadyHandoff = _handoff;
    final outerToSteady = _toSteady;
    final outerToBent = _toBent;
    final bentHandoff = steadyHandoff == null ? null : toBent(steadyHandoff);
    elapsed = toBent(steadyElapsed);
    _handoff = bentHandoff;
    _toSteady = outerToSteady == null
        ? toSteady
        : (moment) => outerToSteady(toSteady(moment));
    _toBent = outerToBent == null
        ? toBent
        : (moment) => toBent(outerToBent(moment));
    try {
      return body();
    } finally {
      final handoff = _handoff;
      _handoff = identical(handoff, bentHandoff) || handoff == bentHandoff
          ? steadyHandoff
          : handoff == null
          ? null
          : toSteady(handoff);
      elapsed = steadyElapsed;
      _toSteady = outerToSteady;
      _toBent = outerToBent;
    }
  }

  /// When a timed performer that ends at [end] ended, or null while it is
  /// still [playing] at [elapsed]. The step after it starts at [end].
  Duration? endedAt(Duration end) {
    if (elapsed < end) {
      playing();
      return null;
    }
    final handoff = _handoff;
    if (handoff == null) {
      _handoff = end;
    } else if (end > handoff) {
      // What the thread did up to here, it did at the moment it now leaves.
      final world = _animator?._world;
      if (world != null) _animator?._notice(world, handoff);
      _handoff = end;
    }
    _ended = true;
    return end;
  }

  /// When the world got to [milestone], or null while it has not, in which
  /// case the thread being played waits for it.
  ///
  /// The moment is exact when a step of a thread got the world there: the
  /// moment that step had reached, such as the end of the move before it,
  /// also when that lies inside a tick and whichever thread plays first.
  /// The thread that waits plays on from there within the same tick
  /// ([Animator.tick]). What only a tick changes, such as a clock, gets the
  /// world there at the time of that tick. A milestone that is reached when
  /// it is first asked for was reached at [nextStart].
  ///
  /// Once reached, a milestone stays reached, also when the world moves on.
  Duration? reachedAt(Milestone milestone) {
    final at = milestone._reachedAt ??= milestone.reached()
        ? steady(nextStart)
        : null;
    if (at == null) {
      _awaited = true;
      _animator?._await(milestone);
      return null;
    }
    return _toBent?.call(at) ?? at;
  }

  /// Whether the last step waits for a [Milestone] ([reachedAt]).
  bool _awaited = false;

  /// The tick in which each branch took the step that needs time, such as
  /// a bare frame or a move in flight ([moveOn]).
  final _movedIn = Expando<int>("tick a branch moved in");

  /// Reports that the step started a thread, which takes no time: the
  /// thread playing it goes on within the tick.
  void _startedThread() => _ended = true;

  /// Moves [branch], one of the performers that play at once, on to where
  /// it is at [elapsed], and says what it did.
  ///
  /// It plays the branch on as the animator plays a thread on: while a step
  /// of the branch only reports timed performers that ended, its frame is
  /// performed and the branch takes its next step within the tick. So a
  /// step that takes no time, such as an actor coming on stage before it
  /// fades in, costs the branch no frame, also while the branches next to
  /// it still play. What the branch reports adds to what the steps before
  /// it in this tick reported.
  ///
  /// A branch takes one step that needs time per tick. The thread that
  /// holds it may be played again within the tick, when a branch next to it
  /// ended or a wait in it ended; a branch that already took that step is
  /// then [BranchMove.alreadyMoved], so a branch of bare frames does not
  /// skip a frame. Only a branch whose step waits for a [Milestone] moves
  /// again, from the moment the milestone was reached.
  BranchMove moveOn(Iterator<Performer> branch) {
    final animator = _animator;
    final tick = animator?._tick;
    if (tick != null && _movedIn[branch] == tick) {
      return BranchMove.alreadyMoved;
    }
    final playing = _playing;
    final ended = _ended;
    final awaited = _awaited;
    final world = animator?._world;
    var plays = false;
    // A branch of steps that take no time never catches up with the clock,
    // so it plays on in the next tick, as a thread does.
    for (var step = 1; step <= _maxStepsPerTick; step++) {
      _playing = false;
      _ended = false;
      _awaited = false;
      plays = branch.moveNext();
      if (!plays || !_endedOnly || animator == null || world == null) break;
      if (step == _maxStepsPerTick) {
        animator._warnSpinning(animator._playing);
        break;
      }
      animator
        .._perform(branch.current, world)
        .._notice(world, nextStart);
    }
    if (plays && !_awaited) _movedIn[branch] = tick;
    _playing = _playing || playing;
    _ended = _ended || ended;
    _awaited = _awaited || awaited;
    return plays ? BranchMove.moved : BranchMove.ended;
  }
}

/// What [AnimatorTime.moveOn] did with a branch of performers that play at
/// once.
enum BranchMove {
  /// It moved on to where it is at the time of the tick and still plays;
  /// its current frame shows.
  moved,

  /// It already moved in this tick, so it shows nothing new.
  alreadyMoved,

  /// It ended.
  ended,
}

/// The script of what an actor does by itself, played as a thread next to
/// the script of the slide.
class _Behaviour extends PerformerFactory {
  const _Behaviour(this.script);

  final Iterable<Performer> script;

  @override
  Iterator<Performer> get iterator => script.iterator;
}
