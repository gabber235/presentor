import "dart:async";

import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/quiz.dart";
import "package:presentor/takes.dart";
import "package:presentor_launcher/presentor_launcher.dart";
import "package:presentor_launcher/src/studio/studio_screen.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio/take_controller.dart";
import "package:presentor_launcher/src/studio/take_store.dart";

final _height = Signal.constant(0.0, debugLabel: "height");

class _Quiz extends Slide with QuestionSlide {
  const _Quiz(this.id);

  @override
  final String id;

  @override
  Question get question => const Question(points: 3);

  @override
  Widget build(BuildContext context) => Center(
    child: Text(
      "$id: ${Scores.of(context).totalOf(_red)} points",
      style: const TextStyle(fontSize: 72),
    ),
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("ask", (ref) sync* {
      yield ref.beat("rise", 400.ms, (time) => _height(1.0, time));
    });
    yield ref.stage("answer", (ref) sync* {
      yield ref.beat("fall", 400.ms, (time) => _height(0.0, time));
    });
  }
}

const _red = Player("Rowan", id: "p1", color: Color(0xFFE5484D));
const _blue = Player("Morgan", id: "p2", color: Color(0xFF3355FF));

const _deck = Deck(
  title: "Quiz night",
  slides: [_Quiz("one"), _Quiz("two")],
  extensions: [
    Quiz(players: [_red, _blue], memory: ScoreMemory.none),
  ],
  designSize: Size(1440, 900),
);

/// Takes kept in memory as the text of their files.
class _Store implements TakeStore {
  final logs = <String, String>{};
  final edits = <String, String>{};

  @override
  Future<List<TakeEntry>> list() async => [
    for (final MapEntry(key: id, value: log) in logs.entries)
      if (readTakeLog(log).take case final take?)
        TakeEntry(
          id: id,
          started: take.manifest.started,
          length: take.length,
          visits: take.visits.length,
          isWhole: take.isClosed,
        ),
  ];

  @override
  TakeSink begin(TakeManifest manifest) {
    logs[manifest.id] = encodeTakeHeader(manifest);
    return _Sink((records) {
      logs[manifest.id] = logs[manifest.id]! + encodeTakeBatch(records);
    });
  }

  @override
  Future<StoredTake> open(String id) async {
    final (:take, :problems) = readTakeLog(logs[id]!);
    return StoredTake(
      take: take!,
      problems: problems,
      branch: switch (edits[id]) {
        null => TakeBranch.of(take),
        final text => TakeBranch.decode(text, take),
      },
    );
  }

  @override
  Future<void> saveEdits(TakeBranch branch, {required int over}) async {
    final take = readTakeLog(logs[branch.take]!).take!;
    final kept = switch (edits[branch.take]) {
      null => 0,
      final text => TakeBranch.decode(text, take).revision,
    };
    if (kept != over) throw TakeEditConflict(kept);
    edits[branch.take] = branch.encode();
  }

  @override
  Future<void> delete(String id) async => logs.remove(id);
}

class _Sink implements TakeSink {
  _Sink(this.write);

  final void Function(List<TakeRecord> records) write;
  final _records = <TakeRecord>[];

  @override
  void add(TakeRecord record) => _records.add(record);

  @override
  Future<void> close() async => write(_records);
}

class _File implements StudioFile {
  final _events = StreamController<StudioFileEvent>.broadcast();

  @override
  String get folder => "";

  @override
  AudioFolders get folders => const AudioFolders(talk: "", library: "");

  @override
  SoundLibrary get library => SoundLibrary.none;

  @override
  StudioRows get rows => StudioRows.empty;

  @override
  Stream<StudioFileEvent> get events => _events.stream;

  @override
  Future<void> close() => _events.close();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Recorder implements StudioRecorder {
  @override
  Future<void> dispose() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

extension on WidgetTester {
  Future<void> hit(LogicalKeyboardKey key, [Duration? then]) async {
    await sendKeyEvent(key);
    await pump();
    await play(then ?? 100.ms);
  }

  Future<void> play(Duration duration) async {
    for (var time = Duration.zero; time < duration; time += 20.ms) {
      await pump(20.ms);
    }
  }

  Future<void> tapOn(String key) async {
    await tap(find.byKey(ValueKey(key)));
    await pump();
    await pump(300.ms);
  }

  /// Opens the studio of the quiz whose takes are in [store].
  Future<void> openStudio(
    _Store store, {
    SoundLibrary library = SoundLibrary.none,
    Deck deck = _deck,
  }) async {
    view
      ..physicalSize = const Size(1440, 900)
      ..devicePixelRatio = 1;
    addTearDown(view.reset);
    await pumpWidget(
      TalkApp(
        deck: deck,
        themeMemory: ThemeModeMemory.none,
        studio: TalkStudio(
          ValueNotifier(StudioLayer.none),
          library: ValueNotifier(library),
          openSession: () => StudioSession(
            talkId: "studio_test",
            workspacePath: "/studio_test",
            file: _File(),
            audio: const SilentStudioAudio(),
            recorder: _Recorder(),
            takes: store,
          ),
        ),
      ),
    );
    await pump();
    await hit(LogicalKeyboardKey.keyS);
  }

  StudioTakes get takes =>
      widget<StudioScreen>(find.byType(StudioScreen)).controller.takes!;

  /// Records a quiz with a marked answer, a look back and its correction,
  /// and opens the take.
  Future<void> perform(
    _Store store, {
    SoundLibrary library = SoundLibrary.none,
  }) async {
    await openStudio(store, library: library);
    await tapOn("studio_takes");
    await tapOn("take_record");
    await play(600.ms);
    await hit(LogicalKeyboardKey.arrowRight, 600.ms);
    await hit(LogicalKeyboardKey.digit1, 400.ms);
    await hit(LogicalKeyboardKey.arrowLeft, 800.ms);
    await hit(LogicalKeyboardKey.arrowRight, 400.ms);
    await hit(LogicalKeyboardKey.digit1, 400.ms);
    await hit(LogicalKeyboardKey.arrowRight, 600.ms);
    await hit(LogicalKeyboardKey.keyS);
    await pump(100.ms);
  }
}

List<(String, VisitEntry)> _visitsOf(ResolvedTake take) => [
  for (final part in take.segments) (part.visit.key, part.visit.entry),
];

void main() {
  setUp(Playthrough.forgetShared);

  testWidgets("preview, cancel and apply a reassigned award as a single edit", (
    tester,
  ) async {
    final store = _Store();
    await tester.perform(store);
    final takes = tester.takes;
    final recording = store.logs.values.single;
    final [award, correction] = takes.resolved.outcomes;
    await tester.tapOn("take_outcome:${award.id}");
    await tester.tapOn("take_edit_outcome");
    final amount = find.byKey(const ValueKey("parameter:points"));
    await tester.enterText(amount, "0");
    await tester.pump();
    expect(
      find.text("Enter a whole number of at least 1."),
      findsOneWidget,
      reason: "a score needs a positive number",
    );
    await tester.tapOn("outcome_apply");
    expect(store.edits, isEmpty, reason: "invalid input should not save");
    await tester.enterText(amount, "6");
    await tester.pump();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey("outcome_preview")),
        matching: find.text("one: 6 points"),
      ),
      findsOneWidget,
      reason: "the draft should reach the actual replay picture",
    );
    await tester.tapOn("outcome_cancel");
    expect(store.edits, isEmpty, reason: "a draft should leave no history");
    await tester.tapOn("take_edit_outcome");
    await tester.tapOn("parameter:player");
    await tester.tap(find.text("Morgan").last);
    await tester.pumpAndSettle();
    await tester.enterText(amount, "7");
    await tester.pump();
    expect(
      find.text("Morgan  ·  0 → 7"),
      findsOneWidget,
      reason: "the new recipient's total should be visible before applying",
    );
    await tester.tapOn("outcome_apply");
    expect(
      takes.branch.steps,
      hasLength(1),
      reason: "recipient and amount should undo together",
    );
    int total(Player player, Duration at) =>
        TakeScores.at(takes.resolved, at, _deck).totalOf(player);
    expect(
      total(_blue, award.output!),
      7,
      reason: "the selected player should get the revised amount",
    );
    expect(
      total(_blue, correction.output!),
      0,
      reason: "the recorded correction should follow the same award",
    );
    await tester.tapOn("take_undo");
    expect(
      total(_red, award.output!),
      3,
      reason: "one undo restores the recorded score",
    );
    await tester.tapOn("take_redo");
    await takes.open(takes.opened!.take.id);
    await tester.pump();
    expect(
      total(_blue, award.output!),
      7,
      reason: "reopening the take should restore its edit",
    );
    expect(
      store.logs.values.single,
      recording,
      reason: "the source recording should not change",
    );
    expect(
      find.byKey(const ValueKey("take_film")),
      findsOneWidget,
      reason: "the open take should have a dedicated film export action",
    );
    tester.view.physicalSize = const Size(800, 640);
    await tester.pump();
    await tester.tapOn("take_browse");
    await tester.enterText(
      find.byKey(const ValueKey("outcome_search")),
      "morgan",
    );
    await tester.pump();
    expect(
      find.byKey(ValueKey("outcome_open:${correction.id}")),
      findsNothing,
      reason: "the browser should filter out unrelated marks",
    );
    await tester.tapOn("outcome_open:${award.id}");
    expect(
      takes.selectedOutcome,
      award.id,
      reason:
          "a laptop user can find the revised recipient without hitting a small timeline mark",
    );
    expect(
      takes.playhead,
      award.output,
      reason: "choosing a result should land on it",
    );
  });

  testWidgets("an award cannot swallow a later award for the same answer", (
    tester,
  ) async {
    await tester.openStudio(_Store());
    await tester.tapOn("studio_takes");
    await tester.tapOn("take_record");
    await tester.play(600.ms);
    await tester.hit(LogicalKeyboardKey.digit1, 500.ms);
    await tester.hit(LogicalKeyboardKey.digit2, 500.ms);
    await tester.hit(LogicalKeyboardKey.keyS);
    await tester.pump(100.ms);
    final takes = tester.takes;
    await tester.tapOn("take_outcome:${takes.resolved.outcomes.first.id}");
    await tester.tapOn("take_edit_outcome");
    await tester.tapOn("parameter:player");
    await tester.tap(find.text("Morgan").last);
    await tester.pumpAndSettle();
    expect(
      find.textContaining("already has an award"),
      findsOneWidget,
      reason: "both awards would be active for one answer",
    );
    await tester.tapOn("outcome_apply");
    expect(
      takes.branch.steps,
      isEmpty,
      reason: "an ambiguous award should never be saved",
    );
  });

  testWidgets("a custom operation exposes only declared fields", (
    tester,
  ) async {
    final store = _Store();
    final deck = Deck(
      title: "Workshop",
      slides: _deck.slides,
      presenter: PresenterInterface(
        outcomeFields: {
          "give@1": [
            StudioParameter.choice(
              "owner",
              "Owner",
              fallback: "a",
              choices: {"a": "Alpha", "b": "Beta"},
            ),
            StudioParameter.integer(
              "count",
              "Amount",
              fallback: 2,
              min: 1,
              max: 5,
            ),
          ],
        },
      ),
    );
    await tester.openStudio(store, deck: deck);
    await tester.tapOn("studio_takes");
    await tester.tapOn("take_record");
    await tester.play(600.ms);
    final recorder = tester
        .widget<TakeRecorderScope>(find.byType(TakeRecorderScope).first)
        .recorder!;
    final id = recorder.accept(
      operation: "give@1",
      result: {"owner": "a", "count": 2, "token": 17},
    );
    await tester.play(600.ms);
    await tester.hit(LogicalKeyboardKey.keyS);
    await tester.pump(100.ms);
    await tester.tapOn("take_outcome:$id");
    await tester.tapOn("take_edit_outcome");
    await tester.tapOn("parameter:owner");
    await tester.tap(find.text("Beta").last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey("parameter:count")), "4");
    await tester.pump();
    await tester.tapOn("outcome_apply");
    expect(tester.takes.resolved.outcomes.single.record.result, {
      "owner": "b",
      "count": 4,
      "token": 17,
    }, reason: "the edit should preserve every undeclared field");
    await tester.tapOn("take_browse");
    await tester.enterText(
      find.byKey(const ValueKey("outcome_search")),
      "Beta",
    );
    await tester.pump();
    expect(
      find.byKey(ValueKey("outcome_open:$id")),
      findsOneWidget,
      reason: "a custom outcome should be searchable by its new owner",
    );
  });

  testWidgets("a performance is recorded from the studio and opens there", (
    tester,
  ) async {
    final store = _Store();
    await tester.perform(store);
    final takes = tester.takes;
    expect(store.logs, hasLength(1), reason: "one performance is one take");
    expect(_visitsOf(takes.resolved), const [
      ("one/ask", VisitEntry.start),
      ("one/answer", VisitEntry.next),
      ("one/ask", VisitEntry.back),
      ("one/answer", VisitEntry.resume),
      ("two/ask", VisitEntry.next),
    ], reason: "the visits should show in the order they were performed");
    expect(
      find.text("one: 0 points"),
      findsOneWidget,
      reason: "the take should open on its first slide with its first scores",
    );
    expect(takes.warnings, isEmpty, reason: "the talk is still the same");
  });

  testWidgets("scrubbing shows the scores of each moment", (tester) async {
    final store = _Store();
    await tester.perform(store);
    final takes = tester.takes;
    final [award, correction] = takes.resolved.outcomes;
    final before = store.logs.values.single;
    for (final (at, points) in [
      (award.output! + 10.ms, 3),
      (correction.output! + 10.ms, 0),
      (award.output! - 10.ms, 0),
    ]) {
      takes.seek(at);
      await tester.pump(50.ms);
      expect(
        find.textContaining("$points points"),
        findsOneWidget,
        reason: "at $at the slide should show the scores of then",
      );
      expect(
        find.byType(PlayerCelebration),
        points == 0 ? findsNothing : findsOneWidget,
        reason: "the playhead should show only the active celebration",
      );
    }
    expect(
      store.logs.values.single,
      before,
      reason: "scrubbing should accept nothing again",
    );
  });

  testWidgets("a take plays through and stops at its end", (tester) async {
    await tester.perform(_Store());
    final takes = tester.takes..seek(Duration.zero);
    await tester.hit(LogicalKeyboardKey.space, 200.ms);
    expect(takes.playing, isTrue, reason: "space should play the take");
    expect(
      takes.playhead,
      greaterThan(100.ms),
      reason: "the playhead should move",
    );
    await tester.play(takes.resolved.length);
    expect(
      (takes.playing, takes.playhead),
      (false, takes.resolved.length),
      reason: "it should stop at the end",
    );
  });

  testWidgets("cutting a detour is saved beside the take and undone", (
    tester,
  ) async {
    final store = _Store();
    await tester.perform(store);
    final takes = tester.takes;
    final log = store.logs.values.single;
    final length = takes.resolved.length;
    final detour = takes.resolved.segments[2];
    await tester.tapOn("take_visit:${detour.visit.id}");
    await tester.hit(LogicalKeyboardKey.delete);
    expect(
      takes.resolved.length,
      length - (detour.end - detour.start),
      reason: "the take should close up over the cut",
    );
    expect(takes.isSaved, isTrue, reason: "the edit should be saved at once");
    expect(
      (store.logs.values.single, store.edits.length),
      (log, 1),
      reason: "the recording should stay as it was",
    );
    await tester.hit(LogicalKeyboardKey.keyZ);
    expect(takes.resolved.length, length, reason: "undo should bring it back");
  });

  testWidgets("cutting an accepted answer asks what to do with it", (
    tester,
  ) async {
    await tester.perform(_Store());
    final takes = tester.takes;
    await tester.tapOn("take_visit:${takes.resolved.segments[1].visit.id}");
    await tester.tapOn("take_cut_visit");
    final conflict = takes.resolved.conflicts.first;
    expect(
      find.text(conflict.message),
      findsOneWidget,
      reason: "an answer in a cut visit should not vanish silently",
    );
    expect(
      takes.blockersOf(const TakeDisclosure()),
      isNotEmpty,
      reason: "a take with something to settle should not be shared",
    );
    while (takes.resolved.conflicts.isNotEmpty) {
      await tester.tap(
        find.text(takes.resolved.conflicts.first.resolutions.first.label).first,
      );
      await tester.pump(100.ms);
    }
    expect(
      takes.blockersOf(const TakeDisclosure()),
      isEmpty,
      reason: "a settled take can be shared",
    );
  });

  testWidgets("trimming keeps what the playhead stands on", (tester) async {
    await tester.perform(_Store());
    final takes = tester.takes..seek(700.ms);
    await tester.hit(LogicalKeyboardKey.keyI);
    expect(
      (takes.playhead, takes.resolved.segments.first.from),
      (Duration.zero, 700.ms),
      reason: "the take should start where the playhead stood",
    );
    takes.seek(500.ms);
    await tester.hit(LogicalKeyboardKey.keyO);
    expect(
      takes.resolved.length,
      500.ms,
      reason: "the end should be trimmed on top of the start",
    );
  });

  testWidgets("edits of someone else are kept and mine offered again", (
    tester,
  ) async {
    final store = _Store();
    await tester.perform(store);
    final takes = tester.takes;
    final id = takes.opened!.take.id;
    final detour = takes.resolved.segments[2].visit.id;
    store.edits[id] = takes.branch.adding([CutVisit(detour)]).encode();
    takes.edit([TrimTake(Duration.zero, 2.seconds)]);
    await tester.pump();
    await tester.pump();
    expect(
      (takes.hasLostEdit, takes.resolved.segments.length),
      (true, 4),
      reason: "the edits saved in between should show",
    );
    await tester.tapOn("take_repeat");
    expect(takes.branch.edits.map((edit) => edit.runtimeType), [
      CutVisit,
      TrimTake,
    ], reason: "my edit should come on top of theirs");
  });

  testWidgets("sharing leaves names out unless they are approved", (
    tester,
  ) async {
    await tester.perform(_Store());
    final open = tester.takes;
    final texts = <String>[];
    final takes = StudioTakes(
      deck: _deck,
      store: open.store,
      audio: const SilentStudioAudio(),
      timeline: open.timeline,
      library: open.library,
      exporter: (name, text) async {
        texts.add(text);
        return name;
      },
    );
    addTearDown(takes.dispose);
    await takes.open(open.opened!.take.id);
    expect(
      await takes.export(const TakeDisclosure()),
      isTrue,
      reason: "a whole take without conflicts can be shared",
    );
    for (final private in ["Quiz night", "p1", "one", "ask", "award"]) {
      expect(
        texts.single,
        isNot(contains('"$private')),
        reason: "$private was never approved",
      );
    }
    expect(
      await takes.export(const TakeDisclosure(title: "The day p1 won")),
      isFalse,
      reason: "a title that names a player should be held back",
    );
  });

  testWidgets("the share dialog lists only fields to approve", (tester) async {
    await tester.perform(_Store());
    await tester.tapOn("take_export");
    expect(
      tester
          .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
          .every((box) => box.value == false),
      isTrue,
      reason: "nothing should be approved beforehand",
    );
    await tester.enterText(
      find.byKey(const ValueKey("take_export_title")),
      "Quiz with p1",
    );
    await tester.pump();
    expect(
      find.textContaining('"p1"'),
      findsOneWidget,
      reason: "the editor should see what a title gives away",
    );
  });

  testWidgets("only a legacy take depends on the library of today", (
    tester,
  ) async {
    final hash = "a" * 64;
    final store = _Store();
    await tester.perform(
      store,
      library: SoundLibrary({
        hash: StudioSound(
          hash: hash,
          name: "bell",
          format: "wav",
          length: 200.ms,
        ),
      }, const {}),
    );
    final takes = tester.takes;
    expect(
      takes.warnings,
      isEmpty,
      reason: "recorded sound should not require unused library entries",
    );
    final recorded = takes.opened!.take;
    final legacy = TakeManifest.fromJson({
      ...recorded.manifest.toJson(),
      "initial": {...recorded.manifest.initial}..remove("audio"),
    });
    store.logs[legacy.id] =
        encodeTakeHeader(legacy) + encodeTakeBatch(recorded.records);
    await takes.open(legacy.id);
    await tester.pump();
    expect(takes.warnings, [
      startsWith("1 sounds of the library"),
    ], reason: "the take should know the library it was performed with");
  });
}
