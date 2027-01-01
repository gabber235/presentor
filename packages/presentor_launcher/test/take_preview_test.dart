import "dart:async";
import "dart:convert";
import "dart:io";
import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:path/path.dart" as p;
import "package:presentor/presentor.dart";
import "package:presentor/takes.dart";
import "package:presentor_launcher/src/studio/studio_export_types.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio/take_controller.dart";
import "package:presentor_launcher/src/studio/take_picture.dart";
import "package:presentor_launcher/src/studio/take_preview.dart";
import "package:presentor_launcher/src/studio/take_preview_io.dart";
import "package:presentor_launcher/src/studio/take_store.dart";

final _pixel = base64Decode(
  "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==",
);

class _Slide extends Slide {
  const _Slide();

  @override
  String get id => "one";

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const Text("the slide of today"),
      Text(SecretMode.hiddenOf(context) ? "locked" : "the answer"),
    ],
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("show", (ref) => [wait(1.seconds)]);
  }
}

const _deck = Deck(
  title: "Launch",
  slides: [_Slide()],
  designSize: Size(1600, 900),
);

PerformanceTake _take({String stage = "one/show", bool ends = true}) =>
    PerformanceTake(
      TakeManifest(
        id: "take1",
        title: "Launch",
        talk: "launch",
        started: DateTime.utc(2026),
        slides: const ["one"],
        played: Overrides.none,
        studio: StudioLayer.none,
        initial: const {"audio": 1},
      ),
      [
        TakeVisit(
          order: 1,
          at: Duration.zero,
          id: "v1",
          key: stage,
          slide: 0,
          stage: 0,
          within: Duration.zero,
          entry: VisitEntry.start,
        ),
        if (ends) TakeEnd(order: 2, at: 25.seconds),
      ],
    );

/// Holds one take, whose edits are saved once [gate] lets them.
class _Store implements TakeStore {
  _Store(this.stored);

  final StoredTake stored;
  Completer<void>? gate;

  @override
  Future<List<TakeEntry>> list() async => const [];

  @override
  Future<StoredTake> open(String id) async => stored;

  @override
  Future<void> saveEdits(TakeBranch branch, {required int over}) async =>
      gate?.future;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Job implements TakePreviewJob {
  _Job(this.request);

  final TakePreviewRequest request;
  final _status = StreamController<String>.broadcast();
  final _done = Completer<List<ImageProvider>>();
  bool cancelled = false;

  void finish() => _done.complete([
    for (var index = 0; index < request.count; index++)
      MemoryImage(Uint8List.fromList(_pixel)),
  ]);

  void fail(String message) =>
      _done.completeError(TakePreviewException(message));

  @override
  Stream<String> get progress => _status.stream;

  @override
  Future<List<ImageProvider>> get pictures => _done.future;

  @override
  Future<void> cancel() async {
    cancelled = true;
    if (!_done.isCompleted) fail("Stopped");
  }
}

class _Renderer implements TakePreviewRenderer {
  final jobs = <_Job>[];
  int discarded = 0;
  bool closed = false;
  bool isFull = false;

  List<int> get windows => [for (final job in jobs) job.request.window];

  @override
  TakePreviewJob draw(TakePreviewRequest request) {
    if (isFull) throw const TakePreviewException("The disk is full");
    expectSync(
      jobs.every((job) => job._done.isCompleted),
      isTrue,
      reason: "two jobs should never use the archive at once",
    );
    return (jobs..add(_Job(request))).last;
  }

  @override
  Future<void> discard(List<ImageProvider> pictures) async => discarded++;

  @override
  Future<void> close() async => closed = true;
}

class _Audio extends SilentStudioAudio {
  final calls = <String>[];

  @override
  Future<List<StudioSound>> play(List<ClipMix> plays) async {
    calls.add("play");
    return const [];
  }

  @override
  Future<void> stop() async => calls.add("stop");
}

extension on WidgetTester {
  Future<void> settle() async {
    await pump(TakePreview.rest);
    await pump();
    await pump();
  }

  Future<(StudioTakes, _Renderer, _Audio, _Store)> openTake({
    bool changed = true,
    bool canDraw = true,
    PerformanceTake? take,
    Deck deck = _deck,
    ResolvedTake? Function(StudioTakes takes)? draft,
  }) async {
    final recorded = take ?? _take();
    final store = _Store(
      StoredTake(
        take: recorded,
        branch: TakeBranch.of(recorded),
        currentDefinition: !changed,
      ),
    );
    final renderer = _Renderer();
    final audio = _Audio();
    final timeline = StudioTimeline.filmed(deck);
    final takes = StudioTakes(
      deck: deck,
      store: store,
      audio: audio,
      timeline: () => timeline,
      library: () => SoundLibrary.none,
      previews: canDraw ? (_) => renderer : null,
    );
    addTearDown(() => unawaited(takes.end()));
    await takes.open("take1");
    takes.preview?.drawIn(Brightness.light);
    await pumpWidget(
      MaterialApp(
        home: SecretMode(
          hidden: false,
          child: ListenableBuilder(
            listenable: takes,
            builder: (_, _) => FittedBox(
              child: TakePicture(takes: takes, draft: draft?.call(takes)),
            ),
          ),
        ),
      ),
    );
    await settle();
    return (takes, renderer, audio, store);
  }
}

void main() {
  setUp(Playthrough.forgetShared);
  final picture = find.byKey(const ValueKey("take_pinned_picture"));
  final today = find.text("the slide of today");

  testWidgets("an unchanged talk plays its own slides with secrets locked", (
    tester,
  ) async {
    final (takes, renderer, _, _) = await tester.openTake(changed: false);
    expect(today, findsOneWidget, reason: "the slides are the recorded ones");
    expect(
      find.text("locked"),
      findsOneWidget,
      reason: "revealing secrets elsewhere should not unlock a take",
    );
    expect(renderer.jobs, isEmpty, reason: "nothing needs the archive");
    expect(takes.preview, isNull, reason: "nothing needs the archive");
  });

  testWidgets("a changed talk shows only what its archive drew", (
    tester,
  ) async {
    final (takes, renderer, _, _) = await tester.openTake(
      take: _take(stage: "one/gone"),
    );
    expect(today, findsNothing, reason: "changed slides must not stand in");
    expect(
      find.text("Drawing the recorded slides"),
      findsOneWidget,
      reason: "the editor should see why there is no picture yet",
    );
    final job = renderer.jobs.single;
    expect(
      (job.request.start, job.request.end, job.request.count),
      (Duration.zero, 10.seconds, 150),
      reason: "the stretch at the playhead is drawn first",
    );
    job.finish();
    await tester.settle();
    expect(
      picture,
      findsOneWidget,
      reason: "the archive has a stage that the talk of today lost",
    );
    takes.seek(24.seconds);
    await tester.settle();
    expect(
      (renderer.jobs.last.request.window, renderer.jobs.last.request.end),
      (2, 25.seconds),
      reason: "the last stretch ends with the take",
    );
    expect(picture, findsNothing, reason: "an old moment must not be shown");
  });

  testWidgets("without a renderer the changed slides are still not shown", (
    tester,
  ) async {
    await tester.openTake(canDraw: false);
    expect(today, findsNothing, reason: "the talk is not what was performed");
    expect(
      find.textContaining("cannot be drawn here"),
      findsOneWidget,
      reason: "the editor should know why",
    );
  });

  testWidgets("scrubbing draws only where the playhead rests", (tester) async {
    final (takes, renderer, _, _) = await tester.openTake();
    takes
      ..seek(12.seconds)
      ..seek(22.seconds)
      ..seek(14.seconds);
    await tester.settle();
    expect(renderer.windows, [
      0,
      1,
    ], reason: "a stretch that was passed should not be drawn");
    expect(
      renderer.jobs.first.cancelled,
      isTrue,
      reason: "the stretch that was left should stop",
    );
  });

  testWidgets("playing waits for pictures and draws the next ones ahead", (
    tester,
  ) async {
    final (takes, renderer, audio, _) = await tester.openTake();
    takes.togglePlay();
    expect(takes.preparing, isTrue, reason: "there is no picture yet");
    takes.advance(1.seconds);
    expect(takes.playhead, Duration.zero, reason: "time waits for pictures");
    expect(audio.calls, isNot(contains("play")), reason: "sound waits too");
    renderer.jobs.last.finish();
    await tester.settle();
    expect(audio.calls.last, "play", reason: "both start together");
    for (var step = 0; step < 5; step++) {
      takes.advance(100.ms);
      await tester.pump(100.ms);
    }
    expect(renderer.windows, [
      0,
      1,
    ], reason: "the next stretch is drawn while this one plays");
    takes.advance(10.seconds);
    expect(takes.preparing, isTrue, reason: "the next stretch is not there");
    expect(audio.calls.last, "stop", reason: "sound must not run ahead");
    renderer.jobs.last.finish();
    await tester.settle();
    expect(takes.preparing, isFalse, reason: "the pictures are there");
    expect(audio.calls.last, "play", reason: "the sound goes on with them");
    takes.togglePlay();
  });

  testWidgets("an edit drops the pictures and waits until it is saved", (
    tester,
  ) async {
    final (takes, renderer, _, store) = await tester.openTake();
    renderer.jobs.last.finish();
    await tester.settle();
    store.gate = Completer();
    takes.edit([TrimTake(Duration.zero, 5.seconds)]);
    await tester.settle();
    expect(picture, findsNothing, reason: "the pictures show the old edits");
    expect(renderer.discarded, 1, reason: "the old pictures are removed");
    expect(
      renderer.jobs,
      hasLength(1),
      reason: "the command reads the edits from disk, where they are not yet",
    );
    store.gate!.complete();
    await tester.settle();
    final request = renderer.jobs.last.request;
    expect(
      (request.revision, request.end),
      (1, 5.seconds),
      reason: "the saved edits are drawn",
    );
  });

  testWidgets("a draft is not passed off as drawn", (tester) async {
    final (_, renderer, _, _) = await tester.openTake(
      draft: (takes) => ResolvedTake(takes.opened!.take),
    );
    renderer.jobs.last.finish();
    await tester.settle();
    expect(
      find.textContaining("without this change"),
      findsOneWidget,
      reason: "archived code only draws saved edits",
    );
  });

  testWidgets("a failure is told and can be tried again", (tester) async {
    final (takes, renderer, _, _) = await tester.openTake();
    takes.togglePlay();
    renderer.jobs.last.fail("Flutter is gone");
    await tester.settle();
    expect(takes.playing, isFalse, reason: "it should not wait forever");
    expect(
      find.text("Flutter is gone"),
      findsOneWidget,
      reason: "the editor should see what went wrong",
    );
    expect(renderer.jobs, hasLength(1), reason: "it should not loop");
    await tester.tap(find.byKey(const ValueKey("take_preview_retry")));
    await tester.settle();
    expect(renderer.jobs, hasLength(2), reason: "it should try again");
  });

  testWidgets("a stretch that cannot start is told and can be tried again", (
    tester,
  ) async {
    final (takes, renderer, _, _) = await tester.openTake();
    renderer
      ..jobs.last.fail("Flutter is gone")
      ..isFull = true;
    await tester.settle();
    await tester.tap(find.byKey(const ValueKey("take_preview_retry")));
    await tester.settle();
    expect(
      find.text("The disk is full"),
      findsOneWidget,
      reason: "the editor should see why nothing is drawn",
    );
    renderer.isFull = false;
    await tester.tap(find.byKey(const ValueKey("take_preview_retry")));
    await tester.settle();
    expect(renderer.jobs, hasLength(2), reason: "it should try again");
    expect(
      find.text("The disk is full"),
      findsNothing,
      reason: "the old failure is over once it draws",
    );
    expect(takes.playing, isFalse, reason: "nobody asked it to play");
  });

  testWidgets("a broken off recording says so and draws nothing", (
    tester,
  ) async {
    final (_, renderer, _, _) = await tester.openTake(take: _take(ends: false));
    expect(renderer.jobs, isEmpty, reason: "the film command refuses it");
    expect(
      find.textContaining("incomplete or damaged"),
      findsOneWidget,
      reason: "the editor should know why",
    );
  });

  testWidgets("a film export has the archive to itself", (tester) async {
    final (takes, renderer, _, _) = await tester.openTake();
    await takes.preview!.pause();
    expect(renderer.jobs.last.cancelled, isTrue, reason: "drawing stops");
    takes.seek(12.seconds);
    await tester.settle();
    expect(renderer.jobs, hasLength(1), reason: "nothing starts meanwhile");
    takes.preview!.resume();
    await tester.settle();
    expect(renderer.windows, [0, 1], reason: "it goes on at the playhead");
  });

  testWidgets("only a few stretches are kept, and none once closed", (
    tester,
  ) async {
    final renderer = _Renderer();
    final preview = TakePreview(renderer)
      ..drawIn(Brightness.dark)
      ..follow(revision: 0, length: 200.seconds);
    for (var window = 0; window < TakePreview.kept + 2; window++) {
      preview.want(TakePreview.window * window);
      await tester.settle();
      renderer.jobs.last.finish();
      await tester.settle();
    }
    expect(renderer.discarded, 2, reason: "the oldest pictures are removed");
    expect(
      (preview.readyAt(Duration.zero), preview.readyAt(75.seconds)),
      (false, true),
      reason: "the stretches shown last are kept",
    );
    await preview.close();
    expect(renderer.closed, isTrue, reason: "no picture may stay behind");
  });

  group("the archive renderer", () {
    late Directory take;
    late _Runner runner;
    late ArchivedTakeRenderer renderer;
    const request = TakePreviewRequest(
      window: 1,
      start: Duration(seconds: 10),
      end: Duration(milliseconds: 10200),
      revision: 4,
      brightness: Brightness.dark,
    );
    setUp(() {
      take = Directory.systemTemp.createTempSync("take_preview");
      runner = _Runner();
      renderer = ArchivedTakeRenderer(
        runner: runner,
        take: take.path,
        talkId: "launch",
        workspacePath: "/talks",
      );
    });
    tearDown(() => take.deleteSync(recursive: true));

    test("films a silent stretch of the saved edits beside the take", () async {
      final job = renderer.draw(request);
      final asked = runner.request;
      expect(
        asked.cliArguments,
        containsAllInOrder([
          ...["--take", take.path, "--take-revision", "4"],
          ...["--theme", "dark", "--fps", "15", "--audio", "none"],
          ...["--range", "10000.0ms..10200.0ms", "--frames", asked.frames],
        ]),
        reason: "the command should draw exactly the stretch asked for",
      );
      expect(
        p.isWithin(take.path, asked.outputPath),
        isTrue,
        reason: "pictures of a private take stay with it",
      );
      runner.succeed(pictures: 3);
      expect(
        await job.pictures,
        hasLength(3),
        reason: "each frame has its picture",
      );
      expect(
        File(asked.outputPath).existsSync(),
        isFalse,
        reason: "only the pictures are needed",
      );
      await renderer.close();
      expect(
        Directory(p.join(take.path, "preview")).existsSync(),
        isFalse,
        reason: "closing a take leaves no pictures of it",
      );
    });

    test("says why its folder cannot be made, and works once it can", () async {
      final preview = File(p.join(take.path, "preview"))..createSync();
      expect(
        () => renderer.draw(request),
        throwsA(
          isA<TakePreviewException>().having(
            (error) => error.message,
            "message",
            startsWith("The pictures cannot be kept: "),
          ),
        ),
        reason: "a folder that cannot be written to is no crash",
      );
      preview.deleteSync();
      final job = renderer.draw(request);
      runner.succeed(pictures: 3);
      expect(
        await job.pictures,
        hasLength(3),
        reason: "trying again should draw once there is room",
      );
    });

    test("refuses a stretch with missing pictures", () async {
      final job = renderer.draw(request);
      runner.succeed(pictures: 2);
      await expectLater(
        job.pictures,
        throwsA(isA<TakePreviewException>()),
        reason: "a gap would show the wrong moment",
      );
    });

    test("stops the command and removes what it wrote", () async {
      final job = renderer.draw(request);
      await job.cancel();
      expect(runner.cancelled, isTrue, reason: "the command should stop");
      expect(
        Directory(runner.request.frames!).existsSync(),
        isFalse,
        reason: "half a stretch is of no use",
      );
    });
  });
}

class _Runner implements StudioExportRunner, StudioExportJob {
  late StudioExportRequest request;
  final _events = StreamController<StudioExportEvent>();
  bool cancelled = false;

  void succeed({required int pictures}) {
    File(request.outputPath).writeAsStringSync("film");
    for (var number = 1; number <= pictures; number++) {
      File(
        p.join(request.frames!, "f0000$number.jpg"),
      ).writeAsBytesSync(_pixel);
    }
    _events.add(
      StudioExportSucceeded(
        outputPath: request.outputPath,
        fps: request.fps,
        theme: request.theme,
      ),
    );
    unawaited(_events.close());
  }

  @override
  StudioExportJob start(StudioExportRequest request) {
    this.request = request;
    return this;
  }

  @override
  Stream<StudioExportEvent> get events => _events.stream;

  @override
  Future<void> cancel() async {
    cancelled = true;
    _events.add(const StudioExportCancelled());
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
