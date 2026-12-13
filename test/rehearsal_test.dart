import "package:clock/clock.dart";
import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

class _Named extends Slide {
  const _Named(this.label, {this.plans = const []}) : id = label ?? "_Named";

  @override
  final String id;

  @override
  final String? label;

  /// The plan of each stage, `null` for a stage without one.
  final List<Duration?> plans;

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    for (final (index, plan) in plans.indexed) {
      yield* ref.stage("stage_${index + 1}", (ref) sync* {
        if (plan != null) ref.plan(plan);
      });
    }
  }
}

class _MemoryLog implements RehearsalLog {
  RehearsalHistory stored = RehearsalHistory();

  @override
  Future<RehearsalHistory> load() async => stored;

  @override
  Future<void> save(RehearsalHistory history) async => stored = history;
}

void main() {
  test("a step is keyed by the key of its stage", () {
    final slides = [
      const _Named("Intro", plans: [null, null]),
      const _Named("Outro", plans: [null]),
    ];
    final play = Playthrough(slides);
    expect(
      [play.stageKey(0, 0), play.stageKey(0, 1), play.stageKey(1, 0)],
      ["Intro/stage_1", "Intro/stage_2", "Outro/stage_1"],
      reason:
          "Rehearsals keep the key of the stage, which stays when slides "
          "move or are retitled",
    );
    expect(
      [for (final step in slides.plan(playthrough: play).steps) step.key],
      ["Intro/stage_1", "Intro/stage_2", "Outro/stage_1"],
      reason: "The plan saved with the runs keys its steps the same way",
    );
  });

  test("a slide under another id keys its stages by that id", () {
    const slide = _Named("Intro", plans: [null]);
    final play = Playthrough([slide.withId("first"), slide.withId("second")]);
    expect(
      [play.stageKey(0, 0), play.stageKey(1, 0)],
      ["first/stage_1", "second/stage_1"],
      reason: "Each play of the slide keeps its own key",
    );
  });

  test("usually is the median of the latest runs", () {
    final history = RehearsalHistory(
      runs: [
        for (final seconds in [100, 10, 20, 30, 40, 50])
          RehearsalRun(
            started: DateTime(2026),
            steps: {"Intro/stage_1": Duration(seconds: seconds)},
          ),
      ],
    );
    expect(
      history.usually("Intro/stage_1"),
      const Duration(seconds: 30),
      reason: "Only the latest five runs should count, and an outlier not much",
    );
    expect(
      history.usually("Other/stage_1"),
      isNull,
      reason: "A stage that was never rehearsed has no usual time",
    );
  });

  test("a history survives saving to JSON and back", () {
    final history = RehearsalHistory(
      runs: [
        RehearsalRun(
          started: DateTime(2026, 11, 16, 20),
          steps: {"Intro/stage_1": const Duration(milliseconds: 12500)},
        ),
      ],
      plan: DeckPlan(
        total: const Duration(minutes: 45),
        steps: const [
          PlannedStep(
            key: "Intro/stage_1",
            slide: 0,
            stage: 0,
            planned: Duration(seconds: 40),
            firstNote: "Welcome.",
          ),
        ],
      ),
    );
    final copy = RehearsalHistory.fromJson(history.toJson());
    expect(
      copy.toJson(),
      history.toJson(),
      reason: "Reading the saved history gives the same history",
    );
  });

  test("steps without a plan share what the total leaves", () {
    final plan = const [
      _Named("A", plans: [Duration(minutes: 1), null]),
      _Named("B", plans: [null]),
    ].plan(total: const Duration(minutes: 5));
    expect(plan.budgets, const [
      Duration(minutes: 1),
      Duration(minutes: 2),
      Duration(minutes: 2),
    ], reason: "Four minutes are left for two steps without a plan");
    expect(plan.windowOf(1, 0), (
      start: const Duration(minutes: 3),
      end: const Duration(minutes: 5),
    ), reason: "The last step starts after the time of the steps before it");
  });

  group("rehearsing", () {
    late DateTime now;
    late Presentor presentor;
    late _MemoryLog log;
    late TalkTiming timing;

    void wait(Duration time) => now = now.add(time);

    setUp(() {
      now = DateTime(2026, 11, 16, 20);
      presentor = Presentor(
        signals: Signals(),
        slides: const [
          _Named("A", plans: [null, null, null]),
        ],
        clock: Clock(() => now),
      );
      log = _MemoryLog();
      timing = TalkTiming(presentor: presentor, log: log);
    });
    tearDown(() {
      timing.dispose();
      presentor.dispose();
    });

    test("records nothing until a rehearsal is started", () async {
      presentor.nextStage();
      wait(const Duration(seconds: 30));
      presentor.nextStage();
      await timing.stopRehearsal();
      expect(
        log.stored.runs,
        isEmpty,
        reason: "Nothing is recorded before a rehearsal starts",
      );
    });

    test("counts time per step from the next move on, without short visits or "
        "pauses", () async {
      wait(const Duration(minutes: 1));
      timing.startRehearsal();
      wait(const Duration(seconds: 20));
      presentor.nextStage();
      wait(const Duration(seconds: 30));
      presentor.talkClock.pause();
      wait(const Duration(minutes: 5));
      presentor.talkClock.resume();
      wait(const Duration(seconds: 10));
      presentor.nextStage();
      wait(const Duration(seconds: 1));
      presentor.previousStage();
      wait(const Duration(seconds: 5));
      await timing.stopRehearsal();

      expect(
        log.stored.runs.single.steps,
        {"A/stage_2": const Duration(seconds: 45)},
        reason:
            "The first step was shown before the rehearsal counted, the "
            "pause is left out, and one second on the last step is too "
            "short to be a rehearsal of it",
      );
      expect(log.stored.plan?.steps.map((step) => step.key), [
        "A/stage_1",
        "A/stage_2",
        "A/stage_3",
      ], reason: "The plan is saved with the runs, for the report");
      expect(
        timing.usually("A/stage_2"),
        const Duration(seconds: 45),
        reason: "A finished rehearsal counts right away",
      );
    });
  });
}
