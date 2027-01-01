import "dart:convert";
import "package:presentor_timing/presentor_timing.dart";
import "package:presentor_timing/takes.dart";
import "package:test/test.dart";

StudioSound _sound(String name, Duration length, String digit) =>
    StudioSound(hash: digit * 64, name: name, format: "wav", length: length);

final _voice = _sound("voice", 5.seconds, "a");
final _bell = _sound("bell", 1.seconds, "b");
final _song = _sound("song", 60.seconds, "c");

final _studio = StudioLayer(Overrides.none, [
  StudioClip(track: ClipTrack.voice, key: "Quiz/ask", sound: TalkSound(_voice)),
  StudioClip(
    id: "bell",
    track: ClipTrack.sound,
    key: "Quiz/ask/ring",
    sound: TalkSound(_bell),
  ),
  StudioClip(
    id: "song",
    track: ClipTrack.music,
    key: "Quiz/ask",
    sound: TalkSound(_song),
  ),
]);

TakeManifest _manifest({StudioLayer? studio}) => TakeManifest(
  id: "take1",
  talk: "quiz_night",
  title: "Quiz night",
  started: DateTime.utc(2030, 1, 2, 20),
  slides: const ["Quiz", "Aside"],
  played: Overrides({StudioSetting.hold.on("Quiz/ask"): 2.seconds}),
  studio: studio ?? _studio,
);

class _Script {
  final records = <TakeRecord>[];

  int get order => records.length + 1;

  void visit(
    String id,
    String key,
    int ms, {
    VisitEntry entry = VisitEntry.next,
    int within = 0,
    int slide = 0,
    String? resumes,
  }) => records.add(
    TakeVisit(
      order: order,
      at: ms.ms,
      id: id,
      key: key,
      slide: slide,
      stage: 0,
      within: within.ms,
      entry: entry,
      resumes: resumes,
    ),
  );

  void local(
    String visit,
    int ms,
    int within, {
    bool running = false,
    bool held = false,
  }) => records.add(
    TakeLocal(
      order: order,
      at: ms.ms,
      visit: visit,
      within: within.ms,
      running: running,
      held: held,
    ),
  );

  void cue(
    String visit,
    String key,
    int ms, {
    StudioKind kind = StudioKind.stage,
    bool reached = true,
  }) => records.add(
    TakeCue(
      order: order,
      at: ms.ms,
      visit: visit,
      key: key,
      kind: kind,
      reached: reached,
    ),
  );

  String award(
    String visit,
    int ms, {
    String player = "blue",
    String? corrects,
    String? delivery,
  }) {
    final id = "take1/$order";
    records.add(
      TakeOutcome(
        order: order,
        at: ms.ms,
        id: id,
        visit: visit,
        operation: corrects == null ? "award@1" : "award.correct@1",
        result: {"player": player, "points": 1},
        origin: TakeOrigin.presenter,
        corrects: corrects,
        delivery: delivery,
      ),
    );
    return id;
  }

  void cancel(String target, int ms) => records.add(
    TakeCancel(order: order, at: ms.ms, target: target, reason: "skipped"),
  );

  void end(int ms) => records.add(TakeEnd(order: order, at: ms.ms));

  PerformanceTake get take => PerformanceTake(_manifest(), records);

  String get text => encodeTakeHeader(_manifest()) + encodeTakeBatch(records);
}

/// A question, a digression and the question again where it was left.
({PerformanceTake take, String first, String second, String correction})
_evening() {
  final script = _Script()
    ..visit("v1", "Quiz/ask", 0, entry: VisitEntry.start)
    ..cue("v1", "Quiz/ask", 0)
    ..local("v1", 800, 800, running: false);
  final first = script.award("v1", 1000);
  final second = script.award("v1", 1000);
  script
    ..visit("v2", "Aside/story", 2000, entry: VisitEntry.jump, slide: 1)
    ..cue("v2", "Aside/story", 2000)
    ..visit(
      "v3",
      "Quiz/ask",
      5000,
      entry: VisitEntry.resume,
      within: 800,
      resumes: "v1",
    );
  final correction = script.award("v3", 6000, corrects: second);
  script.end(8000);
  return (
    take: script.take,
    first: first,
    second: second,
    correction: correction,
  );
}

Iterable<String> _ids(Iterable<ResolvedOutcome> outcomes) =>
    outcomes.map((outcome) => outcome.id);

void main() {
  test("a moment of a stage is found on the clock of the performance", () {
    final script = _Script()
      ..visit("a", "Quiz/ask", 1000, within: 200)
      ..local("a", 1500, 700, running: false)
      ..local("a", 3000, 2000, running: true)
      ..visit("b", "Quiz/tell", 4000);
    final take = PerformanceTake(_manifest(), [
      ...script.records,
      TakeEnd(order: script.order, at: 5.seconds),
    ]);
    final visit = take.visits.first;
    expect(
      [
        for (final within in [0, 200, 500, 700, 2000, 2500, 3000])
          take.momentOf(visit, within.ms)?.inMilliseconds,
      ],
      [800, 1000, 1300, 1500, 3000, 3500, 4000],
      reason: "a moment before the visit lies before it began",
    );
    expect(
      [take.momentOf(visit, 1.seconds), take.momentOf(visit, 3100.ms)],
      [null, null],
      reason: "a moment it skipped or never got to has no time",
    );
  });

  test("only the time a talk was held does not count as played", () {
    final script = _Script()
      ..visit("a", "Quiz/ask", 0)
      ..local("a", 0, 0, held: true)
      ..local("a", 1000, 0, running: true)
      ..local("a", 2000, 1000)
      ..local("a", 2500, 1000, held: true)
      ..visit("b", "Quiz/tell", 3000)
      ..local("b", 3000, 0, held: true)
      ..local("b", 3200, 0, running: true);
    final take = PerformanceTake(_manifest(), [
      ...script.records,
      TakeEnd(order: script.order, at: 4.seconds),
    ]);
    expect(
      [
        for (final (from, to) in [
          (0, 4000),
          (0, 500),
          (500, 1500),
          (1500, 2500),
          (2400, 3100),
          (3200, 4000),
        ])
          take.playedBetween(from.ms, to.ms).inMilliseconds,
      ],
      [2300, 0, 500, 1000, 100, 800],
      reason: "A stage that rests is played on beside, a held talk is not",
    );
    final first = take.visits.first;
    expect(
      [
        for (final at in [500, 1500, 2700])
          take.withinAt(first, at.ms).inMilliseconds,
      ],
      [0, 500, 1000],
      reason: "The stage should stand still where the talk was held",
    );
  });

  test("a take of before a wait was recorded reads as never held", () {
    final script = _Script()
      ..visit("a", "Quiz/ask", 0)
      ..local("a", 500, 500)
      ..local("a", 700, 500, held: true);
    final [before, held] = [
      for (final local in script.records.skip(1)) local.toJson(),
    ];
    expect(before, {
      "type": "local",
      "order": 2,
      "atUs": 500000,
      "visit": "a",
      "withinUs": 500000,
      "running": false,
    }, reason: "What was never held should be written as it always was");
    expect(
      [
        for (final json in [before, held])
          (TakeRecord.fromJson(json) as TakeLocal).held,
      ],
      [false, true],
      reason: "Only the record of a wait should read as one",
    );
  });

  group("a take's file", () {
    test("reads back what was written", () {
      final script = _Script()
        ..visit("v1", "Quiz/ask", 0, entry: VisitEntry.start)
        ..local("v1", 100, 100, running: false)
        ..cue(
          "v1",
          "Quiz/ask@late",
          200,
          kind: StudioKind.mark,
          reached: false,
        );
      final award = script.award("v1", 300, delivery: "tap-1");
      script
        ..cancel(award, 310)
        ..records.add(TakePause(order: script.order, at: 320.ms, paused: true))
        ..records.add(
          TakeLiveOnly(order: script.order, at: 330.ms, what: "a camera"),
        )
        ..end(400);

      final (:take, :problems) = readTakeLog(utf8.encode(script.text));

      expect(problems, isEmpty, reason: "a whole take has no problems");
      expect(
        take!.records.map((record) => record.toJson()),
        script.records.map((record) => record.toJson()),
        reason: "every record should come back as it was",
      );
      expect(
        take.manifest.toJson(),
        _manifest().toJson(),
        reason: "the pinned talk should come back as it was",
      );
    });

    test("plays until its last whole save after a crash", () {
      final script = _Script()..visit("v1", "Quiz/ask", 0);
      final saved = script.text;
      final more = encodeTakeBatch([
        TakeCue(
          order: 2,
          at: 10.ms,
          visit: "v1",
          key: "Quiz/ask",
          kind: StudioKind.stage,
          reached: true,
        ),
      ]);
      for (var kept = 1; kept < more.length; kept++) {
        final (:take, :problems) = readTakeLog(
          utf8.encode(saved + more.substring(0, kept)),
        );
        expect(
          take!.records,
          hasLength(1),
          reason: "a save cut off after $kept letters should not count",
        );
        expect(
          problems.where((problem) => problem.isDamage),
          isEmpty,
          reason: "a cut off save loses nothing that was promised",
        );
      }
    });

    test("leaves out a batch that changed on disk and says so", () {
      final script = _Script()
        ..visit("v1", "Quiz/ask", 0)
        ..award("v1", 10);
      final damaged = script.text.replaceFirst('"blue"', '"gold"');
      final (:take, :problems) = readTakeLog(utf8.encode(damaged));
      expect(take, isNull, reason: "no visit is left to show");
      expect(
        problems.first.isDamage,
        isTrue,
        reason: "changed records should count as damage",
      );
    });

    test("leaves out records that contradict the ones before", () {
      final script = _Script()
        ..visit("v1", "Quiz/ask", 100)
        ..award("v9", 200)
        ..award("v1", 50)
        ..award("v1", 300, corrects: "take1/77")
        ..award("v1", 400, delivery: "tap")
        ..award("v1", 500, delivery: "tap")
        ..end(600);
      final (:take, :problems) = readTakeLog(utf8.encode(script.text));
      expect(take!.outcomes.values.map((outcome) => outcome.at), [
        400.ms,
      ], reason: "only the outcome that fits should be kept, a retry once");
      expect(problems, hasLength(4), reason: "each one left out is told");
    });

    test("refuses a newer format and a broken manifest", () {
      final text = _Script().text;
      for (final broken in [
        "",
        "nothing",
        text.replaceFirst('"presentorTake":1', '"presentorTake":2'),
        text.replaceFirst('"played":{', '"played":{"x":3,'),
        text.replaceFirst('"id":"take1"', '"id":"../take1"'),
      ]) {
        final (:take, :problems) = readTakeLog(utf8.encode(broken));
        expect(take, isNull, reason: "$broken should not read");
        expect(problems, hasLength(1), reason: "the reason should be told");
      }
    });
  });

  group("a resolved take", () {
    test("keeps the time of a stage that rested and was left", () {
      final resolved = ResolvedTake(_evening().take);
      expect(resolved.length, 8.seconds, reason: "nothing is edited");
      Duration within(Duration at) => resolved.shownAt(at)!.within;
      expect(within(500.ms), 500.ms, reason: "the stage was moving");
      expect(within(1900.ms), 800.ms, reason: "the stage was at rest");
      expect(within(3.seconds), 1.seconds, reason: "the digression moves");
      expect(within(5.seconds), 800.ms, reason: "it goes on where it was");
      expect(
        resolved.shownAt(5.seconds)!.visit.id,
        "v3",
        reason: "coming back is a visit of its own",
      );
    });

    test("a correction takes back only its own award", () {
      final evening = _evening();
      final resolved = ResolvedTake(evening.take);
      expect(_ids(resolved.standingAt(5.seconds)), [
        evening.first,
        evening.second,
      ], reason: "two equal awards are two awards");
      expect(_ids(resolved.standingAt(6.seconds)), [
        evening.first,
      ], reason: "the correction names the second award");
    });

    test("a trim carries what already holds and is quiet about it", () {
      final evening = _evening();
      final resolved = ResolvedTake(evening.take, [
        TrimTake(1500.ms, 7.seconds),
      ]);
      expect(resolved.length, 5500.ms, reason: "the trim is the length");
      expect(resolved.conflicts, isEmpty, reason: "a trim contradicts nothing");
      expect(_ids(resolved.standingAt(Duration.zero)), [
        evening.first,
        evening.second,
      ], reason: "both awards already hold on the first frame");
      expect(
        resolved.moments
            .map((moment) => moment.record)
            .whereType<TakeOutcome>(),
        [evening.take.outcomes[evening.correction]],
        reason: "only the correction happens within the trim",
      );
      expect(_ids(resolved.standingAt(4500.ms)), [
        evening.first,
      ], reason: "the correction still belongs to the second award");
    });

    test("cutting a digression closes the gap", () {
      final resolved = ResolvedTake(_evening().take, const [CutVisit("v2")]);
      expect(resolved.length, 5.seconds, reason: "three seconds are gone");
      expect(
        resolved.shownAt(2.seconds)!.within,
        800.ms,
        reason: "the question goes on where it was left",
      );
      expect(resolved.conflicts, isEmpty, reason: "nothing was decided there");
    });

    test("cutting a visit asks about what was decided in it", () {
      final script = _Script()
        ..visit("v1", "Quiz/ask", 0)
        ..visit("v2", "Aside/story", 1000);
      final award = script.award("v2", 1500);
      script
        ..visit("v3", "Quiz/ask", 2000)
        ..end(3000);
      const cut = CutVisit("v2");
      final conflict = ResolvedTake(script.take, const [cut]).conflicts.single;
      expect(conflict.kind, TakeConflictKind.inCut, reason: "it was accepted");

      final [keep, drop] = conflict.resolutions;
      final kept = ResolvedTake(script.take, [cut, ...keep.edits]);
      expect(kept.conflicts, isEmpty, reason: "keeping it settles it");
      expect(
        kept.outcomes.single.output,
        1.seconds,
        reason: "it holds from the cut on",
      );
      expect(kept.outcomes.single.id, award, reason: "it is the same award");
      final dropped = ResolvedTake(script.take, [cut, ...drop.edits]);
      expect(dropped.conflicts, isEmpty, reason: "dropping it settles it");
      expect(dropped.outcomes, isEmpty, reason: "it was left out");
    });

    test("moving an award past its correction is a conflict to settle", () {
      final evening = _evening();
      final move = MoveOutcome(evening.second, 7.seconds);
      final conflict = ResolvedTake(evening.take, [move]).conflicts.single;
      expect(
        (conflict.kind, conflict.outcome),
        (TakeConflictKind.beforeTarget, evening.correction),
        reason: "the correction would come first",
      );
      expect(
        conflict.resolutions,
        hasLength(3),
        reason: "move along, leave out or correct the other award",
      );
      for (final resolution in conflict.resolutions) {
        expect(
          ResolvedTake(evening.take, [move, ...resolution.edits]).conflicts,
          isEmpty,
          reason: "${resolution.label} should settle it",
        );
      }
    });

    test("dropping an award leaves its correction without a target", () {
      final evening = _evening();
      final resolved = ResolvedTake(evening.take, [
        DropOutcome(evening.second),
      ]);
      expect(
        resolved.conflicts.single.kind,
        TakeConflictKind.withoutTarget,
        reason: "the correction must not take back anything else by itself",
      );
      expect(_ids(resolved.standingAt(8.seconds)), [
        evening.first,
      ], reason: "the other award is untouched");
    });

    test("edits of what is not there and of everything are told", () {
      final take = _evening().take;
      expect(
        ResolvedTake(take, const [CutVisit("v9")]).conflicts.single.kind,
        TakeConflictKind.missing,
        reason: "the take has no such visit",
      );
      final empty = ResolvedTake(take, const [
        CutVisit("v1"),
        CutVisit("v2"),
        CutVisit("v3"),
      ]);
      expect(
        empty.conflicts.map((conflict) => conflict.kind),
        contains(TakeConflictKind.empty),
        reason: "nothing is left to play",
      );
      expect(empty.shownAt(1.seconds), isNull, reason: "nothing shows");
    });

    test("retiming a visit moves its outcomes along, without drift", () {
      final evening = _evening();
      final resolved = ResolvedTake(evening.take, [
        RetimeVisit("v1", 3.seconds),
      ]);
      expect(resolved.length, 9.seconds, reason: "one second was added");
      expect(
        resolved.outcomes.first.output,
        1500.ms,
        reason: "halfway the visit stays halfway",
      );
      final segment = resolved.segments.first;
      for (var frame = 0; frame <= 180; frame++) {
        final output = Duration(microseconds: frame * 1000000 ~/ 60);
        final there = segment.outputAt(segment.sourceAt(output));
        expect(
          (there - output).inMicroseconds.abs(),
          lessThanOrEqualTo(2),
          reason: "frame $frame should map there and back",
        );
      }
    });

    test("a visit of an hour keeps the length and the moments it is given", () {
      final script = _Script()
        ..visit("v1", "Quiz/ask", 0)
        ..end(3600000);
      final resolved = ResolvedTake(script.take, [
        RetimeVisit("v1", 3500.seconds),
      ]);
      expect(resolved.length, 3500.seconds, reason: "it should not vanish");
      final segment = resolved.segments.single;
      expect(
        (
          segment.sourceAt(Duration.zero),
          segment.sourceAt(1750.seconds),
          segment.sourceAt(3500.seconds),
        ),
        (Duration.zero, 1800.seconds, 3600.seconds),
        reason: "its start, middle and end should stay those",
      );
      expect(
        segment.outputAt(1800.seconds),
        1750.seconds,
        reason: "a moment should map back to where it plays",
      );
    });
  });

  group("a traversal", () {
    test("gives every moment once, in the order they were accepted", () {
      final resolved = ResolvedTake(_evening().take);
      final play = TakeTraversal(resolved)..land(Duration.zero);
      final told = [
        for (var at = 0; at <= 8000; at += 700) ...play.advance(at.ms),
        ...play.advance(8.seconds),
      ];
      expect(
        told.map((moment) => moment.record.order),
        resolved.moments.map((moment) => moment.record.order),
        reason: "uneven steps should still give each moment once",
      );
      expect(
        told.first.at,
        Duration.zero,
        reason: "what happens at zero belongs to a pass from the start",
      );
    });

    test("landing is quiet and ends the pass before it", () {
      final evening = _evening();
      final play = TakeTraversal(ResolvedTake(evening.take))
        ..land(Duration.zero);
      final pass = play.pass;
      play
        ..advance(3.seconds)
        ..land(1.seconds);
      expect(play.pass, isNot(pass), reason: "older work lost its authority");
      expect(
        play.advance(1900.ms),
        isEmpty,
        reason: "awards at the landing itself already hold",
      );
      play.land(900.ms);
      expect(
        play.advance(1.seconds),
        hasLength(2),
        reason: "going back plays both awards again",
      );
    });
  });

  group("the sound of a take", () {
    PerformanceTake take() {
      final script = _Script()
        ..visit("v1", "Quiz/ask", 0)
        ..cue("v1", "Quiz/ask", 0)
        ..cue("v1", "Quiz/ask/ring", 1500, kind: StudioKind.beat)
        ..visit("v2", "Aside/story", 2000)
        ..visit("v3", "Quiz/ask", 4000, entry: VisitEntry.next)
        ..cue("v3", "Quiz/ask", 4000)
        ..end(20000);
      return script.take;
    }

    List<(String, Duration, Duration)> heard(List<TakeEdit> edits) => [
      for (final clip in ResolvedTake(take(), edits).placeSound())
        (clip.sound.name, clip.start, clip.fadeAt ?? clip.end),
    ];

    test("plays a voice in each visit and lets effects ring out", () {
      expect(
        heard(const []),
        unorderedEquals([
          ("voice", 0.ms, 2.seconds),
          ("song", 0.ms, 60.seconds),
          ("bell", 1500.ms, 2500.ms),
          ("voice", 4.seconds, 9.seconds),
        ]),
        reason: "each visit plays its own sounds and the music goes on",
      );
    });

    test("goes on from the middle of a sound after a trim", () {
      final sounds = ResolvedTake(take(), [
        TrimTake(1.seconds, 3.seconds),
      ]).placeSound().mixFrom(Duration.zero, until: 2.seconds);
      expect(
        [
          for (final mix in sounds)
            (mix.placed.sound.name, mix.delay, mix.seek),
        ],
        unorderedEquals([
          ("voice", 0.ms, 1.seconds),
          ("song", 0.ms, 1.seconds),
          ("bell", 500.ms, 0.ms),
        ]),
        reason: "a trim must not start a sound over",
      );
    });
  });

  group("a version of a take", () {
    test("undoes, redoes and reads back", () {
      final take = _evening().take;
      final branch = TakeBranch.of(take).adding([const CutVisit("v2")]).adding([
        TrimTake(0.ms, 6.seconds),
      ]).undo();
      expect(branch.edits, hasLength(1), reason: "the trim was undone");
      final read = TakeBranch.decode(branch.encode(), take);
      expect(
        read.encode(),
        branch.encode(),
        reason: "the version should come back whole, with what was undone",
      );
      expect(read.redo().edits, hasLength(2), reason: "the trim is back");
      expect(
        read.adding([const CutVisit("v1")]).undone,
        isEmpty,
        reason: "a new edit forgets what was undone",
      );
    });

    test("does not land on another recording", () {
      final evening = _evening();
      final text = TakeBranch.of(evening.take).encode();
      final longer = PerformanceTake(evening.take.manifest, [
        ...evening.take.records.take(3),
      ]);
      expect(
        () => TakeBranch.decode(text, longer),
        throwsFormatException,
        reason: "edits of another recording mean nothing here",
      );
    });

    group("that two editors changed", () {
      final start = TakeBranch.of(_evening().take)
          .adding([RetimeVisit("v1", 9.seconds)])
          .adding([RetimeVisit("v1", 10.seconds)]);

      test("takes a step back only while it is still the last one", () {
        final undo = start.undo().since(start);
        final theirs = start.adding([RetimeVisit("v1", 12.seconds)]);
        expect(
          theirs.replaying(undo),
          isNull,
          reason: "the undo was never about the step they added",
        );
        final untouched = start.adding([const CutVisit("v2")]).undo();
        expect(
          untouched.replaying(undo)!.steps,
          hasLength(1),
          reason: "the step to undo is still the last one there",
        );
      });

      test("gets every step one of them could not save", () {
        final mine = start.undo().adding([const CutVisit("v2")]).adding([
          TrimTake(1.seconds, 2.seconds),
        ]);
        final theirs = start.adding([const DropOutcome("take1/3")]);
        final change = mine.since(start);
        expect(theirs.replaying(change)!.edits.map((edit) => edit.subject), [
          "visit v1",
          "visit v1",
          "outcome take1/3",
          "visit v2",
          "trim",
        ], reason: "both later steps should come on top of theirs");
        expect(
          change.overlaps(theirs.since(start)),
          isFalse,
          reason: "they decided about different things",
        );
        expect(
          change.overlaps(
            start.adding([TrimTake(0.seconds, 1.seconds)]).since(start),
          ),
          isTrue,
          reason: "both trimmed the take",
        );
      });
    });
  });
}
