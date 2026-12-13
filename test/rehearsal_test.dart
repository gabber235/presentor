import "package:clock/clock.dart";
import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

class _Named extends Slide {
  const _Named(this.label, {this.plans = const []}) : super(id: label);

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
  test("step keys name slides by label, numbered among equal names", () {
    const slides = [_Named("Intro"), _Named(null), _Named("Intro")];
    expect(
      [slides.stepKey(0, 0), slides.stepKey(1, 2), slides.stepKey(2, 1)],
      ["Intro#1/0", "_Named#1/2", "Intro#2/1"],
      reason:
          "Keys should survive moving slides around, so they use names, "
          "not positions",
    );
  });

  test("step keys name slides without a label by their id", () {
    const slide = _Named(null);
    final slides = [slide.withId("first"), slide.withId("second"), slide];
    expect(
      [slides.stepKey(0, 0), slides.stepKey(1, 0), slides.stepKey(2, 1)],
      ["first#1/0", "second#1/0", "_Named#1/1"],
      reason:
          "A slide under another id keeps its own key, and a slide without "
          "an id of its own keeps the key of its class",
    );
  });

  test("usually is the median of the latest runs", () {
    final history = RehearsalHistory(
      runs: [
        for (final seconds in [100, 10, 20, 30, 40, 50])
          RehearsalRun(
            started: DateTime(2026),
            steps: {"Intro#1/0": Duration(seconds: seconds)},
          ),
      ],
    );
    expect(
      history.usually("Intro#1/0"),
      const Duration(seconds: 30),
      reason: "Only the latest five runs should count, and an outlier not much",
    );
    expect(history.usually("Other#1/0"), isNull);
  });

  test("a history survives saving to JSON and back", () {
    final history = RehearsalHistory(
      runs: [
        RehearsalRun(
          started: DateTime(2026, 11, 16, 20),
          steps: {"Intro#1/0": const Duration(milliseconds: 12500)},
        ),
      ],
      plan: DeckPlan(
        total: const Duration(minutes: 45),
        steps: const [
          PlannedStep(
            key: "Intro#1/0",
            slide: 0,
            stage: 0,
            planned: Duration(seconds: 40),
            firstNote: "Welcome.",
          ),
        ],
      ),
    );
    final copy = RehearsalHistory.fromJson(history.toJson());
    expect(copy.toJson(), history.toJson());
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
      expect(log.stored.runs, isEmpty);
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
        {"A#1/1": const Duration(seconds: 45)},
        reason:
            "The first step was shown before the rehearsal counted, the "
            "pause is left out, and one second on the last step is too "
            "short to be a rehearsal of it",
      );
      expect(log.stored.plan?.steps.map((step) => step.key), [
        "A#1/0",
        "A#1/1",
        "A#1/2",
      ], reason: "The plan is saved with the runs, for the report");
      expect(
        timing.usually("A#1/1"),
        const Duration(seconds: 45),
        reason: "A finished rehearsal counts right away",
      );
    });
  });
}
