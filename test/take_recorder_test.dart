import "dart:async";
import "dart:convert";
import "dart:math";

import "package:clock/clock.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/quiz.dart";
import "package:presentor/takes.dart";

final _height = Signal.constant(0.0, debugLabel: "height");

class _Launch extends Slide {
  const _Launch(this.id);

  @override
  final String id;

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("rise", (ref) sync* {
      yield ref.beat("burn", 200.ms, (time) => _height(1.0, time));
    });
    yield ref.stage("coast", (ref) sync* {
      yield ref.beat("drift", 400.ms, (time) => _height(0.5, time));
    });
    yield ref.stage("fall", (ref) sync* {
      yield ref.beat("drop", 200.ms, (time) => _height(0.0, time));
    });
  }
}

class _Interrupted extends Slide {
  const _Interrupted();

  @override
  String get id => "flight";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("rise", (ref) sync* {
      final motion = ref.beat(
        "jump",
        1.seconds,
        (time) => _height(1.0, time).at(.75, cue("bell")),
        marks: const {"land": .75},
      );
      yield fork(motion);
      yield wait(300.ms);
      ref.cancel(motion);
      yield wait(1.seconds);
    });
  }
}

/// What takes its time to show, as far as the talk knows.
class _Scene extends BoxActor {
  _Scene() : super("scene", Place.fill, _nothing);

  static Widget _nothing(BuildContext context) => const SizedBox();

  @override
  bool get takesTime => true;
}

final _scene = _Scene();

class _Hall extends Slide {
  const _Hall();

  @override
  String get id => "hall";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("enter", (ref) sync* {
      yield [
        _scene.enter(),
        ref.beat("open", 400.ms, (time) => _height(1.0, time)),
      ].all();
    });
    yield ref.stage("leave", (ref) sync* {
      yield ref.beat("close", 200.ms, (time) => _height(0.0, time));
    });
    yield ref.stage("empty", (ref) => const []);
  }
}

/// How far into its stage each beat of these slides is over.
final _ends = {
  "burn": 200.ms,
  "drift": 400.ms,
  "drop": 200.ms,
  "open": 400.ms,
  "close": 200.ms,
};

/// What the audience saw at one moment of a take.
typedef _Seen = ({Duration at, PresentationPosition position, Duration time});

class _Memory implements TakeSink {
  _Memory(this.manifest);

  final TakeManifest manifest;
  final records = <TakeRecord>[];
  bool isClosed = false;

  /// The take as it would be read back from its log.
  PerformanceTake get take {
    final reading = readTakeLog(
      utf8.encode(encodeTakeHeader(manifest) + encodeTakeBatch(records)),
    );
    expect(
      [for (final problem in reading.problems) problem.message],
      isEmpty,
      reason: "a recorded take should read back without a problem",
    );
    return reading.take!;
  }

  @override
  void abandon() {}

  @override
  void add(TakeRecord record) => records.add(record);

  @override
  Future<void> close() async => isClosed = true;
}

/// A presentation on a clock the test turns, recorded into memory.
class _Show {
  _Show({List<Slide>? slides})
    : slides = slides ?? const [_Launch("one"), _Launch("two")];

  final List<Slide> slides;
  late _Memory memory;
  late final presentor = Presentor(signals: Signals(), slides: slides);
  late final recorder = TakeRecorder(
    id: "take",
    talk: "launch",
    title: "Launch",
    open: (manifest) => memory = _Memory(manifest),
  );
  final seen = <_Seen>[];
  final told = <String>[];

  /// Whether the slides can show what plays, for a talk that is [watched].
  bool isReady = true;
  var _now = DateTime.utc(2026);
  Duration _shown = Duration.zero;

  /// Has a view show the talk, which waits while it is not [isReady].
  void watched() => presentor
    ..watch()
    ..holdWhile(() => !isReady)
    ..listen((event) {
      if (event case PresentationCue(:final cue, isReview: false)) {
        told.add(cue.key);
      }
    });

  void _look() => seen.add((
    at: recorder.elapsed,
    position: presentor.position.value,
    time: presentor.stageTime,
  ));

  /// Has [happen] come [after] the last frame and that long before the next,
  /// so nobody sees what it did until then.
  Future<void> between(VoidCallback happen, {required Duration after}) async {
    pass(after);
    happen();
    await Future<void>.value();
    pass(after);
  }

  /// Lets [time] pass without a frame.
  void pass(Duration time) {
    _shown += time;
    _now = _now.add(time);
  }

  Future<void> run(
    Future<void> Function() body, {
    List<TakeSource> sources = const [],
  }) => withClock(Clock(() => _now), () async {
    recorder.follow(presentor, sources: sources);
    await play(Duration.zero);
    await body();
    await recorder.close();
    presentor.dispose();
  });

  Future<void> play(Duration duration) async {
    final end = _shown + duration;
    do {
      final step = end - _shown < 20.ms ? end - _shown : 20.ms;
      _shown += step;
      _now = _now.add(step);
      if (presentor.awake.value) presentor.tick(_shown);
      await Future<void>.value();
      _look();
    } while (_shown < end);
  }

  Future<void> press(VoidCallback navigate) async {
    navigate();
    await Future<void>.value();
    _look();
  }

  static const _slack = Duration(milliseconds: 50);

  static bool _isAt(_Seen live, TakeVisit visit, Duration within) =>
      live.position == PresentationPosition(visit.slide, visit.stage) &&
      (live.time - within).abs() < _slack;

  /// Expects the take to show at every moment what the audience saw, and each
  /// cue when they heard it, but for two frames.
  void expectAsLive() {
    expectComplete();
    final take = memory.take;
    final stages = {for (final visit in take.visits) visit.key: visit};
    expect(
      [
        for (final cue in take.records.whereType<TakeCue>())
          if (cue.reached)
            if (!seen.any(
                  (live) =>
                      (live.at - cue.at).abs() <= 30.ms &&
                      _isAt(
                        live,
                        stages[cue.key.stageKey]!,
                        _offsetOf(cue.key),
                      ),
                ) &&
                !_passed(cue, stages[cue.key.stageKey]!))
              "${cue.key} at ${cue.at}",
      ],
      isEmpty,
      reason: "A take should play a cue where the audience heard it",
    );
  }

  /// Expects the take to show at every moment what the audience saw, with every
  /// cue they were to hear.
  void expectComplete() {
    final take = ResolvedTake(memory.take);
    expect(
      [
        for (final live in {for (final live in seen) live.at: live}.values)
          if (live.position.slide < slides.length && live.at < take.length)
            if (take.shownAt(live.at) case (
              :final visit,
              :final within,
            ) when !_isAt(live, visit, within))
              "${live.at}: ${live.position} at ${live.time} was seen, "
                  "${visit.key} at $within was recorded",
      ],
      isEmpty,
      reason: "A take should show what the audience saw",
    );
    final cues = take.take.records.whereType<TakeCue>();
    expect(
      [for (final cue in cues) cue.key]..sort(),
      told..sort(),
      reason: "Every cue should be in the take once",
    );
  }

  /// Whether [cue] of [stage] came by between two frames that both were seen.
  /// A stage that begins in between plays all the time since the frame before,
  /// also when it is left again. The one before it plays on or stands still.
  bool _passed(TakeCue cue, TakeVisit stage) {
    final at = PresentationPosition(stage.slide, stage.stage);
    final offset = _offsetOf(cue.key);
    for (var index = 1; index < seen.length; index++) {
      final (before, after) = (seen[index - 1], seen[index]);
      if (cue.at < before.at - _slack || cue.at > after.at + _slack) continue;
      final begun = memory.take.visits.where(
        (visit) => visit.at > before.at && visit.at <= after.at,
      );
      if (offset <= after.at - before.at &&
          begun.any((visit) => visit.key == stage.key)) {
        return true;
      }
      final left = offset - before.time;
      final isNow = [left, cue.at - before.at - left];
      if (before.position == at && isNow.any((it) => it.abs() < _slack)) {
        return true;
      }
      if (after.position != at || offset > after.time + _slack) continue;
      if (begun.isNotEmpty || offset >= before.time - _slack) return true;
    }
    return false;
  }

  static Duration _offsetOf(String key) => _ends.entries
      .firstWhere(
        (beat) => key == ScriptKey.end("${key.stageKey}/${beat.key}"),
        orElse: () => const MapEntry("", Duration.zero),
      )
      .value;

  List<(String, VisitEntry)> get visits => [
    for (final visit in memory.take.visits) (visit.key, visit.entry),
  ];

  List<(String, bool)> get cues => [
    for (final record in memory.records)
      if (record case TakeCue(:final key, :final reached)) (key, reached),
  ];
}

extension on String {
  /// The key of the stage that has the cue of this key.
  String get stageKey => split("/").take(2).join("/");
}

void main() {
  setUp(Playthrough.forgetShared);

  group("a talk that is held", () {
    test("starts in the take when what it shows is ready", () async {
      final show = _Show()
        ..isReady = false
        ..watched();
      await show.run(() async {
        await show.play(1.seconds);
        show.isReady = true;
        await show.play(600.ms);
      });
      final take = show.memory.take;
      expect(
        take.withinAt(take.visits.first, 1.seconds),
        Duration.zero,
        reason: "nothing moved while the talk waited",
      );
      show.expectAsLive();
    });

    test("is already held as the take starts", () async {
      final show = _Show()
        ..isReady = false
        ..watched();
      show.presentor.tick(Duration.zero);
      expect(show.presentor.held.value, isTrue, reason: "it waits already");
      await show.run(() async {
        await show.play(1.seconds);
        show.isReady = true;
        await show.play(600.ms);
      });
      show.expectAsLive();
    });

    test("goes on in the middle of a stage where it waited", () async {
      final show = _Show()..watched();
      await show.run(() async {
        await show.play(500.ms);
        await show.press(show.presentor.nextStage);
        await show.play(100.ms);
        show.isReady = false;
        await show.play(1.seconds);
        show.isReady = true;
        await show.play(600.ms);
      });
      final take = show.memory.take;
      final end = take.records.whereType<TakeCue>().singleWhere(
        (cue) => cue.key == ScriptKey.end("one/coast/drift"),
      );
      expect(
        end.at,
        allOf(greaterThan(1870.ms), lessThan(1930.ms)),
        reason: "the beat ends as much later as the talk waited",
      );
      show.expectAsLive();
    });

    test("waits for a scene that a stage brings", () async {
      final show = _Show(slides: const [_Launch("one"), _Hall()])..watched();
      await show.run(() async {
        await show.play(500.ms);
        show.isReady = false;
        await show.press(
          () => show.presentor.jumpTo(
            const PresentationPosition(1),
            time: Duration.zero,
          ),
        );
        await show.play(700.ms);
        show.isReady = true;
        await show.play(600.ms);
      });
      show.expectAsLive();
    });

    test("is left during the wait", () async {
      final show = _Show()..watched();
      await show.run(() async {
        await show.play(100.ms);
        show.isReady = false;
        await show.play(500.ms);
        await show.press(show.presentor.skipToNextSlide);
        await show.play(300.ms);
        show.isReady = true;
        await show.play(600.ms);
      });
      expect(
        show.cues,
        contains((ScriptKey.end("one/rise/burn"), false)),
        reason: "the beat was left before it was over",
      );
      show.expectAsLive();
    });

    test("keeps a press for after the wait", () async {
      final show = _Show()..watched();
      await show.run(() async {
        await show.play(100.ms);
        show.isReady = false;
        await show.play(300.ms);
        await show.press(show.presentor.nextStage);
        await show.play(300.ms);
        show.isReady = true;
        await show.play(1.seconds);
      });
      expect(show.visits, const [
        ("one/rise", VisitEntry.start),
        ("one/coast", VisitEntry.next),
      ], reason: "the press should count once the stage was played");
      show.expectAsLive();
    });

    test("is set aside during the wait and gone back to", () async {
      for (final isReadyAway in [true, false]) {
        final show = _Show()..watched();
        await show.run(() async {
          await show.play(500.ms);
          await show.press(show.presentor.nextStage);
          await show.play(100.ms);
          show.isReady = false;
          await show.play(300.ms);
          await show.press(show.presentor.previousStage);
          await show.play(300.ms);
          show.isReady = isReadyAway;
          await show.play(300.ms);
          await show.press(show.presentor.returnToLive);
          await show.play(300.ms);
          show.isReady = true;
          await show.play(600.ms);
        });
        show.expectAsLive();
      }
    });

    test("does not move a stage that rests", () async {
      final show = _Show()..watched();
      await show.run(() async {
        await show.play(500.ms);
        show
          ..isReady = false
          ..presentor.wake();
        await show.play(500.ms);
        show.isReady = true;
        await show.play(500.ms);
      });
      show.expectAsLive();
    });

    test("stops a celebration too", () async {
      const red = Player("Red", id: "red", color: Color(0xFFFF0000));
      final deck = Deck(
        title: "Quiz",
        extensions: [
          Quiz(players: const [red]),
        ],
        slides: [
          BigTextSlide(
            id: "one",
            text: "Question",
          ).withQuestion(const Question()),
        ],
      );
      final show = _Show(slides: deck.slides)..watched();
      final keeper = ScoreKeeper(
        players: Quiz.of(deck)!.players,
        slides: deck.slides,
      );
      addTearDown(keeper.attach(show.presentor.signals));
      final signals = show.presentor.signals;
      final live = <(Duration, double?)>[];
      Future<void> play(int frames) async {
        for (var frame = 0; frame < frames; frame++) {
          await show.play(20.ms);
          final runs = signals
              .read(quizCelebrations)
              .where((run) => signals.read(run.isShown));
          live.add((
            show.recorder.elapsed,
            runs.isEmpty ? null : signals.read(runs.single.progress),
          ));
        }
      }

      await show.run(() async {
        await show.play(100.ms);
        show.presentor.scripts.play(toggleAnswer("one", red));
        await play(20);
        show.isReady = false;
        await play(100);
        show.isReady = true;
        await play(70);
      }, sources: [TakeScores(keeper, presentor: show.presentor)]);
      final take = ResolvedTake(show.memory.take);
      expect(
        [
          for (final (at, progress) in live)
            if (TakeScores.celebrationsAt(
                  take,
                  at,
                  TakeScores.at(take, at, deck),
                ).firstOrNull?.progress
                case final recorded
                when ((recorded ?? 1) - (progress ?? 1)).abs() > .04)
              "$at: $progress was seen, $recorded was recorded",
        ],
        isEmpty,
        reason: "a celebration waits together with the talk",
      );
      expect(
        TakeScores.changesAt(take, 1.seconds, deck),
        isEmpty,
        reason: "a scoreboard glides on while the talk waits, as it does live",
      );
    });

    for (final cancels in [false, true]) {
      test(
        "moves no mark when ${cancels ? "something is stopped" : "an award is "
                  "given"} before the frame that tells of the wait",
        () async {
          final show = _Show()..watched();
          late final String award;
          void accept() => award = show.recorder.accept(
            operation: "award@1",
            result: const {"score": 1},
          );
          await show.run(() async {
            if (cancels) accept();
            await show.play(40.ms);
            show.isReady = false;
            await show.between(
              after: 500.ms,
              cancels
                  ? () => show.recorder.cancel(award, reason: "left")
                  : accept,
            );
            await show.play(Duration.zero);
            expect(
              show.presentor.held.value,
              isTrue,
              reason: "The frame should find out that the talk waits",
            );
            show.isReady = true;
            await show.play(500.ms);
          });
          final take = show.memory.take;
          final record = take.records.singleWhere(
            (record) => cancels ? record is TakeCancel : record is TakeOutcome,
          );
          expect(
            record.at,
            540.ms,
            reason: "It should keep the moment it happened",
          );
          expect(
            take.withinAt(take.visits.first, 300.ms),
            lessThan(50.ms),
            reason: "The stage stood still since the last frame",
          );
          expect(
            take.records
                .whereType<TakeCue>()
                .singleWhere((cue) => cue.key == ScriptKey.end("one/rise/burn"))
                .at,
            greaterThan(1150.ms),
            reason: "The beat should end as much later as the talk waited",
          );
          show.expectAsLive();
        },
      );
    }

    final ways = <String, void Function(_Show show)>{
      "an outcome": (show) =>
          show.recorder.accept(operation: "award@1", result: const {}),
      "something live only": (show) => show.recorder.liveOnly("A camera"),
      "a pause": (show) => show.presentor.talkClock.pause(),
      "next": (show) => show.presentor.nextStage(),
      "back": (show) => show.presentor.previousStage(),
      "a jump": (show) =>
          show.presentor.jumpTo(const PresentationPosition(1, 1)),
      "a jump to a start": (show) => show.presentor.jumpTo(
        const PresentationPosition(1),
        time: Duration.zero,
      ),
      "the next slide": (show) => show.presentor.skipToNextSlide(),
      "a restart": (show) => show.presentor.restartStage(),
      "two presses": (show) => show.presentor
        ..nextStage()
        ..nextStage(),
      "a detour": (show) => show.presentor
        ..previousStage()
        ..returnToLive(),
    };
    final waits = {
      "the talk starts to wait": (true, false),
      "the talk stops waiting": (false, true),
      "the talk goes on waiting": (false, false),
      "the talk plays": (true, true),
    };
    for (final MapEntry(key: moment, value: (before, after)) in waits.entries) {
      test(
        "shows what was seen when, as $moment, a late frame hides",
        () async {
          for (final MapEntry(key: what, value: happen) in ways.entries) {
            final show = _Show()..watched();
            await show.run(() async {
              await show.play(500.ms);
              await show.press(show.presentor.nextStage);
              await show.play(100.ms);
              show.isReady = before;
              await show.play(100.ms);
              show.isReady = after;
              await show.between(() => happen(show), after: 90.ms);
              await show.play(300.ms);
              show.isReady = true;
              await show.play(1.seconds);
            });
            printOnFailure(what);
            show.expectAsLive();
          }
        },
      );

      test("is complete when it is stopped as $moment", () async {
        for (final MapEntry(key: what, value: happen) in ways.entries) {
          final show = _Show()..watched();
          await show.run(() async {
            await show.play(500.ms);
            await show.press(show.presentor.nextStage);
            await show.play(100.ms);
            show.isReady = before;
            await show.play(100.ms);
            show
              ..isReady = after
              ..pass(90.ms);
            happen(show);
            show.pass(90.ms);
            await show.recorder.close();
          });
          printOnFailure(what);
          final records = show.memory.take.records;
          expect(
            [records.last, records.last.at, show.memory.isClosed],
            [isA<TakeEnd>(), show.recorder.elapsed, true],
            reason: "It should end when it was stopped",
          );
          show.expectComplete();
        }
      });
    }

    test("keeps the order of what happened in one wait for a frame", () async {
      final show = _Show()..watched();
      await show.run(() async {
        await show.play(40.ms);
        show.pass(100.ms);
        final award = show.recorder.accept(
          operation: "award@1",
          result: const {},
        );
        show.pass(200.ms);
        show.recorder.cancel(award, reason: "left");
        show.presentor.skipToNextSlide();
        show.pass(50.ms);
        await show.play(600.ms);
      });
      expect(
        [
          for (final record in show.memory.take.records)
            if (record
                case TakeOutcome() || TakeCancel() || TakeVisit(slide: 1))
              (record.runtimeType, record.at),
        ],
        [(TakeOutcome, 140.ms), (TakeCancel, 340.ms), (TakeVisit, 340.ms)],
        reason: "Each should have its own moment",
      );
      show.expectAsLive();
    });

    test("keeps a mark before what is live only after it", () async {
      final show = _Show()..watched();
      await show.run(() async {
        await show.play(100.ms);
        await show.between(
          () => show.recorder.liveOnly("A camera"),
          after: 200.ms,
        );
        await show.play(300.ms);
      });
      expect(
        show.memory.take.records
            .whereType<TakeCue>()
            .singleWhere((cue) => cue.key == ScriptKey.end("one/rise/burn"))
            .at,
        lessThan(230.ms),
        reason: "The beat was over before the camera came on",
      );
      show.expectAsLive();
    });

    test("is recorded as it went, whatever happens between frames", () async {
      for (var seed = 0; seed < 80; seed++) {
        final random = Random(seed);
        final show = _Show(
          slides: const [_Launch("one"), _Hall(), _Launch("two")],
        )..watched();
        final happen = ways.values.toList();
        await show.run(() async {
          for (var step = 0; step < 40; step++) {
            if (random.nextInt(3) == 0) show.isReady = !show.isReady;
            await show.between(
              () => happen[random.nextInt(happen.length)](show),
              after: (10 + random.nextInt(20) * 10).ms,
            );
            await show.play((random.nextInt(25) * 10).ms);
          }
        });
        printOnFailure("seed $seed");
        show.expectAsLive();
      }
    });

    test("is recorded as it went, whatever happens", () async {
      for (var seed = 0; seed < 60; seed++) {
        final random = Random(seed);
        final show = _Show(
          slides: const [_Launch("one"), _Hall(), _Launch("two")],
        )..watched();
        final presentor = show.presentor;
        PresentationPosition anywhere() =>
            PresentationPosition(random.nextInt(3), random.nextInt(3));
        await show.run(() async {
          for (var step = 0; step < 40; step++) {
            switch (random.nextInt(12)) {
              case 0 || 1 || 2:
                show.isReady = !show.isReady;
              case 3 || 4 || 5:
                await show.press(presentor.nextStage);
              case 6:
                await show.press(presentor.previousStage);
              case 7:
                await show.press(presentor.returnToLive);
              case 8:
                await show.press(() => presentor.jumpTo(anywhere()));
              case 9:
                await show.press(presentor.skipToNextSlide);
              case 10:
                await show.press(presentor.restartStage);
              case 11:
                show.pass(7.ms);
            }
            await show.play((random.nextInt(25) * 10).ms);
          }
        });
        printOnFailure("seed $seed");
        show.expectAsLive();
      }
    });
  });

  test("a take that starts while the talk rests stands still", () async {
    final show = _Show()..watched();
    while (show.presentor.awake.value) {
      show.pass(20.ms);
      show.presentor.tick(show._shown);
    }
    show.told.clear();
    await show.run(() => show.play(1.seconds));
    show.expectAsLive();
  });

  test("cancelling a beat cuts its future cues in the take", () async {
    final show = _Show(slides: const [_Interrupted()]);
    final heard = <Object>[];
    show.presentor.listen((told) {
      if (told case PresentationScriptEvent(
        event: ScriptCueReached(:final payload),
        isReview: false,
      )) {
        heard.add(payload);
      }
    });
    await show.run(() async {
      await show.play(400.ms);
      final stopped = show.presentor.signals.read(_height);
      expect(
        stopped,
        inExclusiveRange(0, 1),
        reason: "The motion should stop partway through",
      );
      await show.play(1.seconds);
      expect(
        show.presentor.signals.read(_height),
        stopped,
        reason: "The cancelled run should leave the signal where it stopped",
      );
    });
    const key = "flight/rise/jump";
    expect(show.cues, [
      ("flight/rise", true),
      (key, true),
      (ScriptKey.mark(key, "land"), false),
      (ScriptKey.end(key), false),
    ], reason: "Only the start should be reached in the recorded timeline");
    expect(heard, isEmpty, reason: "The cancelled landing should stay silent");
    expect(
      show.memory.take.visits,
      hasLength(1),
      reason: "The cut should leave the same visit in the saved log",
    );
  });

  test("a take holds each visit with the cues that came by in it", () async {
    final show = _Show();
    await show.run(() async {
      await show.play(500.ms);
      await show.press(show.presentor.nextStage);
      await show.play(1000.ms);
    });
    expect(show.visits, const [
      ("one/rise", VisitEntry.start),
      ("one/coast", VisitEntry.next),
    ], reason: "each stage shown should be a visit in order");
    expect(show.memory.take.length, 1500.ms, reason: "the clock should run on");
    final take = show.memory.take;
    final coast = take.visits.last;
    expect(
      [
        for (final record in take.records)
          if (record case TakeCue(
            :final visit,
            :final key,
          ) when visit == coast.id)
            key,
      ],
      ["one/coast", "one/coast/drift", ScriptKey.end("one/coast/drift")],
      reason: "the cues of a stage should belong to its own visit",
    );
    expect(
      show.cues.every((cue) => cue.$2),
      isTrue,
      reason: "nothing was skipped, so every cue came by",
    );
    expect(
      take.withinAt(coast, 1500.ms),
      lessThan(700.ms),
      reason: "a stage that rests should stand still in the take",
    );
    expect(
      show.memory.isClosed,
      isTrue,
      reason: "closing should save the take",
    );
  });

  test("a mark that was skipped is recorded as cut", () async {
    final show = _Show();
    await show.run(() async {
      await show.play(500.ms);
      await show.press(show.presentor.nextStage);
      await show.play(100.ms);
      await show.press(show.presentor.nextStage);
      await show.play(100.ms);
    });
    expect(
      show.cues,
      contains((ScriptKey.end("one/coast/drift"), false)),
      reason: "the end of a beat that was hurried was never played to",
    );
    expect(
      show.visits,
      hasLength(2),
      reason: "a press that only hurries should be no visit",
    );
    final take = show.memory.take;
    expect(
      take.withinAt(take.visits.last, 610.ms),
      greaterThanOrEqualTo(400.ms),
      reason: "the hurried stage should stand at its end",
    );
  });

  test("a jump to the next stage cuts what the stage left still had", () async {
    final show = _Show(slides: const [_Hall()])..watched();
    await show.run(() async {
      await show.play(3.seconds);
      await show.press(show.presentor.nextStage);
      await show.play(100.ms);
      await show.press(
        () => show.presentor.jumpTo(const PresentationPosition(0, 2)),
      );
      await show.play(600.ms);
    });
    expect(
      show.cues,
      contains((ScriptKey.end("hall/leave/close"), false)),
      reason: "nobody heard the end of the beat that was left",
    );
  });

  test("a detour goes back and the live visit goes on where it was", () async {
    final show = _Show();
    await show.run(() async {
      await show.play(500.ms);
      await show.press(show.presentor.nextStage);
      await show.play(200.ms);
      await show.press(show.presentor.previousStage);
      await show.play(1000.ms);
      await show.press(show.presentor.returnToLive);
      await show.play(1000.ms);
    });
    expect(show.visits, const [
      ("one/rise", VisitEntry.start),
      ("one/coast", VisitEntry.next),
      ("one/rise", VisitEntry.back),
      ("one/coast", VisitEntry.resume),
    ], reason: "a detour and the return should be visits of their own");
    final take = show.memory.take;
    final [_, left, _, back] = take.visits;
    expect(back.resumes, left.id, reason: "the return names what it resumes");
    expect(
      take.withinAt(left, take.endOf(left)) - back.within,
      allOf(greaterThanOrEqualTo(Duration.zero), lessThanOrEqualTo(20.ms)),
      reason: "the visit should go on from the frame it was left at",
    );
    expect(
      [
        for (final record in take.records)
          if (record case TakeCue(
            :final key,
            reached: true,
            :final visit,
          ) when key == ScriptKey.end("one/coast/drift"))
            visit,
      ],
      [back.id],
      reason: "the end of the beat should come by once, after the return",
    );
  });

  test("a jump leaves a visit for good and restart plays it anew", () async {
    final show = _Show();
    await show.run(() async {
      await show.play(500.ms);
      await show.press(
        () => show.presentor.jumpTo(const PresentationPosition(1, 1)),
      );
      await show.play(500.ms);
      await show.press(show.presentor.restartStage);
      await show.play(500.ms);
      await show.press(show.presentor.previousSlide);
      await show.press(
        () => show.presentor.jumpTo(const PresentationPosition(1, 2)),
      );
    });
    expect(show.visits, const [
      ("one/rise", VisitEntry.start),
      ("two/coast", VisitEntry.jump),
      ("two/coast", VisitEntry.restart),
      ("one/fall", VisitEntry.back),
      ("two/fall", VisitEntry.jump),
    ], reason: "each way of moving should be told apart");
  });

  test("the end of the deck and a pause are recorded", () async {
    final show = _Show(slides: const [_Launch("one")]);
    await show.run(() async {
      await show.play(500.ms);
      await show.press(show.presentor.nextStage);
      show.presentor.talkClock.pause();
      await show.play(500.ms);
      show.presentor.talkClock.resume();
      for (var press = 0; press < 2; press++) {
        await show.press(show.presentor.nextStage);
        await show.play(500.ms);
      }
    });
    expect(
      [
        for (final record in show.memory.records)
          if (record case TakePause(:final paused)) paused,
      ],
      [true, false],
      reason: "pausing the talk's clock should be recorded",
    );
    expect(
      show.memory.take.isClosed,
      isTrue,
      reason: "a talk presented past its last slide should still be whole",
    );
    final end = show.memory.take.visits.last;
    expect(
      (end.key, end.within >= 200.ms),
      ("one/fall", true),
      reason: "past the end the last slide should stay as it ended",
    );
  });

  group("an outcome", () {
    test("is recorded once per delivery and can be corrected", () async {
      final show = _Show();
      late List<String> ids;
      await show.run(() async {
        String accept({String? corrects, String? delivery}) =>
            show.recorder.accept(
              operation: "vote@1",
              result: const {"choice": 2},
              origin: TakeOrigin.audience,
              corrects: corrects,
              delivery: delivery,
            );
        await show.play(300.ms);
        final first = accept(delivery: "phone/1");
        ids = [first, accept(delivery: "phone/1"), accept(corrects: first)];
        show.recorder.cancel(first, reason: "stopped");
      });
      expect(ids[1], ids[0], reason: "a retry should give the first outcome");
      expect(
        show.memory.take.outcomes,
        hasLength(2),
        reason: "the retry should not be recorded",
      );
      expect(
        ResolvedTake(show.memory.take).standingAt(1.minutes),
        isEmpty,
        reason: "a corrected outcome should not hold any more",
      );
    });

    test("must be JSON and name an outcome of the take", () async {
      final show = _Show();
      await show.run(() async {
        expect(
          () => show.recorder.accept(
            operation: "vote@1",
            result: {"choice": Object()},
          ),
          throwsArgumentError,
          reason: "a result that cannot be saved should be refused at once",
        );
        expect(
          () => show.recorder.accept(
            operation: "vote@1",
            result: const {},
            corrects: "elsewhere",
          ),
          throwsArgumentError,
          reason: "only an outcome of this take can be corrected",
        );
      });
      expect(
        show.memory.take.outcomes,
        isEmpty,
        reason: "a refused outcome should leave nothing",
      );
    });
  });

  test(
    "a trimmed take resumes simultaneous celebrations after a detour",
    () async {
      final show = _Show();
      const players = [
        Player("Red", id: "red", color: Color(0xFFFF0000)),
        Player("Blue", id: "blue", color: Color(0xFF0000FF)),
      ];
      final deck = Deck(
        title: "Quiz",
        extensions: [Quiz(players: players)],
        slides: [
          BigTextSlide(
            id: "one",
            text: "Question",
          ).withQuestion(const Question()),
        ],
      );
      await show.run(() async {
        await show.play(500.ms);
        await show.press(show.presentor.nextStage);
        await show.play(100.ms);
        String award(int serial, String player) => show.recorder.accept(
          operation: TakeScores.award,
          result: {
            "award": serial,
            "player": player,
            "question": "one",
            "points": 1,
          },
          motion: {"length": 1.seconds.inMicroseconds},
        );
        award(1, "red");
        await show.play(40.ms);
        final blue = award(2, "blue");
        await show.play(60.ms);
        await show.press(show.presentor.previousStage);
        await show.play(3.seconds);
        await show.press(show.presentor.returnToLive);
        await show.play(50.ms);
        show.recorder.accept(
          operation: TakeScores.correction,
          result: {"award": 2},
          corrects: blue,
        );
        await show.play(1.seconds);
      });
      final take = ResolvedTake(show.memory.take, [TrimTake(660.ms, 4700.ms)]);
      List<double> at(Duration time) => [
        for (final item in TakeScores.celebrationsAt(
          take,
          time,
          TakeScores.at(take, time, deck),
        ))
          item.progress,
      ];
      expect(at(Duration.zero), [
        0.06,
        0.02,
      ], reason: "a trim keeps each phase");
      expect(at(1.seconds), isEmpty, reason: "review hides live celebrations");
      expect(at(3040.ms), [
        0.1,
        0.06,
      ], reason: "review time must not age motion");
      expect(at(3100.ms), [
        0.16,
      ], reason: "only the corrected celebration stops");
      expect(at(4.seconds), isEmpty, reason: "the remaining motion finishes");
      expect(at(Duration.zero), [
        0.06,
        0.02,
      ], reason: "seeking back is repeatable");
    },
  );

  test("cutting a celebration keeps the point even across a trim", () async {
    const red = Player("Red", id: "red", color: Color(0xFFFF0000));
    final deck = Deck(
      title: "Quiz",
      extensions: [
        Quiz(players: const [red]),
      ],
      slides: [
        BigTextSlide(
          id: "one",
          text: "Question",
        ).withQuestion(const Question()),
      ],
    );
    final show = _Show(slides: deck.slides);
    final keeper = ScoreKeeper(
      players: Quiz.of(deck)!.players,
      slides: deck.slides,
    );
    final detach = keeper.attach(show.presentor.signals);
    addTearDown(detach);
    await show.run(() async {
      await show.play(100.ms);
      final handle = show.presentor.scripts.play(toggleAnswer("one", red));
      await show.play(200.ms);
      handle.cancel();
      await show.play(500.ms);
    }, sources: [TakeScores(keeper, presentor: show.presentor)]);
    final take = ResolvedTake(show.memory.take, []);
    final before = TakeScores.at(take, 250.ms, deck);
    expect(
      TakeScores.celebrationsAt(take, 250.ms, before),
      hasLength(1),
      reason: "the player was celebrating before the cut",
    );
    for (final trim in [Duration.zero, 400.ms]) {
      final edited = ResolvedTake(show.memory.take, [TrimTake(trim, 700.ms)]);
      final time = 500.ms - trim;
      final scores = TakeScores.at(edited, time, deck);
      expect(scores.totalOf(red), 1, reason: "a cut leaves the award in place");
      expect(
        TakeScores.celebrationsAt(edited, time, scores),
        isEmpty,
        reason: "the cancelled motion cannot return after trimming",
      );
    }
  });

  test("a replay shows each award the face the room saw", () async {
    const red = Player(
      "Red",
      id: "red",
      color: Color(0xFFFF0000),
      faces: [AssetImage("red one"), AssetImage("red two")],
    );
    const blue = Player(
      "Blue",
      id: "blue",
      color: Color(0xFF0000FF),
      faces: [
        AssetImage("blue one"),
        AssetImage("blue two"),
        AssetImage("blue three"),
      ],
    );
    const plain = Player("Plain", id: "plain", color: Color(0xFF00FF00));
    final deck = Deck(
      title: "Quiz",
      extensions: const [
        Quiz(players: [red, blue, plain]),
      ],
      slides: [
        for (final id in ["one", "two", "three", "four"])
          BigTextSlide(id: id, text: "Question").withQuestion(const Question()),
      ],
    );
    final show = _Show(slides: deck.slides);
    final signals = show.presentor.signals;
    final keeper = ScoreKeeper(
      players: Quiz.of(deck)!.players,
      slides: deck.slides,
    );
    addTearDown(keeper.attach(signals));
    final live = <(Duration, AwardId?, ImageProvider?)>[];
    await show.run(() async {
      for (final (slide, player, isAwarded) in [
        ("one", red, true),
        ("one", blue, true),
        ("one", plain, true),
        ("two", red, true),
        ("two", blue, true),
        ("one", red, false),
        ("three", red, true),
        ("three", blue, true),
        ("four", red, true),
        ("four", blue, true),
      ]) {
        show.presentor.scripts.play(toggleAnswer(slide, player));
        await show.play(200.ms);
        if (isAwarded) {
          final shown = signals.read(quizCelebrations).last.celebration;
          live.add((show.recorder.elapsed, shown.award, shown.face));
        }
        await show.play(celebrationLength);
      }
    }, sources: [TakeScores(keeper, presentor: show.presentor)]);

    final take = ResolvedTake(show.memory.take);
    expect(
      [for (final (_, _, face) in live) (face as AssetImage?)?.assetName],
      [
        "red one",
        "blue one",
        null,
        "red two",
        "blue two",
        "red two",
        "blue three",
        "red one",
        "blue one",
      ],
      reason: "the room should see the next face for each award a player holds",
    );
    expect(
      [
        for (final (at, _, _) in live)
          for (final item in TakeScores.celebrationsAt(
            take,
            at,
            TakeScores.at(take, at, deck),
          ))
            (at, item.celebration.award, item.celebration.face),
      ],
      live,
      reason: "the replay should celebrate the same award with the same face",
    );
  });

  test("decisions of scripts are recorded once and cut ones cancelled", () {
    withClock(Clock.fixed(DateTime.utc(2026)), () {
      final show = _Show();
      addTearDown(show.presentor.dispose);
      final prize = Signal.constant(0);
      final player = ScriptPlayer(Signals());
      addTearDown(player.dispose);
      show.recorder.follow(
        show.presentor,
        sources: [
          TakeScripts(
            player,
            describe: (decided) => (
              operation: "prize.draw@1",
              result: {"prize": decided.writes[prize]},
              motion: null,
            ),
          ),
        ],
      );
      final handle = player.play(
        act((tx) {
          tx.set(prize, 7);
          return wait(1.seconds);
        }),
      );
      player.advance(500.ms);
      handle.cancel();
      unawaited(show.recorder.close());
      final outcome = show.memory.records.whereType<TakeOutcome>().single;
      expect(outcome.result, const {
        "prize": 7,
      }, reason: "the decision should be recorded with its meaning");
      expect(
        show.memory.records.whereType<TakeCancel>().single.target,
        outcome.id,
        reason: "cutting the script should cancel what the decision started",
      );
    });
  });

  testWidgets("Studio records only the live decisions a deck selects", (
    tester,
  ) async {
    final chosen = Signal.constant(0);
    final private = Signal.constant(0);
    final show = _Show();
    var started = 0;
    final deck = Deck(
      title: "Draw",
      slides: show.slides,
      builder: (context, child) => TakeSources(
        create: (presentor) {
          started++;
          return [
            TakeScripts(
              presentor.scripts,
              describe: (decision) => decision.writes.containsKey(chosen)
                  ? (
                      operation: "prize.draw@1",
                      result: {"prize": decision.writes[chosen]},
                      motion: null,
                    )
                  : null,
            ),
          ];
        },
        child: child,
      ),
    );
    Future<void> open(TakeRecorder? recorder) => tester.pumpWidget(
      MaterialApp(
        home: TakeRecorderScope(
          recorder: recorder,
          child: Builder(builder: deck.build),
        ),
      ),
    );
    await open(null);
    expect(started, 0, reason: "a rehearsal must leave the sources alone");
    await open(show.recorder);
    await open(show.recorder);
    final player = Presentation.maybePresentorOf(
      tester.element(find.byType(PresentedSlides)),
    )!.scripts;
    Script draw(int number) => act((tx) {
      tx.set(chosen, number);
      return nothing;
    });
    player
      ..play(draw(7))
      ..play(
        act((tx) {
          tx.set(private, 8);
          return nothing;
        }),
      );
    await show.recorder.close();
    player.play(draw(9));
    await tester.pumpWidget(const SizedBox());
    expect(started, 1, reason: "a rebuild must not start another recording");
    expect(show.memory.take.outcomes.values.single.result, {
      "prize": 7,
    }, reason: "only an approved result from the recording belongs in a take");
  });

  testWidgets("a presentation records its awards and stops from the dock", (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1440, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const player = Player("Red", id: "p1", color: Color(0xFFE5484D));
    final deck = Deck(
      title: "Quiz",
      extensions: [
        Quiz(players: const [player]),
      ],
      slides: [
        BigTextSlide(
          id: "q1",
          text: "Which one?",
        ).withQuestion(const Question(points: 3)),
      ],
    );
    _Memory? memory;
    final recorder = TakeRecorder(
      id: "take",
      talk: "quiz",
      title: "Quiz",
      open: (manifest) => memory = _Memory(manifest),
    );
    addTearDown(recorder.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: TakeRecorderScope(
          recorder: recorder,
          child: Builder(builder: deck.build),
        ),
      ),
    );
    await tester.pump(1.seconds);
    expect(
      find.byKey(const ValueKey("recording_stop")),
      findsOneWidget,
      reason: "a recording should show, with its stop, while the dock hides",
    );
    await tester.tap(find.byKey(const ValueKey("recording_hide")));
    await tester.pump();
    expect(
      (
        find.byKey(const ValueKey("recording")).evaluate().length,
        recorder.isRecording,
      ),
      (0, true),
      reason: "hiding it from the audience should keep the recording going",
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.pump(1.seconds);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.pump(1.seconds);

    final gesture = await tester.createGesture(kind: .mouse);
    addTearDown(gesture.removePointer);
    await gesture.addPointer(location: const Offset(720, 860));
    await gesture.moveTo(const Offset(720, 880));
    await tester.pump(500.ms);
    await tester.tap(find.byKey(const ValueKey("stop_take")));
    await tester.pump(500.ms);

    expect(memory!.isClosed, isTrue, reason: "the dock should save the take");
    expect(
      find.byKey(const ValueKey("stop_take")),
      findsNothing,
      reason: "the button should go once nothing is recorded",
    );
    final take = memory!.take;
    expect(
      [for (final outcome in take.outcomes.values) outcome.operation],
      [TakeScores.award, TakeScores.correction],
      reason: "marking and unmarking should be an award and its correction",
    );
    final resolved = ResolvedTake(take);
    final [award, corrected] = take.outcomes.values.toList();
    expect(
      award.motion?["length"],
      celebrationLength.inMicroseconds,
      reason: "a live award must remember the motion length",
    );
    int totalAt(Duration at) =>
        TakeScores.at(resolved, at, deck).totalOf(player);
    expect(
      [totalAt(award.at - 1.ms), totalAt(award.at), totalAt(corrected.at)],
      [0, 3, 0],
      reason: "the scores should be those of each moment of the take",
    );
  });
}
