import "dart:math";

import "package:clock/clock.dart";
import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/animation/animator.dart";
import "package:presentor/src/animation/playthrough.dart";
import "package:presentor/src/presentation/animator_host.dart";
import "package:presentor/src/presentation/visit.dart";
import "package:presentor/src/script/script_player.dart" show ScriptPeers;

/// Shows a deck as one script over one world: the [signals] hold the world,
/// every slide is a chapter of the script, and a position is a chapter, a
/// stage and a time.
///
/// Playing on, as [tick] and [nextStage] do, carries the world from one
/// chapter into the next. Landing anywhere else, as [jumpTo] and going back
/// do, starts from the world the [playthrough] has at the start of that
/// chapter, so every way of reaching a position shows the same world.
///
/// Going back opens a review: the visit the audience was at is [parked] with
/// everything still under way in it, and moving on past the reviewed stages
/// normally takes it up where it was left ([returnToLive]). [restartStage] plays the
/// stage shown anew instead, and [jumpTo] leaves for somewhere else.
class Presentor with ChangeNotifier {
  /// Creates a presentor that shows [slides], beginning at [start].
  ///
  /// Its [talkClock] counts by [clock], by default the clock of the zone.
  /// With [autoplay] it presses next by itself.
  /// The deck starts from the world [signals] hold now. Presentors that show the same deck next to each other, such as the
  /// thumbnails of an overview, share one [playthrough] so the deck is
  /// played through only once. Without one, a presentor whose [signals]
  /// hold nothing yet shares [Playthrough.shared] of [slides] with their
  /// overrides, so opening the same list of slides again, at any position,
  /// plays the deck through no more than once.
  Presentor({
    required this.signals,
    required this.slides,
    PresentationPosition start = PresentationPosition.start,
    Clock? clock,
    Playthrough? playthrough,
    this.autoplay,
    this.reviewAdvance = ReviewAdvance.resume,
  }) : assert(slides.isNotEmpty, "slides must not be empty"),
       playthrough = playthrough ?? _playthroughOf(signals, slides, autoplay) {
    assert(
      identical(this.playthrough.slides, slides),
      "the playthrough must play the slides that are shown",
    );
    signals.activity.addListener(wake);
    if (start != PresentationPosition.start) {
      jumpTo(start);
    } else {
      _begin(0);
    }
    talkClock = TalkClock(this, clock: clock);
  }

  /// The play of [slides] from the world [signals] hold, paced by
  /// [autoplay] when it plays by itself: the shared one when they hold
  /// nothing yet, else one of its own.
  static Playthrough _playthroughOf(
    Signals signals,
    List<Slide> slides,
    Autoplay? autoplay,
  ) {
    final pacing = autoplay?.pacing ?? const StagePacing.afterRest();
    final start = signals.clone();
    if (start.isEmpty) {
      return Playthrough.shared(
        slides,
        overrides: signals.overrides,
        pacing: pacing,
      );
    }
    return Playthrough(
      slides,
      overrides: signals.overrides,
      start: start,
      pacing: pacing,
    );
  }

  /// How long the talk has been going, from the first move on.
  late final TalkClock talkClock;

  /// Presses next by itself once a stage has been up for its plan, or
  /// `null` when only the presenter moves on. While set, the presentation
  /// keeps ticking, since time alone moves it on.
  final Autoplay? autoplay;

  /// What Forward does on reaching the saved visit unless a slide overrides it.
  final ReviewAdvance reviewAdvance;

  /// Whether moves are cut, for viewers whom motion makes unwell.
  ///
  /// Every move of a signal then shows its end from its start on, and an
  /// endless loop stands still. All the rest keeps its time and its order:
  /// the stages, the beats, the sounds, the waits and the countdowns. So does
  /// a signal that holds a [Duration], as it tells how far something is.
  bool get reducesMotion => _reducesMotion;
  bool _reducesMotion = false;
  set reducesMotion(bool value) {
    if (value == _reducesMotion) return;
    _reducesMotion = value;
    wake();
  }

  /// The values of every signal, the world the slides show.
  final Signals signals;

  /// The slides of the deck, in order.
  final List<Slide> slides;

  /// The deck played through from its start: the world every chapter
  /// starts from, and the notes and timing of every stage.
  final Playthrough playthrough;

  int _currentSlideIndex = 0;
  Duration _elapsed = Duration.zero;

  /// The real time ticked that no whole frame played yet, in microseconds
  /// times [framesPerSecond], so frames are counted exactly and a
  /// long presentation never drifts off the talk's frame grid.
  int _partFrame = 0;

  /// The index of the slide being presented, from 0.
  int get currentSlideIndex => _currentSlideIndex;

  /// The index of the slide the audience sees: the current one, and after the
  /// end still the last.
  int get shownSlideIndex => min(_currentSlideIndex, slides.length - 1);

  /// Whether the presentation is past its last slide, which stays on screen
  /// with everything of it played.
  bool get hasEnded => _currentSlideIndex >= slides.length;

  /// The real time the presentation has been running, from its ticker.
  ///
  /// Unlike animation time this does not jump when stages are skipped or
  /// replayed.
  Duration get elapsed => _elapsed;

  /// [elapsed] without the time this visit was [parked]: what a countdown
  /// counts by, so it stands still while the presenter reviews something
  /// earlier. A review counts on from the time the parked visit had.
  Duration get visitTime => _elapsed - _away;

  Duration _away = Duration.zero;

  /// Where the time spent resting goes that the next [tick] finds passed,
  /// when a visit was parked or taken up while the presentation rested.
  _RestedIn? _restedIn;

  /// The place the presenter left to review something earlier, or null when
  /// the audience sees the live visit.
  ValueListenable<PresentationPosition?> get parked => _parkedAt;
  final _parkedAt = ValueNotifier<PresentationPosition?>(null);
  ParkedVisit? _parked;

  /// How long the current stage has played since next was pressed for it,
  /// as [Animator.stageTime].
  Duration get stageTime => _activeAnimator?.stageTime ?? Duration.zero;

  final _position = ValueNotifier(PresentationPosition.start);

  /// Plays what the presenter or the audience starts, such as the cheer for
  /// an answer, beside the slides and for as long as the presentation lasts.
  ///
  /// ```dart
  /// presentor.scripts.play(award(answer));
  /// ```
  ///
  /// Moving on leaves what plays here alone. Going back parks it with the
  /// live visit, and what is started during the review plays on its own.
  ///
  /// It shares its signals and keys with the scripts of the slides: the
  /// newest one moves a signal, and replaces what plays under its key.
  ///
  /// What an [act] played here writes was accepted by the performance: it
  /// holds when the presenter goes back, jumps or restarts a stage, and a
  /// slide that is played again to show a position does not write over it.
  /// Everything else a script moves belongs to the picture and is shown
  /// again as the deck has it.
  ///
  /// The presentation drives this player and disposes it. Only play, park
  /// nothing and never seek it.
  ScriptPlayer get scripts => _scripts ??= _openScripts();
  ScriptPlayer? _scripts;

  ScriptPlayer _openScripts() =>
      ScriptPlayer(
          signals,
          keepsRecord: false,
          peers: _controlPeers,
          reducesMotion: () => reducesMotion,
        )
        ..addListener(wake)
        ..listen((event) {
          switch (event) {
            case ScriptDecided(:final writes):
              _accepted.addAll(writes.keys);
            case ScriptStarted(:final id) when _telling > 0:
              _startedOnCue.add(id);
            case ScriptEnded(:final id):
              _startedOnCue.remove(id);
            default:
              break;
          }
        })
        ..listen(
          (event) =>
              _emit(PresentationScriptEvent(_scripts!, event, isReview: false)),
        );

  /// What the presenter starts is the newest thing there is, so it takes its
  /// signals and keys from every slide script, also one that is [parked].
  late final _controlPeers = ScriptPeers(
    all: _stagePlayers,
    overruled: _stagePlayers,
  );

  Iterable<ScriptPlayer> _stagePlayers() => [
    for (final animator in _animators.values) ...animator.openPlayers,
    for (final animator in _parked?.animators.values ?? const <Animator>[])
      ...animator.openPlayers,
  ];

  /// The signals an [act] of [scripts] wrote.
  final _accepted = <Signal>{};

  /// The plays of [scripts] that began while this told its listeners of
  /// something, by [ScriptHandle.id].
  final _startedOnCue = <String>{};
  int _telling = 0;
  int _showing = 0;

  /// Who writes [signal] at this very moment, for a listener of it.
  @internal
  SignalWriter writerOf(Signal signal) {
    final play = _scripts?.writing(signal);
    if (play != null) {
      return _startedOnCue.contains(play)
          ? SignalWriter.cue
          : SignalWriter.input;
    }
    return _showing > 0 ? SignalWriter.slides : SignalWriter.other;
  }

  /// Whether what [signal] holds was [accepted].
  @internal
  bool hasAccepted(Signal signal) => _accepted.contains(signal);

  /// Whether a script of the slides moves [signal].
  @internal
  bool isMovedBySlides(Signal signal) => scripts.isRivalled(signal);

  /// Takes over [values] that [scripts] of the same talk elsewhere wrote. The
  /// [accepted] ones hold here as they do there, and the scripts of the
  /// slides lose the [free] ones, as they did there.
  @internal
  void takeOver(
    Map<Signal, SignalData> values, {
    required Set<Signal> accepted,
    required Set<Signal> free,
  }) {
    _accepted.addAll(accepted);
    signals.publish(values);
    scripts.overrule(free);
  }

  T _show<T>(T Function() play) {
    _showing++;
    try {
      return play();
    } finally {
      _showing--;
    }
  }

  void _tell(VoidCallback tell) {
    _telling++;
    try {
      tell();
    } finally {
      _telling--;
    }
  }

  /// What the performance accepted so far, by signal, for a presentor that
  /// takes the place of this one ([restoreAccepted]).
  Map<Signal, SignalData> get accepted => {
    for (final signal in _accepted) signal: signals.signalData(signal).copy(),
  };

  /// Takes over what an earlier presentor of the same performance
  /// [accepted].
  void restoreAccepted(Map<Signal, SignalData> accepted) {
    _accepted.addAll(accepted.keys);
    signals.publish(accepted);
  }

  /// Runs [show], which shows a position by playing the deck to it, and
  /// keeps what the performance [accepted] as it is.
  R _keepingAccepted<R>(R Function() show) {
    if (_accepted.isEmpty) return _show(show);
    return _show(
      () => signals.batch(() {
        final before = accepted;
        try {
          return show();
        } finally {
          signals.publish({
            for (final MapEntry(key: signal, value: data) in before.entries)
              if (!identical(signals.signalData(signal), data)) signal: data,
          });
        }
      }),
    );
  }

  final _listeners = <void Function(PresentationEvent)>[];
  bool _hurrying = false;

  /// Calls [listener] with what happens while the presentation plays forward,
  /// by ticking or by pressing next: the cues of stages, beats and marks,
  /// what happens in the scripts of the slides and of [scripts], and a press
  /// that cuts a stage short. The function that comes back stops it.
  ///
  /// ```dart
  /// final stop = presentor.listen((event) {
  ///   if (event case PresentationCue(:final cue)) play(cue.key);
  /// });
  /// ```
  ///
  /// What a jump or going back plays again to show a position is not told. A
  /// stage pressed while the presentation rests starts on the tick that wakes
  /// it, and is told then. A presentation plays no sound itself: an app that
  /// does so live follows these events ([LiveSound]).
  VoidCallback listen(void Function(PresentationEvent event) listener) {
    void entry(PresentationEvent event) => listener(event);
    _listeners.add(entry);
    return () => _listeners.remove(entry);
  }

  void _emit(PresentationEvent event) => _tell(() {
    for (final listener in _listeners.toList()) {
      listener(event);
    }
  });

  /// What the animators of the slides tell this presentor.
  @internal
  late final AnimatorHost host = _Host(this);

  final _awake = ValueNotifier(true);
  bool _resuming = false;
  int _keptAwake = 0;

  /// Whether the presentation needs a [tick] every frame.
  ///
  /// Turns false after a tick once nothing on screen changes by itself: the
  /// animation waits for the presenter or has ended, nothing plays next to
  /// it, no [ClockSignal] runs, no computed signal such as a countdown is
  /// watched and nothing called [keepAwake]. Navigating, writing a signal, watching one or
  /// [wake] turn it true again.
  ValueListenable<bool> get awake => _awake;

  /// Asks for a [tick] from the next frame on, after something besides the
  /// animation changed what the slides show, such as their layout.
  ///
  /// The first tick after resting does not play the time spent resting.
  void wake() {
    if (_awake.value) return;
    _resuming = true;
    _awake.value = true;
  }

  /// Keeps the presentation ticking every frame until the returned callback
  /// is called, for something that shows [elapsed].
  VoidCallback keepAwake() {
    _keptAwake++;
    wake();
    var released = false;
    return () {
      if (released) return;
      released = true;
      _keptAwake--;
    };
  }

  final _waits = <bool Function()>[];

  /// Whether the talk stands still since the slide cannot show yet what plays
  /// ([holdWhile]).
  ///
  /// No time passes meanwhile, also not for [visitTime]. What starts is told
  /// ([listen]) once the talk goes on. [nextStage] is made then too, and where
  /// the stage plays by itself once it has played, so an impatient press skips
  /// nothing. More of them count as one. Every other way to move goes at once.
  ValueListenable<bool> get held => _held;
  final _held = ValueNotifier(false);

  /// Whether a [tick] is being made. It turns true once [held] says of the time
  /// since the tick before whether the talk stood still in it, and false after
  /// that time was played.
  @internal
  ValueListenable<bool> get ticking => _ticking;
  final _ticking = ValueNotifier(false);

  /// Whether the next [tick] plays no time, since the presentation rested.
  @internal
  bool get isResuming => _resuming;

  /// Whether a [tick] would find now that the talk has to wait ([holdWhile]).
  @internal
  bool get isWaiting => _unbuilt > 0 || _waits.any((isWaiting) => isWaiting());

  /// Lets the talk stand still while [isWaiting] says that a slide cannot show
  /// yet what plays, such as a scene that still loads ([held]). The callback
  /// that comes back ends it.
  ///
  /// The talk waits for as long as it says so. Something that may never get
  /// ready has to give up by itself.
  VoidCallback holdWhile(bool Function() isWaiting) {
    bool entry() => isWaiting();
    _waits.add(entry);
    return () => _waits.remove(entry);
  }

  int _watching = 0;
  Cast? _castSeen;
  Set<Actor> _slow = const {};

  /// The ticks left until the view had a frame to build what came on stage.
  int _unbuilt = 0;

  /// Tells that a view shows the talk live, until the callback that comes back
  /// is called.
  ///
  /// The view of an actor can only say that it is not ready ([holdWhile]) in
  /// the frame after the actor came on stage. When that actor may take its
  /// time ([Actor.takesTime]), the talk is [held] until then.
  VoidCallback watch() {
    _watching++;
    var released = false;
    return () {
      if (released) return;
      released = true;
      _watching--;
    };
  }

  void _lookIfHeld() {
    final cast = _watching > 0 ? signals.read(Cast.onStage) : null;
    if (cast != null && !identical(cast, _castSeen)) {
      _castSeen = cast;
      final slow = {
        for (final actor in cast.actors)
          if (actor.takesTime) actor,
      };
      if (slow.any((actor) => !_slow.contains(actor))) _unbuilt = 2;
      _slow = slow;
    }
    final isHeld = isWaiting;
    if (isHeld != _held.value) _tell(() => _held.value = isHeld);
  }

  bool _isWhereItOpened = true;

  /// The actor that takes its time ([Actor.takesTime]) in the moment the talk
  /// opens with from its beginning, for as long as everything in the talk is as
  /// it was then. Null at any other moment, and when several do.
  ///
  /// It opens the talk anew beside this one to find out.
  Actor? get opensWith {
    if (!_isWhereItOpened) return null;
    final slow = [
      for (final actor in signals.read(Cast.onStage).actors)
        if (actor.takesTime) actor,
    ];
    if (slow.length != 1) return null;
    final opened = Presentor(
      signals: Signals(overrides: signals.overrides),
      slides: slides,
      playthrough: playthrough,
    )..reducesMotion = reducesMotion;
    try {
      opened.jumpTo(PresentationPosition.start, time: Duration.zero);
      return signals.hold(opened.signals) ? slow.single : null;
    } finally {
      opened.dispose();
    }
  }

  /// Where next was pressed while the talk was [held].
  PresentationPosition? _keptPress;

  void _makeKeptPress() {
    final at = _keptPress;
    if (at == null) return;
    if (at != _position.value) {
      _keptPress = null;
    } else if (!_held.value && (_activeAnimator?.waitsForInput ?? true)) {
      nextStage();
    }
  }

  int _between = 0;

  /// The press that waits for the next frame of the talk, with the stage it
  /// was pressed on, while the clock plays between frames.
  ({Animator animator, int stage})? _press;

  /// Plays all the real time that passes, and not only whole frames of the
  /// talk ([framesPerSecond]), until the returned callback is called.
  ///
  /// On a screen with another pace than the talk, whole frames come now two
  /// and then three refreshes apart, which shows in a move that fills the
  /// screen, such as that of a camera. Stages still begin on a frame of the
  /// talk: a press waits for it, at most a sixtieth of a second in which
  /// everything moves on.
  VoidCallback playBetweenFrames() {
    _between++;
    var released = false;
    return () {
      if (released) return;
      released = true;
      _between--;
    };
  }

  /// Whether the time since the last [tick] was spent resting.
  bool get _isResting => _resuming || !_awake.value;

  bool get _isSettled =>
      autoplay == null &&
      _keptAwake == 0 &&
      !_held.value &&
      _keptPress == null &&
      _press == null &&
      !(_scripts?.isActive ?? false) &&
      (_activeAnimator?.isSettled(signals) ?? true) &&
      !signals.hasWatchedComputedSignals;

  /// The slide and stage that are shown, updated after every navigation.
  ValueListenable<PresentationPosition> get position => _position;

  void _updatePosition() => _moveTo(
    PresentationPosition(_currentSlideIndex, _activeAnimator?.stage ?? 0),
  );

  void _moveTo(PresentationPosition at) {
    if (at != PresentationPosition.start) _isWhereItOpened = false;
    _lookIfHeld();
    _tell(() => _position.value = at);
  }

  var _animators = <int, Animator>{};

  int _playingForward = 0;

  /// The cues that are still to be told, each with how long before the moment
  /// it plays to it started: those of a move until it is made, those told
  /// while the presentation rested until the tick that wakes it, which plays
  /// no time, and those told while it was [held] until it goes on.
  var _restingCues = <RestingCue>[];

  void _tellCue(String key, StudioKind kind, Duration at) => _emit(
    PresentationCue((key: key, kind: kind, at: at), isReview: _parked != null),
  );

  /// Tells the cues that waited, at the moment [now], unless the talk is
  /// [held].
  void _tellRestingCues(Duration now) {
    if (_restingCues.isEmpty || _held.value) return;
    final cues = List.of(_restingCues);
    _restingCues.clear();
    for (final (key, kind, ago) in cues) {
      _tellCue(key, kind, now - ago);
    }
  }

  /// Tells the cues of the move that was just made, now that it is known
  /// whether the view has to get ready for what it brought.
  void _tellNewCues() {
    if (_watching == 0) return;
    _lookIfHeld();
    if (_awake.value) _tellRestingCues(_elapsed);
  }

  T _forward<T>(T Function() play) {
    _playingForward++;
    try {
      return _show(play);
    } finally {
      _playingForward--;
      _tellNewCues();
    }
  }

  /// Runs [replay], which plays again what was played before to show a
  /// position, without telling any cue.
  T _quietly<T>(T Function() replay) {
    final forward = _playingForward;
    _playingForward = 0;
    try {
      return replay();
    } finally {
      _playingForward = forward;
    }
  }

  /// The random choices of the chapter being played, seeded per chapter so
  /// playing a chapter again makes the choices it made before.
  Random _random = Playthrough.randomFor(0);

  /// The moment of the stage shown by the last [jumpTo] with a time, while
  /// nothing has played since.
  Duration? _soughtTime;

  R _seeded<R>(R Function() body) {
    R play() => withRandom(_random, body);
    final isLive = _playingForward > 0 && _parked == null;
    return isLive ? play() : _keepingAccepted(play);
  }

  /// Starts chapter [index] on the world as it stands; its script turns its
  /// page in as its first move.
  Animator _begin(int index) {
    _unplayedStage = null;
    _random = Playthrough.randomFor(index);
    return _animators[index] = playthrough.animatorFor(
      index,
      start: () => playthrough.worldAt(index),
    );
  }

  /// Puts the world back to the start of chapter [index] and returns its
  /// animation, ready to play again from its first stage.
  Animator _rewind(int index) {
    _unplayedStage = null;
    final animator = _animators[index] ?? _begin(index);
    _random = Playthrough.randomFor(index);
    _keepingAccepted(() => animator.restart(animator.refIn(this)));
    return animator;
  }

  /// Forgets the animations of every slide, or of those [where] says, and
  /// ends the scripts they play.
  void _dropAnimators({bool Function(int index)? where}) {
    _animators.removeWhere((index, animator) {
      if (where != null && !where(index)) return false;
      animator.releaseScripts();
      return true;
    });
  }

  /// The stage a [jumpTo] without a time showed from the world the
  /// [playthrough] keeps, while the slide's animation has not played to it.
  ///
  /// Only playing on needs the animation; a view that just looks, such as a
  /// thumbnail, never does, so it is played on first use.
  int? _unplayedStage;

  Animator? get _activeAnimator {
    if (_currentSlideIndex < 0) return null;
    if (_currentSlideIndex >= slides.length) return null;
    if (_unplayedStage case final stage?) {
      _unplayedStage = null;
      _quietly(() {
        final animator = _rewind(_currentSlideIndex);
        _seeded(() => animator.skipTo(animator.refIn(this), stage));
      });
    }
    return _animators[_currentSlideIndex];
  }

  /// The slide being presented, or `null` when the index is out of range.
  Slide? get currentSlide {
    if (currentSlideIndex < 0) return null;
    if (currentSlideIndex >= slides.length) return null;
    return slides[currentSlideIndex];
  }

  /// What the active animation reads and writes through.
  AnimationRef get animationRef => _activeAnimator!.refIn(this);

  /// Advances the active slide's animation to [elapsed], and updates
  /// [awake].
  ///
  /// The animation plays whole frames of the talk
  /// ([framesPerSecond]): the frames nearest to the real time that
  /// passed, so a press of the presenter lands on a frame of the talk's
  /// grid as a film's does. See [playBetweenFrames] for the time in between.
  ///
  /// When the animation finishes after the presenter has moved past at least
  /// one stage of the slide (an exit animation), the presentation continues
  /// with the next slide. A slide that finishes without any stage stays on
  /// screen until the next [nextStage].
  void tick(Duration elapsed) {
    if (elapsed < _elapsed) return;
    _lookIfHeld();
    _ticking.value = true;
    try {
      _playTo(elapsed);
    } finally {
      _ticking.value = false;
    }
  }

  void _playTo(Duration elapsed) {
    final passed = elapsed - _elapsed;
    final isHeld = _held.value;
    final deltaTime = _resuming || isHeld ? Duration.zero : passed;
    _resuming = false;
    if (isHeld && _restedIn == null) _away += passed;
    _countRest(passed);
    _elapsed = elapsed;
    _soughtTime = null;
    _partFrame += deltaTime.inMicroseconds * framesPerSecond;
    _tellRestingCues(elapsed - deltaTime);
    _forward(() {
      _playPassed();
      _makeKeptPress();
      _playOnByItself();
    });
    if (_scripts case final scripts?) scripts.advance(scripts.now + deltaTime);
    if (_unbuilt > 0) _unbuilt--;
    _awake.value = !_isSettled;
  }

  void _countRest(Duration passed) {
    switch (_restedIn) {
      case _RestedIn.parkedVisit:
        _parked?.time += passed;
      case _RestedIn.review:
        _away += passed;
      case null:
        break;
    }
    _restedIn = null;
  }

  /// Presses next for [autoplay] once the stage shown waits for input and
  /// has been up for its plan; after the last stage of the deck it starts
  /// over when [Autoplay.loop] is set.
  void _playOnByItself() {
    final autoplay = this.autoplay;
    if (autoplay == null) return;
    final animator = _activeAnimator;
    if (animator == null) {
      if (autoplay.loop) _startOver();
      return;
    }
    if (!animator.waitsForInput) return;
    final steps = playthrough.steps(_currentSlideIndex);
    final step = steps[min(animator.stage, steps.length - 1)];
    if (_press != null || animator.stageFrames < step.lengthFrames) return;
    final last =
        _currentSlideIndex == slides.length - 1 &&
        animator.stage >= steps.length - 1;
    if (!last) {
      nextStage();
    } else if (autoplay.loop) {
      _startOver();
    }
  }

  /// Plays the deck again from its first slide, on the world it starts
  /// from, as when it was opened.
  void _startOver() {
    _abandonParked();
    _scripts?.runs.forEach(_cancel);
    _accepted.clear();
    _currentSlideIndex = 0;
    _dropAnimators();
    _soughtTime = null;
    signals.patchAll(playthrough.worldAt(0));
    _begin(0);
    _play(0);
    _updatePosition();
    notifyListeners();
  }

  static void _cancel(ScriptHandle handle) => handle.cancel();

  /// Plays the time of [_partFrame]: all of it between frames of the talk,
  /// and otherwise the whole frames nearest to it.
  void _playPassed() {
    const second = Duration.microsecondsPerSecond;
    if (_between == 0) {
      _pressNow();
      final frames = (_partFrame + second ~/ 2) ~/ second;
      _partFrame -= frames * second;
      return _play(frames);
    }
    if (_partFrame < 0) return _play(0);
    var time = Duration(microseconds: _partFrame ~/ framesPerSecond);
    _partFrame -= time.inMicroseconds * framesPerSecond;
    final left = _press?.animator.timeToFrame;
    if (left != null && left <= time) {
      _playFor(left);
      _pressNow();
      time -= left;
    }
    _playFor(time);
  }

  /// Makes the press that waited, unless the presenter has gone elsewhere.
  void _pressNow() {
    final press = _press;
    _press = null;
    final animator = _activeAnimator;
    if (press == null || !identical(press.animator, animator)) return;
    if (press.stage == animator!.stage) _goOn(animator);
  }

  void _play(int frames) =>
      _advance((animator, ref) => animator.tickFrames(ref, frames));

  void _playFor(Duration time) =>
      _advance((animator, ref) => animator.tick(ref, time));

  void _advance(
    AnimatorResult Function(Animator animator, AnimationRef ref) play,
  ) {
    final animator = _activeAnimator;
    if (animator == null) return;

    final result = _seeded(() => play(animator, animator.refIn(this)));
    _tellNewCues();
    if (result is! Finished || animator.stage == 0) return;
    _nextSlide();
  }

  /// Shows [target] at once, as if next had been pressed from the start of
  /// the deck, as the [Playthrough.pacing] of its play presses it, until it
  /// was reached.
  ///
  /// With a [time], it shows the stage that long after next was pressed for
  /// it, mid animation, with anything that keeps running next to the script
  /// played on to [time]. When only the time grows within the stage shown
  /// by the last jump, it plays on from there instead of from the start of
  /// the slide, so a film costs a frame per frame.
  ///
  /// The slide index is clamped to the slides, and a stage past the end of
  /// the slide stops at its last stage.
  ///
  /// It leaves the visit shown, and one that is [parked], for good. To look
  /// at something earlier and come back, use [review].
  void jumpTo(PresentationPosition target, {Duration? time}) {
    _abandonParked();
    final at = _within(target);

    if (time == null) {
      _dropAnimators();
      _showEndOf(at);
      return;
    }

    final steps = jumpingTo(at, time: time);
    for (final _ in steps) {}
  }

  /// [target], or the closest slide and the last stage there when it lies
  /// past the end.
  PresentationPosition _within(PresentationPosition target) {
    final slide = target.slide.clamp(0, slides.length - 1);
    final stage = min(target.stage, playthrough.stageCount(slide) - 1);
    return PresentationPosition(slide, stage);
  }

  /// Shows the end of the stage at [at] from the world the playthrough keeps
  /// of it, so it shows at once; its animation plays to the stage when it is
  /// first needed.
  void _showEndOf(PresentationPosition at) {
    _restingCues.clear();
    _currentSlideIndex = at.slide;
    _unplayedStage = at.stage;
    _soughtTime = null;
    _keepingAccepted(
      () => signals.patchAll(playthrough.worldAtEndOf(at.slide, at.stage)),
    );
    _moveTo(at);
    wake();
    notifyListeners();
  }

  /// Shows the end of the stage at [target], as [jumpTo] does, and parks the
  /// live visit to come back to when [target] is earlier than it. A [target]
  /// that is not earlier than the live visit returns to that visit when it
  /// is the live place, and is a [jumpTo] when it lies further on.
  void review(PresentationPosition target) {
    final at = _within(target);
    final live = _parked?.position ?? position.value;
    if (at == live) return returnToLive();
    if (live.isBefore(at)) return jumpTo(at);
    _park();
    _showEndOf(at);
  }

  /// Sets the live visit aside and goes on with copies of its animations,
  /// unless a review is already under way.
  void _park() {
    if (_parked != null) return;
    final animator = _activeAnimator;
    if (_isResting) _restedIn = _RestedIn.parkedVisit;
    _parked = ParkedVisit(
      position: PresentationPosition(_currentSlideIndex, animator?.stage ?? 0),
      time: visitTime,
      partFrame: _partFrame,
      animators: _animators,
      scripts: _scripts,
      random: _random,
      restingCues: _restingCues,
      signals: signals,
    );
    _animators = {
      for (final MapEntry(:key, :value) in _animators.entries)
        key: value.again(),
    };
    _restingCues = [];
    _partFrame = 0;
    _random = Playthrough.randomFor(_currentSlideIndex);
    _parkedAt.value = _parked?.position;
  }

  void _abandonParked() {
    if (_parked case final visit?) _keepingAccepted(visit.abandon);
    _leaveReview();
  }

  void _leaveReview() {
    _parked = null;
    _restedIn = null;
    _parkedAt.value = null;
  }

  /// Ends a review: shows the [parked] visit as the presenter left it, and
  /// everything that was under way in it goes on from there. Does nothing
  /// without one.
  void returnToLive() {
    final visit = _parked;
    if (visit == null) return;
    final restedInLive = _restedIn == _RestedIn.parkedVisit;
    _leaveReview();
    _dropAnimators();
    if (_isResting && !restedInLive) _restedIn = _RestedIn.review;
    _away = _elapsed - visit.time;
    _animators = visit.animators;
    _random = visit.random;
    _partFrame = visit.partFrame;
    _restingCues = visit.restingCues;
    _unplayedStage = null;
    _soughtTime = null;
    _currentSlideIndex = visit.position.slide;
    _keepingAccepted(() => visit.restore(signals));
    _updatePosition();
    wake();
    notifyListeners();
  }

  /// Returns to the parked visit when playing on to [next] would reach it,
  /// and says whether it did.
  bool _returnsBy(PresentationPosition next) {
    final live = _parked?.position;
    if (live == null || next.isBefore(live)) return false;
    if (live.slide < slides.length &&
        (slides[live.slide].reviewAdvance ?? reviewAdvance) ==
            ReviewAdvance.replay) {
      _restartAt(live.slide, live.stage);
      return true;
    }
    returnToLive();
    return true;
  }

  /// Plays the stage shown again from its first moment as a new visit, as if
  /// next had just been pressed for it: its countdowns start anew and its
  /// cues are told. It leaves a [parked] visit for good, so during a review
  /// the talk goes on from the stage reviewed. What the performance accepted
  /// and what plays in [scripts] stay.
  void restartStage() {
    if (currentSlide == null) return;
    _restartAt(_currentSlideIndex, _activeAnimator?.stage ?? 0);
  }

  void _restartAt(int slide, int stage) {
    _abandonParked();
    _restingCues.clear();
    _soughtTime = null;
    _dropAnimators();
    _currentSlideIndex = slide;
    final animator = _rewind(slide);
    if (stage == 0) {
      _forward(() => _play(0));
    } else {
      _seeded(() => animator.skipTo(animator.refIn(this), stage - 1));
      _forward(() => _seeded(() => animator.nextStage(animator.refIn(this))));
    }
    _updatePosition();
    wake();
    notifyListeners();
  }

  /// Makes the [jumpTo] of [target] at [time] a few frames of the talk per
  /// step of the result, so whoever reads it can stop in between and go on
  /// later. The jump is made once the result ends; until then the
  /// presentation stands somewhere on the way.
  Iterable<void> jumpingTo(
    PresentationPosition target, {
    required Duration time,
  }) sync* {
    _abandonParked();
    _restingCues.clear();
    final PresentationPosition(:slide, :stage) = _within(target);
    final Iterator<void> frames;
    if (_playsOnFrom(slide, stage, time) || _playsOnTo(slide, stage)) {
      final animator = _activeAnimator!;
      frames = animator
          .playingOnTo(
            animator.refIn(this),
            stage: stage,
            time: time,
            lengths: [
              for (final step in playthrough.steps(slide)) step.lengthFrames,
            ],
          )
          .iterator;
    } else {
      _currentSlideIndex = slide;
      _dropAnimators(where: (index) => index != slide);
      final animator = _rewind(slide);
      frames = animator
          .seeking(animator.refIn(this), stage: stage, time: time)
          .iterator;
    }
    _soughtTime = null;
    while (_seeded(() => _playSome(frames))) {
      yield null;
    }
    _soughtTime = time;

    _updatePosition();
    wake();
    notifyListeners();
  }

  /// Plays a few of [frames], and returns whether there may be more.
  static bool _playSome(Iterator<void> frames) {
    for (var frame = 0; frame < 16; frame++) {
      if (!frames.moveNext()) return false;
    }
    return true;
  }

  /// Whether [jumpTo] gets to [time] in [stage] of [slide] by playing on
  /// from the moment shown, which costs only the time in between.
  bool playsOnTo(PresentationPosition target, Duration time) =>
      _playsOnFrom(target.slide, target.stage, time) ||
      _playsOnTo(target.slide, target.stage);

  /// Whether a later [stage] of [slide] is reached by playing on from the
  /// moment shown: one the last [jumpTo] showed before next is pressed.
  bool _playsOnTo(int slide, int stage) {
    if (_soughtTime == null || slide != _currentSlideIndex) return false;
    final animator = _activeAnimator;
    if (animator == null || stage <= animator.stage) return false;
    final shown = playthrough.steps(slide)[animator.stage];
    return animator.stageFrames <= shown.lengthFrames;
  }

  /// Whether [time] in [stage] of [slide] is reached by playing on from the
  /// moment shown: a later moment of the stage the last [jumpTo] showed.
  bool _playsOnFrom(int slide, int stage, Duration time) {
    final shown = _soughtTime;
    return shown != null &&
        slide == _currentSlideIndex &&
        stage == _activeAnimator?.stage &&
        shown <= time;
  }

  /// Moves to the next slide, or to the end of the presentation after the
  /// last slide. Does nothing once the end has been reached.
  void nextSlide() {
    _forward(_nextSlide);
    wake();
  }

  void _nextSlide() {
    if (_currentSlideIndex >= slides.length) return;
    if (_returnsBy(PresentationPosition(_currentSlideIndex + 1))) return;
    final left = _animators[_currentSlideIndex];
    _currentSlideIndex++;

    if (currentSlide != null) left?.handOver(_begin(currentSlideIndex));
    left?.releaseScripts();
    _soughtTime = null;

    _play(0);
    _updatePosition();
    notifyListeners();
  }

  /// Moves back to the previous slide and shows it at its last stage, as a
  /// review of the visit that is [parked].
  void previousSlide({bool tick = true}) {
    if (_currentSlideIndex == 0) return;
    _park();
    _restingCues.clear();
    _currentSlideIndex = min(_currentSlideIndex, slides.length) - 1;

    _dropAnimators(where: (index) => index > _currentSlideIndex);
    _showLastStage(_currentSlideIndex);

    if (tick) _play(0);
    _updatePosition();
    wake();
    notifyListeners();
  }

  void _showLastStage(int index) {
    _soughtTime = null;
    final animator = _rewind(index);
    _seeded(() => animator.skipToLastStage(animator.refIn(this)));
  }

  /// Moves to the next stage, or to the next slide after the last stage. In
  /// a review, the step that would reach the [parked] visit returns to it.
  void nextStage() {
    _lookIfHeld();
    if (_held.value) {
      _keptPress ??= _position.value;
      return wake();
    }
    _keptPress = null;
    final animator = _activeAnimator;
    if (animator == null) return;
    if ((animator.waitsForInput || animator.isFlowing) &&
        _returnsBy(
          PresentationPosition(_currentSlideIndex, animator.stage + 1),
        )) {
      return;
    }
    if (_between > 0 && !_isResting && _press == null) {
      if (animator.timeToFrame > Duration.zero) {
        _press = (animator: animator, stage: animator.stage);
        return;
      }
    }
    _press = null;
    _goOn(animator);
  }

  void _goOn(Animator animator) {
    _soughtTime = null;
    _hurrying = !animator.waitsForInput;
    if (_hurrying) _emit(PresentationHurry(isReview: _parked != null));
    final bool goesOn;
    try {
      goesOn = _forward(
        () => _seeded(() => animator.nextStage(animator.refIn(this))),
      );
    } finally {
      _hurrying = false;
    }
    if (goesOn) {
      _updatePosition();
      wake();
      return;
    }

    nextSlide();
  }

  /// Moves back one stage, or to the last stage of the slide before, as a
  /// review of the visit that is [parked]. Does nothing at the start of the
  /// deck.
  void previousStage() {
    if ((_activeAnimator?.stage ?? 0) == 0) return previousSlide();
    _park();
    _restingCues.clear();
    _soughtTime = null;
    _random = Playthrough.randomFor(_currentSlideIndex);
    final animator = _activeAnimator!;
    _seeded(() => animator.previousStage(animator.refIn(this)));
    _updatePosition();
    wake();
  }

  /// Moves on to the first stage of the next slide, skipping the stages
  /// this slide has left: the next slide's page turns in from the world
  /// this slide leaves at its end, as it does when next is pressed past its
  /// last stage. On the last slide it shows that slide's last stage. In a
  /// review it stays a review until it reaches the [parked] visit, which it
  /// returns to.
  void skipToNextSlide() {
    final slide = shownSlideIndex;
    if (_parked != null) return _skipOnInReview(slide + 1);
    if (slide == slides.length - 1) {
      jumpTo(PresentationPosition(slide, playthrough.stageCount(slide) - 1));
      return;
    }
    jumpTo(PresentationPosition(slide + 1), time: Duration.zero);
  }

  void _skipOnInReview(int slide) {
    final next = PresentationPosition(slide);
    if (!_returnsBy(next)) review(next);
  }

  /// Moves back to the first stage of the slide before, skipping the
  /// stages of this one, at once as going back does and as a review of the
  /// visit that is [parked]. On the first slide it shows that slide's first
  /// stage.
  void skipToPreviousSlide() =>
      review(PresentationPosition(max(0, _currentSlideIndex - 1)));

  @override
  void dispose() {
    talkClock.dispose();
    _parked?.abandon();
    _dropAnimators();
    _scripts?.dispose();
    signals.activity.removeListener(wake);
    _position.dispose();
    _parkedAt.dispose();
    _held.dispose();
    _ticking.dispose();
    _listeners.clear();
    _awake.dispose();
    super.dispose();
  }
}

/// Who writes a signal ([Presentor.writerOf]).
@internal
enum SignalWriter {
  /// A script of the slides, or the presentor to show a position.
  slides,

  /// A script in [Presentor.scripts] that something the talk told started.
  /// Every view that runs the talk starts it.
  cue,

  /// A script in [Presentor.scripts] that anything else started, such as a
  /// press.
  input,

  /// Something besides the scripts.
  other,
}

/// Whose time the presentation rested in before a change of visit.
enum _RestedIn { parkedVisit, review }

class _Host implements AnimatorHost {
  const _Host(this._presentor);

  final Presentor _presentor;

  /// The scripts of one animation always replace each other, so every way to
  /// reach a position shows the same. [Presentor.scripts] loses to them only
  /// where the talk itself plays forward. A position that is shown again
  /// leaves them be, and gives way to them once it plays on.
  @override
  ScriptPeers peersOf(Animator animator) => ScriptPeers(
    all: () => [...animator.openPlayers, ?_presentor._scripts],
    overruled: () => [
      ...animator.openPlayers,
      if (_presentor._playingForward > 0 && _presentor._parked == null)
        ?_presentor._scripts,
    ],
    obeyed: () => [if (_presentor._playingForward > 0) ?_presentor._scripts],
  );

  @override
  void follow(ScriptPlayer player) {
    bool? isReview;
    player.listen((event) {
      final isSeen = _presentor._playingForward > 0 && !_presentor._hurrying;
      final isRelease =
          event is ScriptEnded ||
          event is ScriptPaused ||
          event is ScriptResumed;
      if (!isSeen && !(isReview != null && isRelease)) return;
      if (isSeen) isReview = _presentor._parked != null;
      _presentor._emit(
        PresentationScriptEvent(player, event, isReview: isReview!),
      );
    });
  }

  @override
  void cue(String key, StudioKind kind, Duration ago) {
    if (_presentor._playingForward == 0 || _presentor._listeners.isEmpty) {
      return;
    }
    if (_presentor._parked != null && _presentor._hurrying) return;
    if (!_presentor._awake.value || _presentor._watching > 0) {
      _presentor._restingCues.add((key, kind, ago));
      return;
    }
    _presentor._tellCue(key, kind, _presentor._elapsed - ago);
  }

  @override
  void withdraw(Animator owner, Set<String> keys) {
    if (_presentor._parked != null) return;
    if (!identical(owner, _presentor._activeAnimator)) return;
    _presentor._restingCues.removeWhere((cue) => keys.contains(cue.$1));
    _presentor._emit(PresentationWithdrawal(keys, isReview: false));
  }
}
