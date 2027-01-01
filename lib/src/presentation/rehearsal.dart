import "dart:async";
import "dart:convert";

import "package:clock/clock.dart";
import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/platform/saved_files.dart";

/// Where the rehearsals of a deck are kept between runs.
abstract interface class RehearsalLog {
  /// The rehearsals so far, empty when there are none yet. Fails when they
  /// are there but cannot be read now.
  Future<RehearsalHistory> load();

  /// Stores [history], replacing what was stored. Leaves that as it was when
  /// it fails.
  Future<void> save(RehearsalHistory history);
}

/// Keeps rehearsals as JSON in the file at [path], such as
/// `talks/intro/rehearsals.json`, so they can be committed and read by people
/// and tools, such as the `rehearsals` report.
class RehearsalFile implements RehearsalLog {
  /// Keeps rehearsals in the file at [path]. A file whose text holds no
  /// rehearsals counts as none, and gets `.old` after its name before a new
  /// one takes its place.
  RehearsalFile(this.path);

  /// The path of the JSON file.
  final String path;

  @override
  Future<RehearsalHistory> load() async {
    final text = readSaved(path);
    if (text == null) return RehearsalHistory();
    if (_historyIn(text) case final history?) return history;
    debugPrint(
      "Presentor: $path holds no rehearsals that can be read. It gets .old "
      "after its name once a rehearsal is saved.",
    );
    return RehearsalHistory();
  }

  static RehearsalHistory? _historyIn(String text) {
    try {
      return RehearsalHistory.fromJson(
        jsonDecode(text) as Map<String, Object?>,
      );
    } on Object {
      return null;
    }
  }

  @override
  Future<void> save(RehearsalHistory history) async {
    const encoder = JsonEncoder.withIndent("  ");
    replaceKnown(
      path,
      "${encoder.convert(history.toJson())}\n",
      isKnown: (text) => _historyIn(text) != null,
    );
  }
}

/// Records how long the presenter spends on each step, from the [talkClock],
/// and saves every run into [log].
///
/// Time counts while the clock runs, so a pause does not count. A visit
/// shorter than [minimumVisit], such as skipping through, is left out. The
/// run is saved after every step, after the runs [log] holds by then and with
/// the [plan] of the deck. A run that could not be saved goes along with the
/// next save, also one of a later run.
class RehearsalRecorder extends ChangeNotifier {
  /// Creates a recorder, which records from [start] to [stop].
  RehearsalRecorder({
    required this.talkClock,
    required this.log,
    required this.plan,
  }) {
    unawaited(_queue(_load));
  }

  /// The clock whose steps are recorded.
  final TalkClock talkClock;

  /// Where runs are saved.
  final RehearsalLog log;

  /// Makes the plan of the deck to save next to the runs.
  final DeckPlan Function() plan;

  /// The shortest visit to a step that counts.
  static const minimumVisit = Duration(seconds: 2);

  RehearsalRun? _run;
  var _unsaved = <RehearsalRun>{};
  RehearsalHistory? _kept;
  RehearsalHistory? _history;
  Object? _problem;
  Future<void> _work = Future.value();
  bool _isDisposed = false;

  /// Whether a run is being recorded.
  bool get isRecording => _run != null;

  /// The runs in [log] but the one being recorded, or null before they are
  /// read.
  RehearsalHistory? get history => _history;

  /// Why [log] could not be read or written the last time, or null when it
  /// could.
  Object? get problem => _problem;

  /// Starts a run, which counts each step from the next move on.
  void start() {
    if (isRecording) return;
    _run = RehearsalRun(started: clock.now());
    talkClock.onStepEnded(_record);
    _notify();
  }

  /// Counts the step shown now, saves the run and stops recording.
  Future<void> stop() {
    if (!isRecording) return Future.value();
    talkClock.removeOnStepEnded(_record);
    if (talkClock.state != TalkClockState.waiting) {
      _record(talkClock.shown, talkClock.stepTime);
    }
    _run = null;
    _notify();
    return _queue(() async {
      await _save();
      if (!isRecording) _history = _kept;
    });
  }

  void _record(PresentationPosition step, Duration time) {
    final run = _run;
    if (run == null || time < minimumVisit) return;
    final presentor = talkClock.presentor;
    if (step.slide >= presentor.slides.length) return;
    final key = presentor.playthrough.stageKey(step.slide, step.stage);
    run.steps.update(key, (spent) => spent + time, ifAbsent: () => time);
    _unsaved.add(run);
    unawaited(_queue(_save));
  }

  /// Does [work] once what was asked before is done.
  Future<void> _queue(Future<void> Function() work) =>
      _work = _work.then((_) async {
        try {
          await work();
          _problem = null;
        } on Object catch (error) {
          debugPrint("Presentor: the rehearsals are not kept: $error");
          _problem = error;
        }
        _notify();
      });

  Future<void> _load() async => _history = _kept = await log.load();

  Future<void> _save() async {
    if (_kept == null && _unsaved.isEmpty) return _load();
    if (_unsaved.isEmpty) return;
    final runs = _unsaved;
    _unsaved = {};
    try {
      final started = {for (final run in runs) run.started};
      final saved = await log.load();
      final history = RehearsalHistory(
        runs: [
          for (final run in saved.runs)
            if (!started.contains(run.started)) run,
          ...runs,
        ],
        plan: plan(),
      );
      await log.save(history);
      _kept = history;
    } on Object {
      _unsaved = {...runs, ..._unsaved};
      rethrow;
    }
  }

  void _notify() {
    if (!_isDisposed) notifyListeners();
  }

  /// Stops recording. What was recorded is still saved.
  @override
  void dispose() {
    _isDisposed = true;
    unawaited(stop());
    super.dispose();
  }
}

/// The plan of a talk and its rehearsals, for the presenter view.
///
/// The [plan] comes from the slides of [presentor], completed by
/// [plannedDuration]. With a [log], the presenter can rehearse: while
/// [isRehearsing], the time spent on each step is recorded into it, and
/// [usually] tells the time spent on a step in earlier rehearsals.
class TalkTiming extends ChangeNotifier {
  /// Creates the timing of [presentor].
  TalkTiming({required this.presentor, this.plannedDuration, this.log}) {
    _recorder?.addListener(notifyListeners);
  }

  /// The presentation timed.
  final Presentor presentor;

  /// The time planned for the whole talk, if any.
  final Duration? plannedDuration;

  /// Where rehearsals are kept, or `null` when the talk cannot be rehearsed.
  final RehearsalLog? log;

  /// The clock of the talk.
  TalkClock get clock => presentor.talkClock;

  /// Read from the slides' scripts when first asked.
  late final DeckPlan plan = presentor.slides.plan(
    total: plannedDuration,
    playthrough: presentor.playthrough,
  );

  late final RehearsalRecorder? _recorder = switch (log) {
    null => null,
    final log => RehearsalRecorder(
      talkClock: clock,
      log: log,
      plan: () => plan,
    ),
  };

  /// Whether there is a [log] to rehearse into.
  bool get canRehearse => log != null;

  /// Whether a rehearsal is being recorded.
  bool get isRehearsing => _recorder?.isRecording ?? false;

  /// Why the rehearsals could not be read or saved the last time, or null
  /// when they could. The next step or rehearsal tries again.
  Object? get rehearsalProblem => _recorder?.problem;

  /// The time usually spent on the step with [key] in earlier rehearsals,
  /// or `null` before they are loaded or when none spent time on it.
  Duration? usually(String key) => _recorder?.history?.usually(key);

  /// Restarts the [clock] and records each step from the next move on.
  void startRehearsal() {
    if (!canRehearse || isRehearsing) return;
    clock.restart();
    _recorder?.start();
  }

  /// Saves the rehearsal and stops recording; the clock keeps going.
  Future<void> stopRehearsal() => _recorder?.stop() ?? Future.value();

  /// How far the talk is off its plan at the shown step: positive when
  /// behind, once the step should have ended, negative when ahead, while it
  /// should not have started yet, and zero in between. `null` without a
  /// plan or while the clock waits.
  ///
  /// A talk started halfway, such as a rehearsal of a few slides, counts
  /// from where that step starts in the plan.
  Duration? get offPlan {
    final started = clock.startedAt;
    if (!plan.hasPlan || started == null) return null;
    final from = plan.windowOf(started.slide, started.stage);
    final shown = clock.shown;
    final window = plan.windowOf(shown.slide, shown.stage);
    if (from == null || window == null) return null;
    final at = from.start + clock.elapsed;
    if (at > window.end) return at - window.end;
    if (at < window.start) return at - window.start;
    return Duration.zero;
  }

  @override
  void dispose() {
    _recorder?.dispose();
    super.dispose();
  }
}

/// Reads the plan of a deck from its slides.
extension DeckPlanning on List<Slide> {
  /// Every step of these slides with its [AnimationRef.plan], completed by
  /// [total], the time planned for the whole deck. Reads them from [playthrough],
  /// the play of these slides, or from their shared play
  /// ([Playthrough.shared]).
  DeckPlan plan({Duration? total, Playthrough? playthrough}) {
    final play = playthrough ?? Playthrough.shared(this);
    return DeckPlan(
      total: total,
      steps: [
        for (var slide = 0; slide < length; slide++)
          for (final (stage, step) in play.steps(slide).indexed)
            PlannedStep(
              key: play.stageKey(slide, stage),
              slide: slide,
              stage: stage,
              planned: step.planned,
              firstNote: step.notes.firstOrNull?.covered.text,
            ),
      ],
    );
  }
}
