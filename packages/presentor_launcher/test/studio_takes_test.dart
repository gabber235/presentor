import "dart:async";
import "dart:convert";
import "dart:ui" show AppExitResponse;

import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/quiz.dart";
import "package:presentor/takes.dart";
import "package:presentor_launcher/presentor_launcher.dart";
import "package:presentor_launcher/src/opening/stored_picture.dart";
import "package:presentor_launcher/src/studio/studio_screen.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio/take_controller.dart";
import "package:presentor_launcher/src/studio/take_store.dart";

import "studio_fakes.dart";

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
  bool recording = false;

  @override
  bool isWriting(String id) => recording;

  void interrupt(PerformanceTake take) {
    logs[take.id] =
        encodeTakeHeader(take.manifest) +
        encodeTakeBatch(
          take.records.where((record) => record is! TakeEnd).toList(),
        );
  }

  final logs = <String, String>{};
  final edits = <String, String>{};

  /// Holds what was read, or keeps what is written, until it completes.
  Completer<void>? reading;
  Completer<void>? writing;

  /// Why nothing can be written, or null.
  String? failure;

  /// Holds the last of a performance until it completes.
  Completer<void>? closing;

  /// Why a performance cannot be saved, or null.
  String? closingFailure;

  @override
  Future<List<TakeEntry>> list() async => [
    for (final MapEntry(key: id, value: log) in logs.entries)
      if (readTakeLog(utf8.encode(log)).take case final take?)
        TakeEntry(
          id: id,
          started: take.manifest.started,
          length: take.length,
          visits: take.visits.length,
          isWhole: take.isClosed,
          isRecording: recording,
        ),
  ];

  @override
  TakeSink begin(TakeManifest manifest) {
    logs[manifest.id] = encodeTakeHeader(manifest);
    return _Sink((records) async {
      await closing?.future;
      if (closingFailure case final failure?) throw TakeStoreException(failure);
      logs[manifest.id] = logs[manifest.id]! + encodeTakeBatch(records);
    });
  }

  @override
  Future<StoredTake> open(String id) async {
    final (:take, :problems) = readTakeLog(utf8.encode(logs[id]!));
    final stored = StoredTake(
      take: take!,
      problems: problems,
      branch: switch (edits[id]) {
        null => TakeBranch.of(take),
        final text => TakeBranch.decode(text, take),
      },
    );
    await reading?.future;
    return stored;
  }

  @override
  Future<void> saveEdits(TakeBranch branch, {required int over}) async {
    await writing?.future;
    if (failure case final failure?) throw TakeStoreException(failure);
    final take = readTakeLog(utf8.encode(logs[branch.take]!)).take!;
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

/// Takes with sounds of their own beside them.
class _PinnedStore extends _Store {
  @override
  Future<StoredTake> open(String id) async {
    final stored = await super.open(id);
    return StoredTake(
      take: stored.take,
      branch: stored.branch,
      audioFolders: const AudioFolders(talk: "pinned", library: "pinned"),
    );
  }
}

/// Loads every sound until the test says it is there.
class _SlowAudio extends SilentStudioAudio {
  final loads = <Completer<List<StudioSound>>>[];

  @override
  Future<List<StudioSound>> play(List<ClipMix> plays) {
    final load = Completer<List<StudioSound>>();
    loads.add(load);
    return load.future;
  }
}

class _PinningAudio extends SilentStudioAudio implements TakeAudioOutput {
  final opened = <_PinnedAudio>[];

  @override
  StudioAudio forFolders(AudioFolders folders) {
    final audio = _PinnedAudio();
    opened.add(audio);
    return audio;
  }
}

class _PinnedAudio extends SilentStudioAudio {
  bool disposed = false;

  @override
  Future<void> dispose() async => disposed = true;
}

class _Sink implements TakeSink {
  _Sink(this.write);

  final Future<void> Function(List<TakeRecord> records) write;
  final _records = <TakeRecord>[];

  @override
  void add(TakeRecord record) => _records.add(record);

  @override
  Future<void> close() => write(_records);

  @override
  void abandon() {}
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
  StudioFileBroken? get broken => null;

  @override
  Future<void> close() => _events.close();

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
    StoredPicture? picture,
  }) async {
    view
      ..physicalSize = const Size(1440, 900)
      ..devicePixelRatio = 1;
    addTearDown(view.reset);
    await pumpWidget(
      TalkApp(
        deck: deck,
        picture: picture,
        themeMemory: ThemeModeMemory.none,
        studio: TalkStudio(
          ValueNotifier(StudioLayer.none),
          library: ValueNotifier(library),
          openSession: () => StudioSession(
            talkId: "studio_test",
            workspacePath: "/studio_test",
            file: _File(),
            audio: const SilentStudioAudio(),
            recorder: const SilentRecorder(),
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

  testWidgets("a performance that is recorded opens without a picture", (
    tester,
  ) async {
    FirstPicture? shown() =>
        FirstPicture.maybeOf(tester.element(find.byType(Presentation).first));
    final deck = Deck(title: _deck.title, slides: _deck.slides);
    final picture = BundledPicture("studio_test", "app");
    await tester.openStudio(_Store(), deck: deck, picture: picture);
    await tester.hit(LogicalKeyboardKey.keyS, 300.ms);
    expect(shown(), picture, reason: "An audience sees it");
    await tester.hit(LogicalKeyboardKey.keyS);
    await tester.tapOn("studio_takes");
    await tester.tapOn("take_record");
    await tester.play(600.ms);
    expect(shown(), isNull, reason: "The film would not show it either");
    await tester.hit(LogicalKeyboardKey.keyS);
    await tester.pump(100.ms);
  });

  testWidgets("the sounds are as they were after a look at Performances", (
    tester,
  ) async {
    await tester.openStudio(_Store());
    final ofTalk = find.text("The sounds of this talk. Drop audio here");
    final search = find.byKey(const ValueKey("browser:search"));
    expect(ofTalk, findsOneWidget, reason: "Setup: it starts at the talk");
    await tester.tapOn("browser:tab:library");
    await tester.tapOn("studio_takes");
    expect(search, findsNothing, reason: "Setup: the sounds should be away");
    await tester.tapOn("studio_takes");
    expect(search, findsOneWidget, reason: "Setup: they should be back");
    expect(ofTalk, findsNothing, reason: "It should still be the library");

    await tester.enterText(search, "gust");
    await tester.pump();
    await tester.tapOn("studio_takes");
    await tester.tapOn("studio_takes");
    expect(
      find.descendant(of: search, matching: find.text("gust")),
      findsOneWidget,
      reason: "The search should still be there",
    );
  });

  testWidgets("Studio explains an interrupted recording once", (tester) async {
    final store = _Store();
    await tester.perform(store);
    final takes = tester.takes;
    final take = takes.opened!.take;
    store.interrupt(take);
    await takes.open(take.id);
    expect(takes.warnings, [
      "The recording stopped unexpectedly and ends at the last save.",
    ], reason: "The last save needs just one explanation");
  });

  testWidgets("Studio notices when another recorder dies without a click", (
    tester,
  ) async {
    final store = _Store();
    await tester.perform(store);
    final takes = tester.takes;
    final take = takes.opened!.take;
    await takes.close();
    store
      ..interrupt(take)
      ..recording = true;
    await takes.refresh();
    await tester.pump();
    expect(
      find.textContaining("being recorded"),
      findsOneWidget,
      reason: "The other Studio holds the lock",
    );
    store.recording = false;
    await tester.pump(5.seconds);
    await tester.pump();
    expect(
      find.textContaining("not whole"),
      findsOneWidget,
      reason: "The writer left the recording incomplete",
    );
  });

  testWidgets("an outcome that is still being changed keeps Studio open", (
    tester,
  ) async {
    final store = _Store();
    await tester.perform(store);
    final studio = tester
        .widget<StudioScreen>(find.byType(StudioScreen))
        .controller;
    final award = tester.takes.resolved.outcomes.first;
    final amount = find.descendant(
      of: find.byWidgetPredicate(
        (widget) => widget is KnobControl && widget.edit.label == "Points",
      ),
      matching: find.byType(TextField),
    );
    await tester.tapOn("take_outcome:${award.id}");
    for (final (typed, how) in [
      ("0", "Fix the marked fields or choose Cancel to discard them."),
      ("6", "Choose Apply to keep them or Cancel to discard them."),
    ]) {
      final asks = find.textContaining(
        "This outcome has unsaved changes. $how",
      );
      await tester.tapOn("take_edit_outcome");
      await tester.enterText(amount, typed);
      await tester.pump();
      expect(
        await studio.settle(),
        isFalse,
        reason: "$typed is neither applied nor canceled",
      );
      await tester.pumpAndSettle();
      expect(asks, findsWidgets, reason: "It should say what it waits for");
      expect(amount, findsOneWidget, reason: "The window should still be open");
      await tester.tapOn("outcome_cancel");
      expect(asks, findsNothing, reason: "It was answered");
      expect(await studio.settle(), isTrue, reason: "It was given up");
    }
    await tester.tapOn("take_edit_outcome");
    expect(await studio.settle(), isTrue, reason: "Nothing was changed in it");
    await tester.pumpAndSettle();
    expect(amount, findsNothing, reason: "The window goes away with it");
    expect(store.edits, isEmpty, reason: "Nothing was applied");
  });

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
    final amount = find.descendant(
      of: find.byWidgetPredicate(
        (widget) => widget is KnobControl && widget.edit.label == "Points",
      ),
      matching: find.byType(TextField),
    );
    await tester.enterText(amount, "0");
    await tester.pump();
    expect(
      find.text("Enter 1 or more"),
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
    final studio = tester
        .widget<StudioScreen>(find.byType(StudioScreen))
        .controller;
    expect(await studio.settle(), isFalse, reason: "It is not answered yet");
    await tester.pumpAndSettle();
    expect(
      find.text(
        "This outcome has unsaved changes. Fix the problem below or choose "
        "Cancel to discard them.",
      ),
      findsOneWidget,
      reason: "It cannot be applied, so Studio should not ask for that",
    );
  });

  testWidgets("a custom operation offers its fields and a panel of the talk", (
    tester,
  ) async {
    final store = _Store();
    final owner = Knob.choice("owner", "a", {"a": "Alpha", "b": "Beta"});
    final count = Knob.integer("count", 2, min: 1, max: 5);
    final deck = Deck(
      title: "Workshop",
      slides: _deck.slides,
      presenter: PresenterInterface(
        outcomeFields: {
          "give@1": [
            owner,
            StudioPanel(
              title: "Amount",
              knobs: [count],
              builder: (context, edit) => KnobButton(
                "Double",
                onPressed: () => edit.set(
                  edit.value.having(count, edit.of(count).value * 2),
                ),
              ),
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
    await tester.tap(find.text("Beta").last);
    await tester.pumpAndSettle();
    await tester.tap(find.text("Double"));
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

  group("quitting after a performance", () {
    Future<AppExitResponse?> Function() quitting(WidgetTester tester) {
      AppExitResponse? response;
      unawaited(
        tester.binding.handleRequestAppExit().then((said) => response = said),
      );
      return () async {
        await tester.pump(500.ms);
        return response;
      };
    }

    testWidgets("waits until it is saved", (tester) async {
      final store = _Store()..closing = Completer();
      await tester.perform(store);
      final answer = quitting(tester);
      expect(
        await answer(),
        isNull,
        reason: "its last events are not on disk yet",
      );
      expect(
        find.text("Saving before closing"),
        findsOneWidget,
        reason: "the presenter should see why the window stays",
      );
      store.closing!.complete();
      expect(
        await answer(),
        AppExitResponse.exit,
        reason: "nothing is left to save",
      );
      expect(
        readTakeLog(utf8.encode(store.logs.values.single)).take!.isClosed,
        isTrue,
        reason: "the whole performance should be kept",
      );
    });

    testWidgets("stays while it cannot be saved, and saves it once it can", (
      tester,
    ) async {
      final store = _Store()..closingFailure = "The disk is full";
      await tester.perform(store);
      expect(
        find.textContaining("The disk is full"),
        findsOneWidget,
        reason: "the presenter should read why it is not saved",
      );
      expect(
        await quitting(tester)(),
        AppExitResponse.cancel,
        reason: "quitting would lose the performance",
      );
      store.closingFailure = null;
      await tester.tapOn("take_save_performance");
      expect(
        readTakeLog(utf8.encode(store.logs.values.single)).take!.isClosed,
        isTrue,
        reason: "a second try should save all of it",
      );
      expect(
        await quitting(tester)(),
        AppExitResponse.exit,
        reason: "nothing is left to save",
      );
    });

    testWidgets("goes on without it when the presenter lets go of it", (
      tester,
    ) async {
      final store = _Store()..closingFailure = "The disk is full";
      await tester.perform(store);
      await tester.tapOn("take_leave_performance");
      expect(
        find.textContaining("The disk is full"),
        findsNothing,
        reason: "the presenter decided",
      );
      expect(
        await quitting(tester)(),
        AppExitResponse.exit,
        reason: "nothing waits any more",
      );
    });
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
    while (takes.resolved.conflicts.isNotEmpty) {
      await tester.tap(
        find.text(takes.resolved.conflicts.first.resolutions.first.label).first,
      );
      await tester.pump(100.ms);
    }
    expect(
      find.text(conflict.message),
      findsNothing,
      reason: "a settled conflict should be gone",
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

  group("edits of someone else", () {
    testWidgets("are shown and mine are offered on top of them", (
      tester,
    ) async {
      final store = _Store();
      await tester.perform(store);
      final takes = tester.takes;
      final detour = takes.resolved.segments[2].visit.id;
      store.edits[takes.opened!.take.id] = takes.branch.adding([
        CutVisit(detour),
      ]).encode();
      final writing = store.writing = Completer<void>();
      takes
        ..edit([TrimTake(Duration.zero, 2.seconds)])
        ..edit([
          RetimeVisit(takes.resolved.segments.first.visit.id, 1.seconds),
        ]);
      writing.complete();
      store.writing = null;
      await tester.pump();
      await tester.pump();
      expect(
        (takes.lost?.overwrites, takes.resolved.segments.length),
        (false, 4),
        reason: "the edits saved in between should show",
      );
      expect(
        find.text("Add mine to theirs"),
        findsOneWidget,
        reason: "both decided about something else, so both can hold",
      );
      await tester.tapOn("take_repeat");
      expect(takes.branch.edits.map((edit) => edit.runtimeType), [
        CutVisit,
        TrimTake,
        RetimeVisit,
      ], reason: "every edit of mine should come on top of theirs");
    });

    testWidgets("wait for the choice before anything else is edited", (
      tester,
    ) async {
      final store = _Store();
      await tester.perform(store);
      final takes = tester.takes;
      final [first, second, ...] = takes.resolved.segments;
      await store.saveEdits(
        takes.branch.adding([CutVisit(second.visit.id)]),
        over: takes.branch.revision,
      );
      takes.edit([TrimTake(1.seconds, takes.opened!.take.length)]);
      await tester.pump();
      await tester.pump();
      expect(takes.lost, isNotNull, reason: "both windows edited it");

      takes.retime(first.visit.id, 9.seconds);
      await tester.pump();
      await tester.tapOn("take_repeat");
      await tester.pump();

      expect(
        [for (final edit in takes.branch.edits) edit.runtimeType],
        [CutVisit, TrimTake],
        reason: "the edit it promises to add should be there",
      );
      expect(
        (takes.lost, takes.isSaved),
        (null, true),
        reason: "nothing is left to choose, and all of it is on disk",
      );
    });

    testWidgets("are not undone by an undo of mine", (tester) async {
      final store = _Store();
      await tester.perform(store);
      final takes = tester.takes;
      final id = takes.resolved.segments.first.visit.id;
      takes.retime(id, 9.seconds);
      await tester.pump();
      takes.retime(id, 10.seconds);
      await tester.pump();
      await store.saveEdits(
        takes.branch.adding([RetimeVisit(id, 12.seconds)]),
        over: takes.branch.revision,
      );
      takes.undo();
      await tester.pump();
      await tester.pump();
      expect(
        (takes.lost?.overwrites, takes.lost?.replay),
        (true, null),
        reason: "the step to undo is not the last one any more",
      );
      for (final line in ["Yours", "Theirs", "one/ask lasts 00:12.000"]) {
        expect(
          find.text(line),
          findsOneWidget,
          reason: "the editor should see what each of them did",
        );
      }
      takes.repeatLostEdit();
      await tester.tapOn("take_discard");
      expect(
        (takes.lost, takes.resolved.segments.first.end),
        (null, 12.seconds),
        reason: "the newer length should stay",
      );
    });
  });

  testWidgets("an edit made while its take is read again is kept", (
    tester,
  ) async {
    final store = _Store();
    await tester.perform(store);
    final takes = tester.takes;
    final id = takes.opened!.take.id;
    final reading = store.reading = Completer<void>();
    final writing = store.writing = Completer<void>();
    final opening = takes.open(id);
    await tester.pump();
    takes.retime(takes.resolved.segments.first.visit.id, 9.seconds);
    reading.complete();
    await opening;
    writing.complete();
    await tester.pump();
    expect(
      (await store.open(id)).branch.revision,
      1,
      reason: "a stale read should not write the version before the edit back",
    );
    expect(
      takes.resolved.segments.first.end,
      9.seconds,
      reason: "the edit should still show",
    );
  });

  group("edits that cannot be saved", () {
    Future<(_Store, StudioTakes)> failing(WidgetTester tester) async {
      final store = _Store();
      await tester.perform(store);
      final takes = tester.takes;
      store.failure = "The disk is full";
      takes.retime(takes.resolved.segments.first.visit.id, 9.seconds);
      await tester.pump();
      return (store, takes);
    }

    testWidgets("keep their take open until they are saved", (tester) async {
      final (store, takes) = await failing(tester);
      await takes.close();
      await tester.pump();
      expect(
        (takes.isSaved, takes.opened == null),
        (false, false),
        reason: "closing would lose the edit",
      );
      expect(
        find.textContaining("The disk is full"),
        findsOneWidget,
        reason: "the editor should see why",
      );
      store.failure = null;
      await tester.tapOn("take_save_again");
      expect(
        (takes.isSaved, takes.saveProblem),
        (true, null),
        reason: "the edit should be on disk now",
      );
      await takes.close();
      expect(takes.opened, isNull, reason: "nothing keeps it open any more");
    });

    testWidgets("can be let go of", (tester) async {
      final (_, takes) = await failing(tester);
      await tester.tapOn("take_discard");
      expect(
        (takes.isSaved, takes.branch.steps.length),
        (true, 0),
        reason: "the take should be as it is on disk",
      );
    });

    testWidgets("keep the studio and the app open", (tester) async {
      final (store, takes) = await failing(tester);
      await tester.tapOn("studio_takes");
      await tester.hit(LogicalKeyboardKey.keyS);
      expect(
        find.byKey(const ValueKey("take_save_again")),
        findsOneWidget,
        reason: "the studio should stay and show what needs a decision",
      );
      expect(
        await tester.binding.handleRequestAppExit(),
        AppExitResponse.cancel,
        reason: "quitting would lose the edit as well",
      );
      store.failure = null;
      takes.retrySave();
      await tester.pump();
      await tester.hit(LogicalKeyboardKey.keyS);
      expect(
        find.byType(StudioScreen),
        findsNothing,
        reason: "a saved take should let the presenter leave",
      );
    });
  });

  testWidgets("a second play waits for its own sound", (tester) async {
    await tester.perform(_Store());
    final open = tester.takes;
    final audio = _SlowAudio();
    final takes = StudioTakes(
      deck: _deck,
      store: open.store,
      audio: audio,
      timeline: open.timeline,
      library: open.library,
    );
    await takes.open(open.opened!.take.id);
    takes
      ..togglePlay()
      ..togglePlay()
      ..togglePlay();
    audio.loads.first.complete([]);
    await tester.pump();
    expect(
      takes.preparing,
      isTrue,
      reason: "only the first, stopped sound was loaded",
    );
    audio.loads.last.complete([]);
    await tester.pump();
    expect(
      (takes.playing, takes.preparing),
      (true, false),
      reason: "its own sound lets the playhead go",
    );
    takes
      ..togglePlay()
      ..togglePlay();
    audio.loads.last.completeError(StateError("Too many sounds overlap."));
    await tester.pump();
    expect(
      (takes.playing, takes.preparing),
      (false, false),
      reason: "a mix that cannot play should stop",
    );
    expect(
      takes.message,
      startsWith("Too many sounds overlap."),
      reason: "the editor should know why it stopped",
    );
    await takes.end();
  });

  testWidgets("closing a take lets go of its sounds", (tester) async {
    final store = _PinnedStore();
    await tester.perform(store);
    final open = tester.takes;
    final audio = _PinningAudio();
    final takes = StudioTakes(
      deck: _deck,
      store: store,
      audio: audio,
      timeline: open.timeline,
      library: open.library,
    );
    await takes.open(open.opened!.take.id);
    expect(audio.opened.single.disposed, isFalse, reason: "the take is open");
    await takes.close();
    expect(
      audio.opened.single.disposed,
      isTrue,
      reason: "the list of performances plays nothing",
    );
    await takes.end();
  });

  testWidgets("a result that is left out is not selected any more", (
    tester,
  ) async {
    await tester.perform(_Store());
    final takes = tester.takes;
    final award = takes.resolved.outcomes.first.id;
    takes
      ..select(outcome: award)
      ..removeSelected();
    await tester.pump();
    final revision = takes.branch.revision;
    takes.moveSelectedOutcome();
    expect(
      (takes.selectedOutcome, takes.branch.revision),
      (null, revision),
      reason: "moving what is not there should add no step",
    );
    expect(
      find.byKey(const ValueKey("take_move_outcome")),
      findsNothing,
      reason: "there is nothing to move",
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
