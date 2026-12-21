import "dart:math";

import "package:clock/clock.dart";
import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";

/// Told the cue of a stage, beat or mark that started while a [Presentor]
/// played forward: its key, which it is, and the moment it started on the
/// clock of [Presentor.elapsed] ([Presentor.addCueListener]).
typedef PresentationCueListener = void Function(StudioCue cue);

/// Shows a deck as one script over one world: the [signals] hold the world,
/// every slide is a chapter of the script, and a position is a chapter, a
/// stage and a time.
///
/// Playing on, as [tick] and [nextStage] do, carries the world from one
/// chapter into the next. Landing anywhere else, as [jumpTo] and going back
/// do, starts from the world the [playthrough] has at the start of that
/// chapter, so every way of reaching a position shows the same world.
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
  /// times [Animator.framesPerSecond], so frames are counted exactly and a
  /// long presentation never drifts off the talk's frame grid.
  int _partFrame = 0;

  /// The index of the slide being presented, from 0.
  int get currentSlideIndex => _currentSlideIndex;

  /// The real time the presentation has been running, from its ticker.
  ///
  /// Unlike animation time this does not jump when stages are skipped or
  /// replayed.
  Duration get elapsed => _elapsed;

  /// How long the current stage has played since next was pressed for it,
  /// as [Animator.stageTime].
  Duration get stageTime => _activeAnimator?.stageTime ?? Duration.zero;

  final _position = ValueNotifier(PresentationPosition.start);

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

  bool get _isSettled =>
      autoplay == null &&
      _keptAwake == 0 &&
      (_activeAnimator?.isSettled(signals) ?? true) &&
      !signals.hasWatchedComputedSignals;

  /// The slide and stage that are shown, updated after every navigation.
  ValueListenable<PresentationPosition> get position => _position;

  void _updatePosition() {
    _position.value = PresentationPosition(
      _currentSlideIndex,
      _activeAnimator?.stage ?? 0,
    );
  }

  final _animators = <int, Animator>{};

  final _hurries = _Hurries();

  /// Tells its listeners when next is pressed on a stage that still moves,
  /// just before that plays it to its end at once: what was to be heard or
  /// shown at a later moment of the stage has no moment any more.
  Listenable get hurries => _hurries;

  final _cueListeners = <PresentationCueListener>[];
  int _playingForward = 0;

  /// The cues told while the presentation rested, each with how long
  /// before the moment it plays to it started: the tick that wakes it
  /// plays no time, so they started at that tick.
  final _restingCues = <(String, StudioKind, Duration)>[];

  /// Calls [listener] with the cue of every stage, beat and mark that
  /// starts while the presentation plays forward, by ticking or by pressing
  /// next: its key, which it is, and the moment it started on the clock of
  /// [elapsed], such as for the sounds of a film made of it. A beat's marks
  /// and its end ([ScriptKey.end]) are told as the beat starts, with the
  /// moments still to come. A presentation plays no sound itself: an app
  /// that does so live follows these cues ([LiveSound]). A loop's beat calls
  /// it each round, with its round in the key. A stage pressed while the
  /// presentation rests starts on the tick that wakes it, and is told then.
  /// What a jump or going back plays again to show a position is not told.
  void addCueListener(PresentationCueListener listener) =>
      _cueListeners.add(listener);

  /// Stops calling [listener] ([addCueListener]).
  void removeCueListener(PresentationCueListener listener) =>
      _cueListeners.remove(listener);

  /// Tells every cue listener that [key] started [ago] before the moment
  /// the presentation is playing to, while it plays forward
  /// ([addCueListener]); a negative [ago] is a moment still to come, such
  /// as the end of a beat. Only the animator calls it, as a stage or beat
  /// starts.
  @internal
  void cue(String key, StudioKind kind, Duration ago) {
    if (_playingForward == 0 || _cueListeners.isEmpty) return;
    if (!_awake.value) {
      _restingCues.add((key, kind, ago));
      return;
    }
    _tell(key, kind, _elapsed - ago);
  }

  void _tell(String key, StudioKind kind, Duration at) {
    final cue = (key: key, kind: kind, at: at);
    for (final listener in List.of(_cueListeners)) {
      listener(cue);
    }
  }

  /// Tells the cues held while the presentation rested, at the tick that
  /// woke it.
  void _tellRestingCues() {
    if (_restingCues.isEmpty) return;
    final cues = List.of(_restingCues);
    _restingCues.clear();
    for (final (key, kind, ago) in cues) {
      _tell(key, kind, _elapsed - ago);
    }
  }

  T _forward<T>(T Function() play) {
    _playingForward++;
    try {
      return play();
    } finally {
      _playingForward--;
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

  R _seeded<R>(R Function() body) => withRandom(_random, body);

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
    animator.restart(_refFor(animator));
    return animator;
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
        _seeded(() => animator.skipTo(_refFor(animator), stage));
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
  AnimationRef get animationRef => _refFor(_activeAnimator!);

  AnimationRef _refFor(Animator animator) => AnimationRef(
    signals: signals,
    presentor: this,
    animator: animator,
    scope: "",
  );

  /// Advances the active slide's animation to [elapsed], and updates
  /// [awake].
  ///
  /// The animation plays whole frames of the talk
  /// ([Animator.framesPerSecond]): the frames nearest to the real time that
  /// passed, so a press of the presenter lands on a frame of the talk's
  /// grid as a film's does.
  ///
  /// When the animation finishes after the presenter has moved past at least
  /// one stage of the slide (an exit animation), the presentation continues
  /// with the next slide. A slide that finishes without any stage stays on
  /// screen until the next [nextStage].
  void tick(Duration elapsed) {
    final deltaTime = _resuming ? Duration.zero : elapsed - _elapsed;
    _resuming = false;
    _elapsed = elapsed;
    _soughtTime = null;
    const second = 1000000;
    _partFrame += deltaTime.inMicroseconds * Animator.framesPerSecond;
    final frames = (_partFrame + second ~/ 2) ~/ second;
    _partFrame -= frames * second;
    _tellRestingCues();
    _forward(() {
      _play(frames);
      _playOnByItself();
    });
    _awake.value = !_isSettled;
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
    if (animator.stageFrames < step.lengthFrames) return;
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
    _currentSlideIndex = 0;
    _animators.clear();
    _soughtTime = null;
    signals.patchAll(playthrough.worldAt(0));
    _begin(0);
    _play(0);
    _updatePosition();
    notifyListeners();
  }

  void _play(int frames) {
    final animator = _activeAnimator;
    if (animator == null) return;

    final result = _seeded(
      () => animator.tickFrames(_refFor(animator), frames),
    );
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
  void jumpTo(PresentationPosition target, {Duration? time}) {
    _restingCues.clear();
    final slide = target.slide.clamp(0, slides.length - 1);
    final stage = min(target.stage, playthrough.stageCount(slide) - 1);

    if (time == null) {
      // The world at the end of a stage is kept by the playthrough, so the
      // slide shows at once; its animation plays to the stage when it is
      // first needed.
      _currentSlideIndex = slide;
      _animators.clear();
      _unplayedStage = stage;
      _soughtTime = null;
      signals.patchAll(playthrough.worldAtEndOf(slide, stage));
      _position.value = PresentationPosition(slide, stage);
      wake();
      notifyListeners();
      return;
    }

    final steps = jumpingTo(PresentationPosition(slide, stage), time: time);
    for (final _ in steps) {}
  }

  /// Makes the [jumpTo] of [target] at [time] a few frames of the talk per
  /// step of the result, so whoever reads it can stop in between and go on
  /// later. The jump is made once the result ends; until then the
  /// presentation stands somewhere on the way.
  Iterable<void> jumpingTo(
    PresentationPosition target, {
    required Duration time,
  }) sync* {
    _restingCues.clear();
    final slide = target.slide.clamp(0, slides.length - 1);
    final stage = min(target.stage, playthrough.stageCount(slide) - 1);
    final Iterator<void> frames;
    if (_playsOnFrom(slide, stage, time) || _playsOnTo(slide, stage)) {
      final animator = _activeAnimator!;
      frames = animator
          .playingOnTo(
            _refFor(animator),
            stage: stage,
            time: time,
            lengths: [
              for (final step in playthrough.steps(slide)) step.lengthFrames,
            ],
          )
          .iterator;
    } else {
      _currentSlideIndex = slide;
      _animators.removeWhere((index, _) => index != slide);
      final animator = _rewind(slide);
      frames = animator
          .seeking(_refFor(animator), stage: stage, time: time)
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
    _currentSlideIndex++;

    if (currentSlide != null) _begin(currentSlideIndex);
    _soughtTime = null;

    _play(0);
    _updatePosition();
    notifyListeners();
  }

  /// Moves back to the previous slide and shows it at its last stage.
  void previousSlide({bool tick = true}) {
    _restingCues.clear();
    if (_currentSlideIndex == 0) return;
    _currentSlideIndex = min(_currentSlideIndex, slides.length) - 1;

    _animators.removeWhere((index, _) => index > _currentSlideIndex);
    _showLastStage(_currentSlideIndex);

    if (tick) _play(0);
    _updatePosition();
    wake();
    notifyListeners();
  }

  void _showLastStage(int index) {
    _soughtTime = null;
    final animator = _rewind(index);
    _seeded(() => animator.skipToLastStage(_refFor(animator)));
  }

  /// Moves to the next stage, or to the next slide after the last stage.
  void nextStage() {
    final animator = _activeAnimator;
    if (animator == null) return;
    _soughtTime = null;
    if (!animator.waitsForInput) _hurries.tell();
    if (_forward(() => _seeded(() => animator.nextStage(_refFor(animator))))) {
      _updatePosition();
      wake();
      return;
    }

    nextSlide();
  }

  /// Moves back one stage, or to the last stage of the slide before.
  void previousStage() {
    _restingCues.clear();
    final animator = _activeAnimator;
    _soughtTime = null;
    if (animator != null) _random = Playthrough.randomFor(_currentSlideIndex);
    if (animator != null &&
        _seeded(() => animator.previousStage(_refFor(animator)))) {
      _updatePosition();
      wake();
      return;
    }

    previousSlide();
  }

  /// Moves on to the first stage of the next slide, skipping the stages
  /// this slide has left: the next slide's page turns in from the world
  /// this slide leaves at its end, as it does when next is pressed past its
  /// last stage. On the last slide it shows that slide's last stage.
  void skipToNextSlide() {
    final slide = min(_currentSlideIndex, slides.length - 1);
    if (slide == slides.length - 1) {
      jumpTo(PresentationPosition(slide, playthrough.stageCount(slide) - 1));
      return;
    }
    jumpTo(PresentationPosition(slide + 1), time: Duration.zero);
  }

  /// Moves back to the first stage of the slide before, skipping the
  /// stages of this one, at once as going back does. On the first slide it
  /// shows that slide's first stage.
  void skipToPreviousSlide() {
    jumpTo(PresentationPosition(max(0, _currentSlideIndex - 1)));
  }

  @override
  void dispose() {
    talkClock.dispose();
    signals.activity.removeListener(wake);
    _position.dispose();
    _hurries.dispose();
    _awake.dispose();
    super.dispose();
  }
}

class _Hurries extends ChangeNotifier {
  void tell() => notifyListeners();
}
