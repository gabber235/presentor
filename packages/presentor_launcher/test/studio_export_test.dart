import "dart:async";
import "dart:io";

import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/takes.dart";
import "package:presentor_cli/presentor_cli.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_export.dart";
import "package:presentor_launcher/src/studio/studio_export_none.dart" as web;
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio/take_store_io.dart";
import "package:presentor_launcher/src/studio_live_io.dart";
import "package:presentor_studio/presentor_studio.dart";

import "studio_fakes.dart";

final _height = Signal.constant(0.0, debugLabel: "export_height");

class _SampleSlide extends Slide {
  const _SampleSlide();

  @override
  String get id => "Sample";

  @override
  Widget build(BuildContext context) => const Center(child: Text("sample"));

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("intro", (ref) sync* {
      yield ref.beat("fade", 800.ms, (time) => _height(1.0, time));
    });
  }
}

const _sampleDeck = Deck(
  title: "Sample talk",
  slides: [_SampleSlide()],
  designSize: Size(1920, 1080),
);

class _ControlledJob implements StudioExportJob {
  _ControlledJob({this.cancelGate});

  final Completer<void>? cancelGate;
  final controller = StreamController<StudioExportEvent>.broadcast();
  bool cancelled = false;

  @override
  Stream<StudioExportEvent> get events => controller.stream;

  @override
  Future<void> cancel() async {
    cancelled = true;
    if (cancelGate case final gate?) await gate.future;
    if (!controller.isClosed) {
      controller.add(const StudioExportCancelled());
      await controller.close();
    }
  }
}

class _FakeRunner implements StudioExportRunner {
  _FakeRunner({Set<String>? existingFiles, this.pickedPath, this.cancelGate})
    : existingFiles = existingFiles ?? <String>{};

  @override
  bool get supported => true;

  @override
  String? get unsupportedReason => null;

  final Set<String> existingFiles;
  final String? pickedPath;
  final Completer<void>? cancelGate;
  final started = <StudioExportRequest>[];
  final revealed = <String>[];
  bool cannotOpen = false;
  final jobs = <_ControlledJob>[];

  @override
  Future<String?> pickOutputPath({required String currentPath}) async =>
      pickedPath;

  @override
  String defaultOutputPath({
    required String talkId,
    required String workspacePath,
    StudioExportFormat format = StudioExportFormat.mp4,
  }) => "$workspacePath/exports/$talkId${format.extension}";

  @override
  String resolveOutputPath(String rawPath, {required String workspacePath}) {
    final trimmed = rawPath.trim();
    if (trimmed.isEmpty) return "";
    if (trimmed.startsWith("/")) return trimmed;
    return "$workspacePath/$trimmed";
  }

  @override
  String displayPath(String path) => path;

  @override
  bool fileExists(String path) => existingFiles.contains(path);

  @override
  bool isDirectory(String path) => false;

  @override
  StudioExportJob start(StudioExportRequest request) {
    started.add(request);
    final job = _ControlledJob(cancelGate: cancelGate);
    jobs.add(job);
    return job;
  }

  @override
  Future<void> revealInFileManager(String path) async {
    if (cannotOpen) throw const ProcessException("xdg-open", []);
    revealed.add(path);
  }

  @override
  String get revealActionLabel => "Show in Finder";
}

class _StudioFixture {
  _StudioFixture({bool includeWorkspace = true})
    : root = Directory.systemTemp.createTempSync("studio_export_test") {
    final talkDir = Directory("${root.path}/talks/sample_talk")
      ..createSync(recursive: true);
    final db = "${talkDir.path}/studio.db";
    StudioStore.create(db).close();
    files = StudioFiles({"sample_talk": db}, background: false, every: null);
    heldFile = HeldStudioFile(files.writerOf("sample_talk"));
    controller = StudioController(
      deck: _sampleDeck,
      session: StudioSession(
        file: heldFile,
        takes: FileTakeStore("${root.path}/local takes"),
        audio: const SilentStudioAudio(),
        recorder: const SilentRecorder(),
        talkId: includeWorkspace ? "sample_talk" : null,
        workspacePath: includeWorkspace ? root.path : null,
      ),
    );
  }

  final Directory root;
  late final StudioFiles files;
  late final HeldStudioFile heldFile;
  late final StudioController controller;

  String get workspacePath => root.path;

  /// Has the file hold the first of [holds] for the only stage of the talk,
  /// with all of them open to choose.
  void leaveHolds(List<Duration> holds) {
    final store = StudioStore.open("${root.path}/talks/sample_talk/studio.db");
    final hold = StudioSetting.hold.on("Sample/intro");
    StudioConflict among(List<Object?> versions) => StudioConflict.between(
      versions,
      table: StudioTable.settings.name,
      key: ["Sample/intro", StudioSetting.hold.name],
      base: null,
      column: SettingField.value.columnName,
    );
    final versions = <Object?>[];
    for (final length in holds.reversed) {
      store.apply(StudioChange([RowEdit.cell(hold, length)]));
      versions.insert(0, among(const [null, null]).heldIn(store.rows));
    }
    final open = among(versions);
    store
      ..apply(
        StudioChange([RowEdit(StudioTable.conflicts, open.spot, open.toRow())]),
      )
      ..close();
    files.look();
  }

  Future<void> dispose() async {
    heldFile.release();
    await controller.end();
    files.dispose();
    if (root.existsSync()) root.deleteSync(recursive: true);
  }
}

Future<void> _openExportDialog(
  WidgetTester tester, {
  required StudioController studio,
  required StudioExportRunner runner,
  Brightness brightness = Brightness.light,
  bool take = false,
}) async {
  await tester.binding.setSurfaceSize(const Size(1280, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(brightness: brightness),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () => unawaited(
                showStudioExport(context, studio, runner: runner, take: take),
              ),
              child: const Text("Open Export"),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text("Open Export"));
  await tester.pumpAndSettle();
}

void main() {
  group("StudioExportDialog UI", () {
    late _StudioFixture fixture;

    setUp(() => fixture = _StudioFixture());
    tearDown(() => fixture.dispose());

    testWidgets("a film uses the version in use, not the one looked at", (
      tester,
    ) async {
      fixture.leaveHolds([2.seconds, 5.seconds]);
      await tester.pump();
      final studio = fixture.controller;
      final runner = _FakeRunner();
      void lookAtTheOther() =>
          studio.look(studio.versionsOf(studio.openConflict!).last);
      lookAtTheOther();
      expect(
        studio.timeline.length,
        5.seconds,
        reason: "the slide should play the version that is looked at",
      );

      await _openExportDialog(tester, studio: studio, runner: runner);
      expect(
        find.textContaining("00:02.000 · 120 frames"),
        findsOne,
        reason: "the window should show the film that is made",
      );

      lookAtTheOther();
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey("export_start")));
      await tester.pump(100.ms);
      expect(
        [runner.started.length, studio.lookedAt, studio.timeline.length],
        [1, null, 2.seconds],
        reason: "an open choice should not hold up a film",
      );
      final db = "${fixture.workspacePath}/talks/sample_talk/studio.db";
      expect(
        StudioStore.read(
          db,
          (store) => (
            store.layer.settings.valueOf<Duration>(
              StudioSetting.hold,
              "Sample/intro",
            ),
            store.conflicts.length,
          ),
        ),
        (2.seconds, 1),
        reason: "the film reads the file, which nothing was chosen in",
      );
      await tester.runAsync(runner.jobs.single.cancel);
      await tester.pumpAndSettle();
    });

    testWidgets(
      "a film opens the saved revision and ignores the autoplay selection",
      (tester) async {
        final studio = fixture.controller..selectRange(Duration.zero, 1.frames);
        final takes = studio.takes!;
        final runner = _FakeRunner();
        fixture.leaveHolds([2.seconds, 5.seconds]);
        await tester.runAsync(() async {
          final store = takes.store;
          final sink =
              store.begin(
                  TakeManifest(
                    id: "take1",
                    talk: "sample_talk",
                    title: "Test",
                    started: DateTime.utc(2026),
                    slides: const ["Sample"],
                    played: Overrides.none,
                    studio: StudioLayer.none,
                  ),
                )
                ..add(
                  const TakeVisit(
                    order: 1,
                    at: Duration.zero,
                    id: "v1",
                    key: "Sample/intro",
                    slide: 0,
                    stage: 0,
                    within: Duration.zero,
                    entry: VisitEntry.start,
                  ),
                )
                ..add(TakeEnd(order: 2, at: 2.seconds));
          await sink.close();
          final branch = (await store.open("take1")).branch;
          await store.saveEdits(
            branch.adding([TrimTake(250.ms, 750.ms)]),
            over: 0,
          );
          await takes.open("take1");
        });
        tester.view
          ..physicalSize = const Size(1280, 900)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        takes.togglePlay();
        await _openExportDialog(
          tester,
          studio: studio,
          runner: runner,
          take: true,
        );
        expect(
          takes.playing,
          isFalse,
          reason: "A film dialog pauses the performance",
        );
        expect(
          find.byKey(const ValueKey("export_choices")),
          findsNothing,
          reason: "A recording plays with the settings it was made with",
        );
        expect(
          find.byType(TakeSlide),
          findsOneWidget,
          reason: "The poster shows the replay",
        );
        expect(
          find.textContaining("00:00.500 · 30 frames"),
          findsOneWidget,
          reason: "The summary counts frames after trimming",
        );
        expect(
          find.byKey(const ValueKey("export_range_selection")),
          findsNothing,
          reason: "An autoplay selection has no meaning in a take",
        );
        expect(
          find.text("Export private film"),
          findsNothing,
          reason: "A new export must start locked",
        );
        await tester.tap(find.byKey(const ValueKey("export_private")));
        await tester.pump();
        expect(
          find.text("Export private film"),
          findsOneWidget,
          reason: "The final action should explicitly confirm a private copy",
        );
        await tester.tap(find.byKey(const ValueKey("export_start")));
        await tester.pump();
        final request = runner.started.single.copyWith(
          outputPath: "temporary.mp4",
        );
        final parsed = DeckRequest.parse(request.cliArguments.skip(1).toList());
        expect(
          parsed.reveal,
          isTrue,
          reason: "Consent should follow this revision into the temporary film",
        );
        expect(
          parsed.take,
          "${fixture.root.path}/local takes/take1",
          reason:
              "The temporary output request still names the chosen recording",
        );
        expect(
          parsed.takeRevision,
          1,
          reason: "The renderer must reject any intervening edit",
        );
        expect(
          parsed.range,
          isNull,
          reason: "The whole edited performance should be exported",
        );
        await runner.jobs.single.cancel();
        await tester.pumpAndSettle();
      },
    );

    testWidgets("exporting a solo is an explicit choice", (tester) async {
      final studio = fixture.controller
        ..toggleMonitor(StudioAudioLane.sounds, solo: true);
      final runner = _FakeRunner();
      await _openExportDialog(tester, studio: studio, runner: runner);
      final all = find.byKey(const ValueKey("export_all_tracks"));
      expect(
        all,
        findsOneWidget,
        reason: "The full mix should stay available after solo",
      );
      await tester.tap(find.byKey(const ValueKey("export_preview_tracks")));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey("export_start")));
      await tester.pump();
      expect(runner.started.single.audioLanes, {
        StudioAudioLane.sounds,
      }, reason: "Preview uses the actual monitor mix for this export");
      await runner.jobs.single.cancel();
      await tester.pumpAndSettle();
    });

    testWidgets("export duration reflects the actual output frame rate", (
      tester,
    ) async {
      final studio = fixture.controller..selectRange(Duration.zero, 1.frames);
      await _openExportDialog(tester, studio: studio, runner: _FakeRunner());
      await tester.tap(find.byKey(const ValueKey("export_range_selection")));
      await tester.tap(find.byKey(const ValueKey("export_fps_30")));
      await tester.pumpAndSettle();
      expect(
        find.textContaining("00:00.033 · 1 frame"),
        findsOneWidget,
        reason:
            "A single selected talk frame produces a full 30 fps movie frame",
      );
    });

    testWidgets("lower frame rates stay available through More", (
      tester,
    ) async {
      await _openExportDialog(
        tester,
        studio: fixture.controller,
        runner: _FakeRunner(),
      );
      await tester.tap(find.byTooltip("More frame rates"));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey("export_fps_15")));
      await tester.pumpAndSettle();
      expect(
        find.text("15 fps"),
        findsOneWidget,
        reason:
            "The chosen lower rate should remain visible when the menu closes",
      );
      await tester.tap(find.byKey(const ValueKey("export_fps_60")));
      await tester.pumpAndSettle();
      expect(
        find.text("More"),
        findsOneWidget,
        reason: "Returning to a common rate should collapse the extra choices",
      );
    });

    testWidgets("the preview opens on a finished stage and can be moved", (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 900);
      addTearDown(tester.view.reset);
      final studio = fixture.controller..seek(Duration.zero, sound: false);
      await _openExportDialog(tester, studio: studio, runner: _FakeRunner());
      Slider time() => tester.widget<Slider>(
        find.byKey(const ValueKey("export_poster_time")),
      );
      final first = studio.timeline.stages.first.end;
      final last = studio.timeline.length - 1.frames;
      expect(
        time().value.round().microseconds,
        first < last ? first : last,
        reason: "the first stage should have built all it shows",
      );

      time().onChanged!(time().min);
      await tester.pump();
      expect(
        (time().value, studio.playhead),
        (0, Duration.zero),
        reason: "moving the preview should leave the playhead alone",
      );
    });

    testWidgets("export keeps its actions in reach on short windows", (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 900);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final studio = fixture.controller;
      await _openExportDialog(tester, studio: studio, runner: _FakeRunner());
      final poster = find.byKey(const ValueKey("export_poster"));
      expect(
        poster,
        findsOneWidget,
        reason: "Wide windows should show the slide beside the settings",
      );
      await tester.tap(find.byKey(const ValueKey("export_advanced_toggle")));
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(720, 440);
      await tester.binding.setSurfaceSize(const Size(720, 440));
      await tester.pumpAndSettle();
      expect(
        poster,
        findsNothing,
        reason: "Compact windows should reserve the space for controls",
      );
      expect(
        find.byKey(const ValueKey("export_start")).hitTestable(),
        findsOneWidget,
        reason: "Expanding options should never scroll Export away",
      );
      await tester.tap(find.byKey(const ValueKey("export_cancel")));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey("studio_export_dialog")),
        findsNothing,
        reason: "Cancel should remain reachable without scrolling",
      );
    });

    testWidgets("warns only when included audio exceeds the full talk", (
      tester,
    ) async {
      final studio = fixture.controller;
      final voice = StudioSound(
        hash: "a" * 64,
        name: "Long narration",
        format: "wav",
        length: studio.timeline.length + 2.seconds,
      );
      studio
        ..setClip(
          StudioClip(
            id: "narration",
            track: ClipTrack.narration,
            key: StudioClip.fixed,
            sound: TalkSound(voice),
          ),
        )
        ..selectRange(100.ms, 700.ms);
      await _openExportDialog(tester, studio: studio, runner: _FakeRunner());
      final warning = find.byKey(const ValueKey("export_tail"));
      expect(
        warning,
        findsOneWidget,
        reason: "The last two seconds would be lost",
      );
      await tester.tap(find.byKey(const ValueKey("export_range_selection")));
      await tester.pumpAndSettle();
      expect(
        warning,
        findsNothing,
        reason: "A marked excerpt deliberately trims the mix",
      );
      await tester.tap(find.byKey(const ValueKey("export_range_full")));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey("export_advanced_toggle")));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey("export_audio_voice")));
      await tester.pumpAndSettle();
      expect(
        warning,
        findsNothing,
        reason: "Excluded narration cannot be cut off",
      );
    });

    testWidgets(
      "progressive disclosure exposes range, audio lanes, format, and browse",
      (tester) async {
        fixture.controller.selectRange(100.ms, 700.ms);
        final picked = "${fixture.workspacePath}/custom/chosen.mp4";
        final runner = _FakeRunner(pickedPath: picked);
        await _openExportDialog(
          tester,
          studio: fixture.controller,
          runner: runner,
        );

        expect(
          find.text("Export video"),
          findsNWidgets(2),
          reason: "dialog header and primary action should show Export video",
        );
        expect(
          find.byKey(const ValueKey("export_theme_dark")),
          findsNothing,
          reason: "advanced options should stay collapsed by default",
        );

        await tester.tap(find.byKey(const ValueKey("export_browse")));
        await tester.pump();
        final field = tester.widget<TextField>(
          find.byKey(const ValueKey("export_output_field")),
        );
        expect(
          field.controller?.text,
          picked,
          reason: "Browse should populate the chosen save path",
        );

        expect(
          find.byKey(const ValueKey("export_range_selection")),
          findsOneWidget,
          reason:
              "an active range is visible without expanding advanced options",
        );
        await tester.tap(find.byKey(const ValueKey("export_range_selection")));
        await tester.tap(find.byKey(const ValueKey("export_advanced_toggle")));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey("export_audio_music")));
        await tester.tap(find.byKey(const ValueKey("export_format_mkv")));
        await tester.pump();

        expect(
          field.controller?.text,
          endsWith(".mkv"),
          reason: "switching format to MKV should update the output extension",
        );

        await tester.tap(find.byKey(const ValueKey("export_start")));
        await tester.pump();
        await tester.pump();

        expect(runner.started.single.range, (
          start: 100.ms,
          end: 700.ms,
        ), reason: "selected timeline range should be sent to the runner");
        expect(runner.started.single.audioLanes, const {
          StudioAudioLane.voice,
          StudioAudioLane.sounds,
        }, reason: "toggled audio lanes should be sent to the runner");
      },
    );

    testWidgets(
      "waits for studio.flush before starting and reports progress to success",
      (tester) async {
        final runner = _FakeRunner();
        fixture.heldFile.holding = true;
        fixture.controller.setHold("Sample/intro", 2.seconds);
        fixture.controller.togglePlay();

        await _openExportDialog(
          tester,
          studio: fixture.controller,
          runner: runner,
        );

        await tester.tap(find.byKey(const ValueKey("export_fps_30")));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey("export_start")));
        await tester.pump();

        expect(
          fixture.controller.playing,
          isFalse,
          reason: "starting export should pause studio playback",
        );
        expect(
          find.text("Saving studio changes"),
          findsOneWidget,
          reason: "dialog should show saving phase while studio.flush waits",
        );
        expect(
          runner.started,
          isEmpty,
          reason: "CLI must not launch until pending studio writes finish",
        );

        fixture.heldFile.release();
        await tester.pump();
        await tester.pump();

        expect(
          runner.started.single.fps,
          30,
          reason: "selected fps must be passed to the runner once flushed",
        );

        final job = runner.jobs.single;
        job.controller.add(
          StudioExportProgress.ofFilm(
            const FilmProgress(FilmStep.drawing, frame: 4390, total: 33937),
            left: 35.minutes,
          ),
        );
        await tester.pump();
        for (final said in [
          "Step 2 of 3",
          "Drawing the video",
          "12%",
          "4,390 of 33,937 frames",
          "About 35 min left",
        ]) {
          expect(
            find.text(said),
            findsOneWidget,
            reason: "the dialog should say how far the export is",
          );
        }

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        expect(
          find.byKey(const ValueKey("studio_export_dialog")),
          findsOneWidget,
          reason: "Escape must not dismiss the dialog while export is running",
        );

        job.controller.add(
          StudioExportSucceeded(
            outputPath: "${fixture.workspacePath}/exports/sample_talk.mp4",
            fps: 30,
            theme: StudioExportTheme.light,
            frames: 90,
            seconds: 3.0,
            fileSizeBytes: 2 * 1024 * 1024,
            audioClipCount: 2,
          ),
        );
        await job.controller.close();
        await tester.pumpAndSettle();

        expect(
          find.text("Video exported"),
          findsOneWidget,
          reason: "dialog should show completion state on success",
        );
        expect(
          find.textContaining("2 audio clips mixed"),
          findsOneWidget,
          reason: "dialog should report mixed audio clips",
        );

        await tester.tap(find.byKey(const ValueKey("export_reveal")));
        await tester.pump();
        expect(runner.revealed, [
          "${fixture.workspacePath}/exports/sample_talk.mp4",
        ], reason: "clicking Show in Finder should reveal the written video");
        runner.cannotOpen = true;
        await tester.tap(find.byKey(const ValueKey("export_reveal")));
        await tester.pump();
        expect(
          find.text("Could not open the folder."),
          findsOneWidget,
          reason: "The system could not open the film folder",
        );
        expect(
          find.byKey(const ValueKey("export_success_path")),
          findsOneWidget,
          reason: "The film path must still be available",
        );
      },
    );

    testWidgets("asks before overwriting and offers saving under a new name", (
      tester,
    ) async {
      final existing = "${fixture.workspacePath}/exports/sample_talk.mp4";
      final runner = _FakeRunner(existingFiles: {existing});
      await _openExportDialog(
        tester,
        studio: fixture.controller,
        runner: runner,
      );

      expect(
        find.byKey(const ValueKey("export_exists_hint")),
        findsOneWidget,
        reason: "dialog should warn inline when the destination already exists",
      );

      await tester.tap(find.byKey(const ValueKey("export_start")));
      await tester.pumpAndSettle();

      expect(
        runner.started,
        isEmpty,
        reason: "export must not start before explicit overwrite consent",
      );
      expect(
        find.text("Replace existing file?"),
        findsOneWidget,
        reason: "overwrite confirmation prompt must be shown",
      );

      await tester.tap(find.byKey(const ValueKey("export_overwrite_rename")));
      await tester.pump();
      await tester.pump();

      expect(
        runner.started.single.outputPath,
        "${fixture.workspacePath}/exports/sample_talk-2.mp4",
        reason: "Save as new name should export to the next free sibling path",
      );
      expect(
        runner.started.single.overwriteConfirmed,
        isFalse,
        reason: "new sibling file does not require overwrite confirmation",
      );
    });

    testWidgets("explicitly confirming Replace sets overwriteConfirmed", (
      tester,
    ) async {
      final existing = "${fixture.workspacePath}/exports/sample_talk.mp4";
      final runner = _FakeRunner(existingFiles: {existing});
      await _openExportDialog(
        tester,
        studio: fixture.controller,
        runner: runner,
      );

      await tester.tap(find.byKey(const ValueKey("export_start")));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey("export_overwrite_confirm")));
      await tester.pump();
      await tester.pump();

      expect(
        runner.started.single.outputPath,
        existing,
        reason: "Replace should target the chosen existing path",
      );
      expect(
        runner.started.single.overwriteConfirmed,
        isTrue,
        reason: "Replace must record explicit overwrite consent",
      );
    });

    testWidgets(
      "shows failure details behind progressive disclosure and allows cancel",
      (tester) async {
        final runner = _FakeRunner();
        await _openExportDialog(
          tester,
          studio: fixture.controller,
          runner: runner,
        );

        await tester.tap(find.byKey(const ValueKey("export_start")));
        await tester.pump();
        await tester.pump();

        await tester.tap(find.byKey(const ValueKey("export_cancel_run")));
        await tester.pumpAndSettle();

        expect(
          runner.jobs.single.cancelled,
          isTrue,
          reason: "Cancel export must cancel the active job",
        );
        expect(
          find.text("Export cancelled."),
          findsOneWidget,
          reason: "cancelling returns to configuration with a clear notice",
        );

        await tester.tap(find.byKey(const ValueKey("export_start")));
        await tester.pump();
        await tester.pump();

        final second = runner.jobs.last;
        second.controller.add(
          const StudioExportFailed(
            message: "ffmpeg is not on PATH.",
            details: "stderr: command not found",
            exitCode: 69,
            commandLine: "presentor deck film sample_talk",
            workingDirectory: "/tmp/talks",
          ),
        );
        await second.controller.close();
        await tester.pumpAndSettle();

        expect(
          find.text("Export failed"),
          findsOneWidget,
          reason: "dialog should show failure heading",
        );
        expect(
          find.text("ffmpeg is not on PATH."),
          findsOneWidget,
          reason: "dialog should show concise failure summary",
        );
        expect(
          find.textContaining("stderr: command not found"),
          findsNothing,
          reason: "technical stderr should stay hidden until requested",
        );

        await tester.tap(
          find.byKey(const ValueKey("export_error_details_toggle")),
        );
        await tester.pumpAndSettle();

        expect(
          find.textContaining("stderr: command not found"),
          findsOneWidget,
          reason: "toggling Technical details should reveal full diagnostics",
        );
      },
    );

    testWidgets(
      "blocks export while recording and reports unavailable without workspace or on web",
      (tester) async {
        await fixture.controller.startRecording("Sample/intro");
        final runner = _FakeRunner();
        await _openExportDialog(
          tester,
          studio: fixture.controller,
          runner: runner,
        );

        expect(
          find.byKey(const ValueKey("export_recording_warning")),
          findsOneWidget,
          reason: "dialog must warn when a voice recording is active",
        );
        await tester.tap(find.byKey(const ValueKey("export_start")));
        await tester.pump();
        expect(
          runner.started,
          isEmpty,
          reason: "export must stay disabled while recording",
        );

        await fixture.controller.stopRecording();
        await tester.tap(find.byKey(const ValueKey("export_cancel")));
        await tester.pumpAndSettle();

        final noWorkspace = _StudioFixture(includeWorkspace: false);
        addTearDown(noWorkspace.dispose);
        await _openExportDialog(
          tester,
          studio: noWorkspace.controller,
          runner: runner,
        );
        expect(
          find.textContaining("talks workspace"),
          findsOneWidget,
          reason: "dialog should explain when workspacePath is missing",
        );
        await tester.tap(find.byKey(const ValueKey("export_close")));
        await tester.pumpAndSettle();

        expect(
          web.canExportStudioVideo,
          isFalse,
          reason: "web conditional import must disable local video export",
        );
        final webRunner = web.createStudioExportRunner();
        expect(
          webRunner.supported,
          isFalse,
          reason: "web runner must report itself unsupported",
        );

        await _openExportDialog(
          tester,
          studio: fixture.controller,
          runner: webRunner,
        );
        expect(
          find.textContaining("desktop launcher"),
          findsOneWidget,
          reason: "dialog should explain why export is unavailable on the web",
        );
      },
    );

    testWidgets(
      "Cancel export updates immediately to Cancelling... before cancel finishes",
      (tester) async {
        final cancelGate = Completer<void>();
        final runner = _FakeRunner(cancelGate: cancelGate);
        await _openExportDialog(
          tester,
          studio: fixture.controller,
          runner: runner,
        );

        await tester.tap(find.byKey(const ValueKey("export_start")));
        await tester.pump();
        await tester.pump();

        await tester.tap(find.byKey(const ValueKey("export_cancel_run")));
        await tester.pump();

        expect(
          find.text("Cancelling..."),
          findsOneWidget,
          reason:
              "button label must switch to Cancelling... on the immediate frame",
        );
        final cancellingInk = tester.widget<InkWell>(
          find.descendant(
            of: find.byKey(const ValueKey("export_cancel_run")),
            matching: find.byType(InkWell),
          ),
        );
        expect(
          cancellingInk.onTap,
          isNull,
          reason: "Cancel button must disable immediately while cancelling",
        );

        cancelGate.complete();
        await tester.pumpAndSettle();

        expect(
          find.text("Export cancelled."),
          findsOneWidget,
          reason: "dialog should return to configure view once cancel finishes",
        );
      },
    );

    testWidgets(
      "cancelling during studio.flush updates promptly and skips starting the job",
      (tester) async {
        final runner = _FakeRunner();
        fixture.heldFile.holding = true;
        fixture.controller.setHold("Sample/intro", 2.seconds);

        await _openExportDialog(
          tester,
          studio: fixture.controller,
          runner: runner,
        );

        await tester.tap(find.byKey(const ValueKey("export_start")));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey("export_cancel_run")));
        await tester.pump();

        expect(
          find.text("Cancelling..."),
          findsOneWidget,
          reason: "cancelling during flush must show Cancelling... immediately",
        );

        fixture.heldFile.release();
        await tester.pumpAndSettle();

        expect(
          runner.started,
          isEmpty,
          reason: "CLI job must not start when cancelled during flush",
        );
        expect(
          find.text("Export cancelled."),
          findsOneWidget,
          reason: "cancelling during flush should return with cancelled notice",
        );
      },
    );

    testWidgets(
      "stale studio.error from unrelated actions does not block export",
      (tester) async {
        fixture.controller.pin("Sample/missing_beat", null);
        expect(
          fixture.controller.error,
          isNotNull,
          reason: "an unrelated studio action should leave studio.error set",
        );

        final runner = _FakeRunner();
        await _openExportDialog(
          tester,
          studio: fixture.controller,
          runner: runner,
        );

        await tester.tap(find.byKey(const ValueKey("export_start")));
        await tester.pump();
        await tester.pump();

        expect(
          runner.started,
          hasLength(1),
          reason: "stale non-save studio.error must not block video export",
        );
      },
    );
  });
}
