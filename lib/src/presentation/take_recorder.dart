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
///
/// Only a [Presentor.tick] finds out whether the time since the one before was
/// played or held. What happens between two of them keeps its own moment, and
/// is written in order with the next one or as the take ends.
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

  /// When what is due began to stand still, on the clock of the take.
  Duration? _stillAt;

  /// Up to when it is known what the talk played, and how far into its stage it
  /// was there.
  Duration _seenAt = Duration.zero;
  Duration _seen = Duration.zero;

  /// What happened since then.
  final _unsettled = <_Happening>[];

  /// The moment of what is being written of it, and how much of the time until
  /// there the stage shown by then plays as well.
  Duration? _moment;
  Duration _lead = Duration.zero;

  /// What is known of the time it happened in: whether the talk was held, and
  /// whether what was shown in the end moved.
  ({bool isHeld, bool isMoving})? _settled;
  bool _paused = false;
  bool _hurrying = false;
  bool _moved = false;
  int _burst = 0;
  bool _burstOpen = false;
  bool _ended = false;
  Future<void>? _saving;
  final _due = <_DueCue>[];
  _Aside? _aside;
  int _accepted = 0;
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
      ..awake.addListener(_awakeOrNot)
      ..held.addListener(_heldOrNot)
      ..ticking.addListener(_tickedOrNot)
      ..talkClock.addListener(_pausedOrNot);
    if (before != null &&
        before.signals.overrides != presentor.signals.overrides) {
      liveOnly("The times of the talk changed during the performance");
    }
    _standStill(_watch.elapsed);
    _record(before == null ? VisitEntry.start : VisitEntry.reload, _look());
    _restOrNot(_look());
    _pausedOrNot();
    _see();
    final ended = [
      presentor.listen(_hear),
      for (final source in sources) source.record(this),
    ];
    scheduleMicrotask(_tell);
    var following = true;
    void unfollow() {
      if (!following) return;
      _settleNow();
      following = false;
      if (_unfollow == unfollow) _unfollow = null;
      for (final end in ended) {
        end();
      }
      presentor
        ..removeListener(_changed)
        ..position.removeListener(_arrive)
        ..parked.removeListener(_parked)
        ..awake.removeListener(_awakeOrNot)
        ..held.removeListener(_heldOrNot)
        ..ticking.removeListener(_tickedOrNot)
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
    final moment = at ?? _clock;
    if (moment > _last) _last = moment;
    sink.add(record(++_order, _last));
  }

  /// The moment of the take that something is recorded at.
  Duration get _clock => _moment ?? _watch.elapsed;

  /// Whether a tick still has to tell what the time since the one before was.
  bool get _isBetweenTicks =>
      _unfollow != null &&
      _presentor!.awake.value &&
      !_presentor!.ticking.value;

  /// Has [record] write what happens now, as soon as what came before it is
  /// known. It [leaves] when the stage that was shown no longer plays on.
  void _happens(void Function(_Look look) record, {bool leaves = false}) {
    if (!isRecording) return;
    final look = _look();
    if (!_isBetweenTicks) return record(look);
    _unsettled.add((
      at: _watch.elapsed,
      leaves: leaves,
      record: () => record(look),
    ));
  }

  _Look _look() {
    final presentor = _presentor!;
    final at = presentor.position.value;
    return (
      at: at,
      shown: _shown(presentor, at),
      time: presentor.stageTime,
      animator: _animatorOf(presentor),
      isParked: presentor.parked.value != null,
      isAwake: presentor.awake.value,
      isHeld: presentor.held.value,
      burst: _burstOpen ? _burst : null,
    );
  }

  void _see() {
    _seenAt = _watch.elapsed;
    _seen = _look().shown.within;
  }

  void _tickedOrNot() {
    final presentor = _presentor!;
    if (presentor.ticking.value) return _settle(isHeld: presentor.held.value);
    _seen = _look().shown.within;
  }

  /// Settles what happened since the last tick when none may come any more.
  void _settleNow() {
    if (_ended || !_isBetweenTicks) return;
    final presentor = _presentor!;
    _settle(isHeld: presentor.held.value || presentor.isWaiting);
  }

  /// A tick that comes this much later than what it makes move shows as a
  /// stage that stands still.
  static final _late = 2.frames;

  /// Writes what happened since the last tick, now that it is known whether the
  /// talk was held in that time. Otherwise it was played, unless it rested.
  ///
  /// The time that is played goes all to what is shown in the end. So whatever
  /// was left in between stands still from the last tick on, and so does
  /// everything in time that was not played.
  void _settle({required bool isHeld}) {
    final (from, now) = (_seenAt, _watch.elapsed);
    final happened = [..._unsettled];
    _unsettled.clear();
    final plays = !isHeld && !_presentor!.isResuming;
    final left = plays ? happened.lastIndexWhere((it) => it.leaves) : -1;
    final goesOn = plays && left < 0;
    final until = plays && !goesOn
        ? happened.firstWhere((it) => it.leaves).at
        : now;
    final isLate = until - from > _late;
    if (!isHeld) _goOn(from);
    _stillAt ??= from;
    _playDue();
    final stops = _running && !goesOn && (isHeld || isLate);
    final changes = isHeld != _held && (isHeld || goesOn);
    if (stops || changes) {
      _addLocal(_seen, at: from, isRunning: goesOn, isHeld: isHeld);
    }
    _settled = (isHeld: isHeld, isMoving: plays || !isHeld && !isLate);
    if (goesOn) _stillAt = null;
    for (final (index, it) in happened.indexed) {
      _moment = it.at;
      if (plays && index >= left) _lead = it.at - from;
      it.record();
      if (plays && index == left) _stillAt = null;
    }
    _moment = _settled = null;
    _lead = Duration.zero;
    if (!isHeld) _goOn(now);
    _seenAt = now;
    if (!plays) _restOrNot(_look());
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
    final outcome = "$id/${++_accepted}";
    _happens((_) {
      _playDue();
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
    });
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
    _happens((_) {
      _playDue();
      _add(
        (order, at) =>
            TakeCancel(order: order, at: at, target: target, reason: reason),
      );
    });
  }

  /// Records that from now on [what] cannot be played back, such as a camera
  /// that shows live. Say it without naming anyone.
  void liveOnly(String what) => _happens((_) {
    _playDue();
    _add((order, at) => TakeLiveOnly(order: order, at: at, what: what));
  });

  void _changed() {
    if (_moved) return;
    _happens(
      leaves: true,
      (look) => _record(
        look.time < _start ? VisitEntry.restart : VisitEntry.jump,
        look,
      ),
    );
  }

  /// How far into a stage a visit still begins at its start.
  static final _start = 100.ms;

  void _arrive() {
    _moved = true;
    scheduleMicrotask(() => _moved = false);
    _happens(_arrived, leaves: true);
  }

  void _arrived(_Look look) {
    final (before, now) = (_at!, look.at);
    final aside = _aside;
    if (aside != null &&
        !look.isParked &&
        now == aside.at &&
        look.animator == aside.animator) {
      return _record(VisitEntry.resume, look);
    }
    _record(
      now.isBefore(before)
          ? VisitEntry.back
          : _follows(before, now) && look.time < _start
          ? VisitEntry.next
          : VisitEntry.jump,
      look,
    );
  }

  static Animator? _animatorOf(Presentor presentor) =>
      presentor.currentSlide == null ? null : presentor.animationRef.animator;

  static bool _follows(PresentationPosition a, PresentationPosition b) =>
      b.slide == a.slide && b.stage == a.stage + 1 ||
      b.slide == a.slide + 1 && b.stage == 0;

  /// Records a visit of the stage that [look] shows.
  void _record(VisitEntry entry, _Look look) {
    final before = _at;
    final at = _at = look.at;
    final (:slide, :stage, :within) = look.shown;
    final key = _presentor!.playthrough.stageKey(slide, stage);
    final own = _cuesOf(key, look.burst);
    _due.removeWhere(own.contains);
    _playDue();
    final goesOn =
        entry == VisitEntry.next &&
        before?.slide == at.slide &&
        look.animator == _animator;
    if (!goesOn) _cut(_due);
    String? resumes;
    if (entry == VisitEntry.resume) {
      final aside = _aside!;
      resumes = aside.visit;
      _due.addAll([
        for (final (cue, left) in aside.due) cue.movedTo(_now + left),
      ]);
      _aside = null;
    } else if (!look.isParked) {
      _abandonAside();
    }
    _running = true;
    _held = false;
    _animator = look.animator;
    _add(
      (order, moment) => _visit = TakeVisit(
        order: order,
        at: moment,
        id: "v${++_visits}",
        key: key,
        slide: slide,
        stage: stage,
        within: _played(within),
        entry: entry,
        resumes: resumes,
      ),
    );
    _due.addAll(own);
    final (:isHeld, :isMoving) = _stateOf(look);
    if (!isMoving) _addLocal(within, isRunning: false, isHeld: isHeld);
  }

  ({bool isHeld, bool isMoving}) _stateOf(_Look look) =>
      _settled ?? (isHeld: look.isHeld, isMoving: !look.isHeld);

  /// How far into its stage the talk is where [within] was shown last, with the
  /// time that is played since.
  Duration _played(Duration within) =>
      _at!.slide < _presentor!.slides.length ? within + _lead : within;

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
  List<_DueCue> _cuesOf(String key, int? burst) {
    final first = _due.lastIndexWhere(
      (cue) =>
          cue.burst == burst && cue.kind == StudioKind.stage && cue.key == key,
    );
    return first < 0 ? const [] : _due.sublist(first);
  }

  void _parked() => _happens(_setAside, leaves: true);

  void _setAside(_Look look) {
    if (!look.isParked || _visit == null) return;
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
  Duration get _now => _stillAt ?? _clock;

  /// Between two ticks the next one tells how long it really was so.
  void _heldOrNot() {
    final presentor = _presentor!;
    if (!presentor.ticking.value) return;
    _standStill(_watch.elapsed);
    final look = _look();
    final isMoving =
        look.animator != _animator || (look.animator?.stage ?? 0) != _at!.stage;
    if (!isMoving) _restOrNot(look);
  }

  /// Has what is due stand still from [at] when the talk is held, and go on
  /// from there when it no longer is.
  void _standStill(Duration at) {
    if (!_presentor!.held.value) return _goOn(at);
    if (_stillAt != null) return;
    _stillAt = at;
    _playDue();
  }

  void _goOn(Duration at) {
    final since = _stillAt;
    if (since == null) return;
    _stillAt = null;
    for (final (index, cue) in _due.indexed) {
      _due[index] = cue.movedTo(cue.at + (at - since));
    }
  }

  void _awakeOrNot() {
    if (_presentor!.ticking.value) return _restOrNot(_look());
    _see();
  }

  /// Records that the stage shown stopped or went on, when it did.
  void _restOrNot(_Look look) {
    final running = look.isAwake && !look.isHeld;
    if ((running, look.isHeld) != (_running, _held)) _local(look);
  }

  /// Records how far the stage shown is, and whether it goes on.
  void _local(_Look look) {
    final (:isHeld, :isMoving) = _stateOf(look);
    _addLocal(
      _played(look.shown.within),
      isRunning: look.isAwake && isMoving,
      isHeld: isHeld,
    );
  }

  void _addLocal(
    Duration within, {
    required bool isRunning,
    required bool isHeld,
    Duration? at,
  }) {
    _playDue();
    _running = isRunning;
    _held = isHeld;
    _add(
      (order, moment) => TakeLocal(
        order: order,
        at: moment,
        visit: _visit!.id,
        within: within,
        running: isRunning,
        held: isHeld,
      ),
      at,
    );
  }

  void _pausedOrNot() {
    final paused = _presentor!.talkClock.state == TalkClockState.paused;
    if (paused == _paused) return;
    _paused = paused;
    _happens((_) {
      _playDue();
      _add((order, at) => TakePause(order: order, at: at, paused: paused));
    });
  }

  /// Next was pressed while the stage still moved: it stands at its end once
  /// this turn is over, and what it still had to play is cut.
  void _hurry() {
    _hurrying = true;
    TakeVisit? visit;
    _happens(leaves: true, (_) {
      _playDue();
      _cut(_due);
      visit = _visit;
    });
    scheduleMicrotask(() {
      _hurrying = false;
      _happens((look) {
        if (_visit == visit) _local(look);
      });
    });
  }

  void _hear(PresentationEvent event) {
    switch (event) {
      case PresentationCue(:final cue, isReview: false):
        _cued(cue);
      case PresentationWithdrawal(:final keys):
        _happens((_) => _withdraw(keys));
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
    final (burst, hurrying) = (_burst, _hurrying);
    final left = cue.at - _presentor!.elapsed;
    _happens((_) {
      final at = (_stillAt ?? _clock - _lead) + left;
      final due = _DueCue(cue.key, cue.kind, at, burst);
      if (hurrying &&
          cue.kind != StudioKind.stage &&
          ScriptKey.isWithin(cue.key, _visit!.key)) {
        return _cut([due]);
      }
      _due.add(due);
    });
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
    _settleNow();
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

/// What the presentation shows as something happens in it.
typedef _Look = ({
  PresentationPosition at,
  ({int slide, int stage, Duration within}) shown,
  Duration time,
  Animator? animator,
  bool isParked,
  bool isAwake,
  bool isHeld,
  int? burst,
});

/// Something that happened between two ticks, with what writes it.
typedef _Happening = ({Duration at, bool leaves, VoidCallback record});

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
