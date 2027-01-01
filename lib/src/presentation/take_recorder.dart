import "dart:async";
import "dart:convert";

import "package:clock/clock.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/animation/animator.dart";
import "package:presentor/src/presentation/visit.dart";
import "package:presentor_timing/takes.dart";

/// Where a [TakeRecorder] writes a take, record by record.
abstract interface class TakeSink {
  /// Adds [record]. It returns at once and is saved soon after.
  void add(TakeRecord record);

  /// Saves what is left and lets go of the take. After it failed, calling it
  /// again tries what is left once more.
  Future<void> close();

  /// Lets go of the take as it is on disk, without what could not be saved.
  /// Does nothing after a [close] that saved everything.
  void abandon();
}

/// A durable sink that retains the exact source of a recorded sound.
abstract interface class TakeMediaSink implements TakeSink {
  /// Pins the original and any rendered pitch or stretch of [clip].
  void pinSound(PlacedClip clip);
}

/// Something of a performance besides its stages that a take records, such as
/// the scores or the scripts of a deck. It tells the recorder what it decided
/// with [TakeRecorder.accept] and never what it is about to do.
abstract interface class TakeSource {
  /// What names it in [TakeManifest.initial].
  String get name;

  /// What it holds as the take starts, as JSON.
  Object? get initial;

  /// Tells [recorder] what is accepted from now on, until the callback it
  /// gives is called.
  VoidCallback record(TakeRecorder recorder);
}

/// Adds a talk's own sources to a recording started in Studio. Put this in
/// [Deck.builder]. [create] is called once when the presentation starts
/// recording, and again if a reload replaces its [Presentor].
class TakeSources extends InheritedWidget {
  /// Adds the sources that [create] makes for the running presentation.
  const TakeSources({required this.create, required super.child, super.key});

  /// Makes the sources for a recording. Each needs its own name.
  final List<TakeSource> Function(Presentor presentor) create;

  /// The sources supplied by the talk around [context], if any.
  static TakeSources? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TakeSources>();

  @override
  bool updateShouldNotify(TakeSources oldWidget) => oldWidget.create != create;
}

/// Records one performance of a running [Presentor] as a take: every visit
/// of a stage and how far it was, the cues that came by or were cut, and the
/// outcomes that were accepted.
///
/// It only listens. The presentation plays the same with and without one, and
/// nothing is recorded until an app makes one because the presenter asked.
///
/// A mark is told as its beat starts, with a moment still to come. The
/// recorder waits for that moment, so a mark the presenter skips is recorded
/// as cut and never as played.
///
/// While the talk is held ([Presentor.held]) the take goes on, and the stage
/// it shows and the marks still to come stand still in it.
class TakeRecorder extends ChangeNotifier {
  /// Records the performance of the talk [talk] as the take [id], writing to
  /// the sink [open] gives once the presentation is there. [studio] is the
  /// studio layer the talk plays with.
  TakeRecorder({
    required this.id,
    required this.talk,
    required this.title,
    required this.open,
    StudioLayer? studio,
    this.capturesAudio = false,
  }) : studio = studio ?? StudioLayer.none;

  /// The id of the take.
  final String id;

  /// The id of the talk.
  final String talk;

  /// The title of the talk.
  final String title;

  /// The studio layer the talk plays with as the take starts.
  final StudioLayer studio;

  /// Whether this recorder observes the actual resolved audio output.
  final bool capturesAudio;

  /// Retains the source audio alongside the recording when its sink can.
  void pinSound(PlacedClip clip) {
    if (_sink case final TakeMediaSink sink) sink.pinSound(clip);
  }

  /// Opens the sink of the take that a manifest begins.
  final TakeSink Function(TakeManifest manifest) open;

  final Stopwatch _watch = clock.stopwatch();
  TakeSink? _sink;
  Presentor? _presentor;
  VoidCallback? _unfollow;
  int _order = 0;
  int _visits = 0;
  Duration _last = Duration.zero;
  TakeVisit? _visit;
  PresentationPosition? _at;

  /// What plays the visit shown. A visit set aside goes on with its own, and
  /// a jump to the same stage plays another.
  Animator? _animator;
  bool _running = true;
  bool _held = false;

  /// When the talk was held, on the clock of the take. What is due stands
  /// still from there.
  Duration? _heldAt;
  bool _paused = false;
  bool _hurrying = false;
  bool _moved = false;
  int _burst = 0;
  bool _burstOpen = false;
  bool _ended = false;
  Future<void>? _saving;
  final _due = <_DueCue>[];
  _Aside? _aside;
  final _outcomes = <String>{};
  final _deliveries = <String, String>{};

  /// Whether a performance is being recorded.
  bool get isRecording => _sink != null && !_ended;

  /// How long the take is so far.
  Duration get elapsed => _watch.elapsed;

  /// Records what [presentor] shows and what [sources] accept, until the
  /// callback it gives is called or the take is [close]d. A presentation that
  /// is made anew, such as after a change of its times, goes on in the same
  /// take when it is followed.
  VoidCallback follow(
    Presentor presentor, {
    List<TakeSource> sources = const [],
  }) {
    if (_ended) return () {};
    _unfollow?.call();
    final before = _presentor;
    _presentor = presentor;
    if (_sink == null) {
      _sink = open(_manifest(presentor, sources));
      _watch.start();
    }
    presentor
      ..addListener(_changed)
      ..position.addListener(_arrive)
      ..parked.addListener(_parked)
      ..awake.addListener(_restOrNot)
      ..held.addListener(_heldOrNot)
      ..talkClock.addListener(_pausedOrNot);
    if (before != null &&
        before.signals.overrides != presentor.signals.overrides) {
      liveOnly("The times of the talk changed during the performance");
    }
    _standStill(_watch.elapsed);
    _record(before == null ? VisitEntry.start : VisitEntry.reload);
    _restOrNot();
    _pausedOrNot();
    final ended = [
      presentor.listen(_hear),
      for (final source in sources) source.record(this),
    ];
    scheduleMicrotask(_tell);
    var following = true;
    void unfollow() {
      if (!following) return;
      following = false;
      if (_unfollow == unfollow) _unfollow = null;
      for (final end in ended) {
        end();
      }
      presentor
        ..removeListener(_changed)
        ..position.removeListener(_arrive)
        ..parked.removeListener(_parked)
        ..awake.removeListener(_restOrNot)
        ..held.removeListener(_heldOrNot)
        ..talkClock.removeListener(_pausedOrNot);
    }

    return _unfollow = unfollow;
  }

  TakeManifest _manifest(Presentor presentor, List<TakeSource> sources) =>
      TakeManifest(
        id: id,
        talk: talk,
        title: title,
        started: clock.now(),
        slides: [for (final slide in presentor.slides) slide.id],
        played: presentor.signals.overrides,
        studio: studio,
        library: studio.library.sounds.keys.toList()..sort(),
        initial: {
          if (capturesAudio) "audio": 1,
          for (final source in sources) source.name: source.initial,
        },
      );

  void _tell() {
    if (!_ended) notifyListeners();
  }

  void _add(
    TakeRecord Function(int order, Duration at) record, [
    Duration? at,
  ]) {
    final sink = _sink;
    if (sink == null || _ended) return;
    final moment = at ?? _watch.elapsed;
    if (moment > _last) _last = moment;
    sink.add(record(++_order, _last));
  }

  /// Records that [operation], a name and a version such as `award@1`, was
  /// accepted with [result], and gives the id of the outcome. Call it once
  /// the outcome holds, never for a request that may still be refused.
  ///
  /// [corrects] is the id of the outcome it takes back. [delivery] names the
  /// request it answers: a second call with the same one records nothing and
  /// gives the id of the first. [motion] holds the choices made for what it
  /// started to move, such as a random variant.
  ///
  /// Results stay on this computer with the take.
  ///
  /// Throws a [FormatException] for a badly named operation and an
  /// [ArgumentError] for a result that is no JSON or an unknown [corrects].
  String accept({
    required String operation,
    required Map<String, Object?> result,
    TakeOrigin origin = TakeOrigin.presenter,
    String? corrects,
    String? delivery,
    Map<String, Object?>? motion,
  }) {
    if (_deliveries[delivery] case final before?) return before;
    TakeOutcome.checkOperation(operation);
    final (kept, moved) = (_json(result, "result"), _json(motion, "motion"));
    if (corrects != null && !_outcomes.contains(corrects)) {
      throw ArgumentError.value(corrects, "corrects", "Not in this take");
    }
    _playDue();
    final outcome = "$id/${_order + 1}";
    _add(
      (order, at) => TakeOutcome(
        order: order,
        at: at,
        id: outcome,
        visit: _visit!.id,
        operation: operation,
        result: kept!,
        origin: origin,
        corrects: corrects,
        delivery: delivery,
        motion: moved,
      ),
    );
    _outcomes.add(outcome);
    if (delivery != null) _deliveries[delivery] = outcome;
    return outcome;
  }

  static Map<String, Object?>? _json(Map<String, Object?>? value, String name) {
    if (value == null) return null;
    try {
      return (jsonDecode(jsonEncode(value)) as Map).cast();
    } on JsonUnsupportedObjectError catch (error) {
      throw ArgumentError.value(value, name, "Not JSON: ${error.cause}");
    }
  }

  /// Records that what the outcome [target] started was stopped, for
  /// [reason]. The outcome itself holds; use [accept] with `corrects` to take
  /// it back.
  void cancel(String target, {required String reason}) {
    if (!_outcomes.contains(target)) {
      throw ArgumentError.value(target, "target", "Not in this take");
    }
    _playDue();
    _add(
      (order, at) =>
          TakeCancel(order: order, at: at, target: target, reason: reason),
    );
  }

  /// Records that from now on [what] cannot be played back, such as a camera
  /// that shows live. Say it without naming anyone.
  void liveOnly(String what) =>
      _add((order, at) => TakeLiveOnly(order: order, at: at, what: what));

  void _changed() {
    if (_moved) return;
    _record(
      _presentor!.stageTime < _start ? VisitEntry.restart : VisitEntry.jump,
    );
  }

  /// How far into a stage a visit still begins at its start.
  static final _start = 100.ms;

  void _arrive() {
    _moved = true;
    scheduleMicrotask(() => _moved = false);
    final presentor = _presentor!;
    final (before, now) = (_at!, presentor.position.value);
    final aside = _aside;
    if (aside != null &&
        presentor.parked.value == null &&
        now == aside.at &&
        _animatorOf(presentor) == aside.animator) {
      return _record(VisitEntry.resume);
    }
    _record(
      now.isBefore(before)
          ? VisitEntry.back
          : _follows(before, now) && presentor.stageTime < _start
          ? VisitEntry.next
          : VisitEntry.jump,
    );
  }

  static Animator? _animatorOf(Presentor presentor) =>
      presentor.currentSlide == null ? null : presentor.animationRef.animator;

  static bool _follows(PresentationPosition a, PresentationPosition b) =>
      b.slide == a.slide && b.stage == a.stage + 1 ||
      b.slide == a.slide + 1 && b.stage == 0;

  /// Records a visit of the stage shown now.
  void _record(VisitEntry entry) {
    final presentor = _presentor!;
    final before = _at;
    final at = _at = presentor.position.value;
    final (:slide, :stage, :within) = _shown(presentor, at);
    final key = presentor.playthrough.stageKey(slide, stage);
    final own = _cuesOf(key);
    _due.removeWhere(own.contains);
    _playDue();
    final goesOn =
        entry == VisitEntry.next &&
        before?.slide == at.slide &&
        _animatorOf(presentor) == _animator;
    if (!goesOn) _cut(_due);
    String? resumes;
    if (entry == VisitEntry.resume) {
      final aside = _aside!;
      resumes = aside.visit;
      _due.addAll([
        for (final (cue, left) in aside.due) cue.movedTo(_now + left),
      ]);
      _aside = null;
    } else if (presentor.parked.value == null) {
      _abandonAside();
    }
    _running = true;
    _held = false;
    _animator = _animatorOf(presentor);
    _add(
      (order, moment) => _visit = TakeVisit(
        order: order,
        at: moment,
        id: "v${++_visits}",
        key: key,
        slide: slide,
        stage: stage,
        within: within,
        entry: entry,
        resumes: resumes,
      ),
    );
    _due.addAll(own);
    if (presentor.held.value) _restOrNot();
  }

  /// What [at] shows. Past the last slide, that slide stays at its end.
  static ({int slide, int stage, Duration within}) _shown(
    Presentor presentor,
    PresentationPosition at,
  ) {
    if (at.slide < presentor.slides.length) {
      return (slide: at.slide, stage: at.stage, within: presentor.stageTime);
    }
    final slide = presentor.slides.length - 1;
    final steps = presentor.playthrough.steps(slide);
    return (
      slide: slide,
      stage: steps.length - 1,
      within: steps.last.lengthFrames.frames,
    );
  }

  /// The cues told with the move to the stage of [key], before the move
  /// itself was: from the last cue of that stage in this turn on.
  List<_DueCue> _cuesOf(String key) {
    if (!_burstOpen) return const [];
    final first = _due.lastIndexWhere(
      (cue) =>
          cue.burst == _burst && cue.kind == StudioKind.stage && cue.key == key,
    );
    return first < 0 ? const [] : _due.sublist(first);
  }

  void _parked() {
    final presentor = _presentor!;
    if (presentor.parked.value == null || _visit == null) return;
    _playDue();
    final now = _now;
    _aside = _Aside(
      visit: _visit!.id,
      at: _at!,
      animator: _animator,
      due: [for (final cue in _due) (cue, cue.at - now)],
    );
    _due.clear();
  }

  void _abandonAside() {
    final aside = _aside;
    _aside = null;
    if (aside == null) return;
    _cut([for (final (cue, _) in aside.due) cue], visit: aside.visit);
  }

  /// The moment of the take that what is due is counted to.
  Duration get _now => _heldAt ?? _watch.elapsed;

  void _heldOrNot() {
    final presentor = _presentor!;
    final now = _watch.elapsed - presentor.heldAgo;
    final at = now > _last ? now : _last;
    _standStill(at);
    final animator = _animatorOf(presentor);
    final isMoving =
        animator != _animator || (animator?.stage ?? 0) != _at!.stage;
    if (!isMoving) _restOrNot(at);
  }

  /// Has what is due stand still from [at] when the talk is held, and go on
  /// from there when it no longer is.
  void _standStill(Duration at) {
    final since = _heldAt;
    if (_presentor!.held.value == (since != null)) return;
    if (since == null) {
      _heldAt = at;
      return _playDue();
    }
    _heldAt = null;
    for (final (index, cue) in _due.indexed) {
      _due[index] = cue.movedTo(cue.at + (at - since));
    }
  }

  /// Records that the stage shown stopped or went on, when it did.
  void _restOrNot([Duration? at]) {
    final held = _presentor!.held.value;
    final running = _presentor!.awake.value && !held;
    if ((running, held) != (_running, _held)) _local(at);
  }

  /// Records how far the stage shown is, and whether it goes on.
  void _local([Duration? at]) {
    _playDue();
    final presentor = _presentor!;
    _held = presentor.held.value;
    _running = presentor.awake.value && !_held;
    final within = _shown(presentor, _at!).within;
    _add(
      (order, moment) => TakeLocal(
        order: order,
        at: moment,
        visit: _visit!.id,
        within: within,
        running: _running,
        held: _held,
      ),
      at,
    );
  }

  void _pausedOrNot() {
    final paused = _presentor!.talkClock.state == TalkClockState.paused;
    if (paused == _paused) return;
    _paused = paused;
    _playDue();
    _add((order, at) => TakePause(order: order, at: at, paused: paused));
  }

  /// Next was pressed while the stage still moved: it stands at its end once
  /// this turn is over, and what it still had to play is cut.
  void _hurry() {
    _playDue();
    _cut(_due);
    _hurrying = true;
    final visit = _visit;
    scheduleMicrotask(() {
      _hurrying = false;
      if (_visit != visit || _presentor == null) return;
      _local();
    });
  }

  void _hear(PresentationEvent event) {
    switch (event) {
      case PresentationCue(:final cue, isReview: false):
        _cued(cue);
      case PresentationWithdrawal(:final keys):
        _withdraw(keys);
      case PresentationHurry():
        _hurry();
      case PresentationCue() || PresentationScriptEvent():
    }
  }

  void _cued(StudioCue cue) {
    if (!_burstOpen) {
      _burstOpen = true;
      _burst++;
      scheduleMicrotask(() => _burstOpen = false);
    }
    final due = _DueCue(
      cue.key,
      cue.kind,
      _now + (cue.at - _presentor!.elapsed),
      _burst,
    );
    if (_hurrying &&
        cue.kind != StudioKind.stage &&
        ScriptKey.isWithin(cue.key, _visit!.key)) {
      return _cut([due]);
    }
    _due.add(due);
  }

  /// Records the cues whose moment has come.
  void _playDue() {
    final now = _now;
    final played = [
      for (final cue in _due)
        if (cue.at <= now) cue,
    ]..sort((a, b) => a.at.compareTo(b.at));
    _due.removeWhere(played.contains);
    for (final cue in played) {
      _addCue(cue, reached: true, at: cue.at);
    }
  }

  void _withdraw(Set<String> keys) {
    final withdrawn = _due.where((cue) => keys.contains(cue.key)).toList();
    _due.removeWhere(withdrawn.contains);
    _playDue();
    for (final cue in withdrawn) {
      _addCue(cue, reached: false);
    }
  }

  void _cut(List<_DueCue> cues, {String? visit}) {
    for (final cue in [...cues]) {
      _addCue(cue, reached: false, visit: visit);
    }
    _due.removeWhere(cues.contains);
  }

  void _addCue(
    _DueCue cue, {
    required bool reached,
    Duration? at,
    String? visit,
  }) => _add(
    (order, at) => TakeCue(
      order: order,
      at: at,
      visit: visit ?? _visit!.id,
      key: cue.key,
      kind: cue.kind,
      reached: reached,
    ),
    at,
  );

  /// Stops recording and saves the take. Safe to call more than once: after
  /// it failed, it tries to save what is left again.
  Future<void> close() {
    if (!_ended) _end();
    return _saving ??= _save();
  }

  Future<void> _save() async {
    try {
      await _sink?.close();
    } on Object {
      _saving = null;
      rethrow;
    }
  }

  void _end() {
    if (_sink == null) {
      _ended = true;
      return;
    }
    _playDue();
    _cut(_due);
    _abandonAside();
    _unfollow?.call();
    _add((order, at) => TakeEnd(order: order, at: at));
    _ended = true;
    _watch.stop();
    scheduleMicrotask(notifyListeners);
  }

  @override
  void dispose() {
    _sink?.abandon();
    super.dispose();
  }
}

/// A cue that was told, with the moment on the take's clock it is due.
class _DueCue {
  const _DueCue(this.key, this.kind, this.at, this.burst);

  final String key;
  final StudioKind kind;
  final Duration at;

  /// The turn of the event loop it was told in.
  final int burst;

  _DueCue movedTo(Duration at) => _DueCue(key, kind, at, burst);
}

/// A visit the presenter set aside, with what it still had to play and how
/// long until then.
class _Aside {
  const _Aside({
    required this.visit,
    required this.at,
    required this.animator,
    required this.due,
  });

  final String visit;
  final PresentationPosition at;
  final Animator? animator;
  final List<(_DueCue, Duration)> due;
}

/// Has the presentation below record itself into [recorder].
class TakeRecorderScope extends InheritedWidget {
  /// Provides [recorder] to [child], or nothing to record into.
  const TakeRecorderScope({
    required this.recorder,
    required super.child,
    super.key,
  });

  /// The recorder, or null while nothing is recorded.
  final TakeRecorder? recorder;

  /// The recorder around [context], or null.
  static TakeRecorder? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TakeRecorderScope>()?.recorder;

  @override
  bool updateShouldNotify(TakeRecorderScope old) => old.recorder != recorder;
}

/// The dock's button that shows a take is being recorded and stops it.
/// Nothing while none is.
class TakeRecorderButton extends StatelessWidget {
  /// Creates the button.
  const TakeRecorderButton({super.key});

  @override
  Widget build(BuildContext context) {
    final recorder = TakeRecorderScope.maybeOf(context);
    if (recorder == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: recorder,
      builder: (context, _) => recorder.isRecording
          ? DockButton(
              key: const ValueKey("stop_take"),
              icon: Icons.fiber_manual_record_rounded,
              label: "Recording this performance, stop and save it",
              keyLabel: "Rec",
              active: true,
              onPressed: () => recorder.close().ignore(),
            )
          : const SizedBox.shrink(),
    );
  }
}
