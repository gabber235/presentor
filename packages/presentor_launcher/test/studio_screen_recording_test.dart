import "dart:async";
import "dart:io";
import "dart:ui" show AppExitResponse;

import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/presentor_launcher.dart";
import "package:presentor_launcher/src/launcher_app.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_screen.dart";
import "package:presentor_launcher/src/studio/studio_selection.dart";
import "package:presentor_studio/presentor_studio.dart";

import "studio_talk.dart";

void main() {
  late ScreenTalk talk;

  setUp(() => talk = ScreenTalk());
  tearDown(() => talk.delete());

  testWidgets("recording a take adds a sound by content and a voice clip", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await tester.openStudio(talk);
    studio.select(const SelectedStage("Launch/orbit"));
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.pump();
    expect(studio.recording, isTrue, reason: "R records on the stage");
    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.runAsync(() => Future<void>.delayed(50.ms));
    await tester.pump();

    final voice = talk.read().clips.where(
      (clip) => clip.track == ClipTrack.voice && clip.key == orbitStage,
    );
    expect(voice, hasLength(1), reason: "the take is the orbit's voice");
    final file = File("${talk.folder}/${voice.single.played.file}");
    expect(
      file.existsSync(),
      isTrue,
      reason: "the take is copied into the talk's audio folder",
    );
    expect(
      voice.single.played.hash,
      file.sha256Hex,
      reason: "the take's sound is named by its content",
    );
    expect(
      voice.single.played.length,
      500.ms,
      reason: "24000 samples at 48 kHz are half a second",
    );
  });

  testWidgets("recording over a voice asks before replacing it", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await tester.openStudio(talk);
    studio.select(const SelectedStage("Launch/intro"));
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.pumpAndSettle();
    expect(
      find.text("Replace the voice?"),
      findsOneWidget,
      reason: "a stage with a voice asks before a new take replaces it",
    );
    await tester.tap(find.byKey(const ValueKey("replace_cancel")));
    await tester.pumpAndSettle();
    expect(studio.recording, isFalse, reason: "keeping it records nothing");

    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("replace_confirm")));
    await tester.pumpAndSettle();
    expect(studio.recording, isTrue, reason: "confirming starts the take");
  });

  Future<StudioController> recordOrbit(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await tester.openStudio(talk);
    studio.select(const SelectedStage(orbitStage));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.pump();
    return studio;
  }

  void expectKept(String how) {
    expect(
      talk.read().clips.where(
        (clip) => clip.track == ClipTrack.voice && clip.key == orbitStage,
      ),
      hasLength(1),
      reason: "closing the studio with $how should keep the take as the voice",
    );
    expect(
      talk.recorder.recording,
      isNull,
      reason: "closing the studio with $how should turn the microphone off",
    );
    expect(
      talk.takes(),
      isEmpty,
      reason: "closing the studio with $how should leave no take behind",
    );
  }

  testWidgets("closing while the microphone still finishes keeps the voice", (
    tester,
  ) async {
    final studio = await recordOrbit(tester);
    final finishing = talk.recorder.stopping = Completer<void>();
    final stopping = studio.stopRecording();
    await tester.pump();
    expect(
      find.text("Saving voice"),
      findsOneWidget,
      reason: "the presenter should see that the voice is not saved yet",
    );
    var flushed = false;
    unawaited(studio.flush().then((_) => flushed = true));
    final ending = studio.end();
    await tester.pump();
    expect(
      (talk.recorder.events.contains("dispose"), flushed),
      (false, false),
      reason: "neither closing nor an export should overtake the voice",
    );
    finishing.complete();
    await tester.runAsync(() => ending);
    expect(await stopping, isNotNull, reason: "the voice should be placed");
    expectKept("the microphone still busy");
  });

  testWidgets("a voice someone else recorded meanwhile stays to choose", (
    tester,
  ) async {
    final studio = await recordOrbit(tester);
    final theirs = StudioClip(
      track: ClipTrack.voice,
      key: orbitStage,
      sound: TalkSound(
        StudioSound(
          hash: "d" * 64,
          name: "theirs",
          format: "wav",
          length: 2.seconds,
        ),
      ),
    );
    StudioStore.open(talk.db)
      ..apply(StudioChange([RowEdit.clip(theirs.id, theirs)]))
      ..close();
    talk.follow();
    await tester.pump();
    final mine = await tester.runAsync(studio.stopRecording);
    await tester.pump();
    expect(
      studio.voiceOf(orbitStage)?.sound,
      mine!.sound,
      reason: "The stage should have the voice that was just recorded",
    );
    expect(
      [
        for (final side in StudioStore.read(
          talk.db,
          (store) => store.conflicts,
        ).single.versions)
          (side! as Map<String, Object?>)["sound"],
      ],
      [(mine.sound as TalkSound).sound.hash, "d" * 64],
      reason: "Both voices should be there to choose",
    );
  });

  testWidgets("a folder that cannot hold recordings is explained", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    File("${talk.folder}/build/studio_takes").createSync(recursive: true);
    expect(
      await studio.startRecording(orbitStage),
      isFalse,
      reason: "there is nowhere to record to",
    );
    expect(
      studio.error,
      contains("Make that folder writable"),
      reason: "the presenter should know what to do",
    );
  });

  testWidgets("closing the studio with S while recording keeps the take", (
    tester,
  ) async {
    final studio = await recordOrbit(tester);
    expect(studio.recording, isTrue, reason: "R records on the stage");

    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.runAsync(() => Future<void>.delayed(50.ms));
    await tester.pump();

    expect(find.byType(StudioScreen), findsNothing, reason: "S closes it");
    expectKept("S");
  });

  testWidgets("closing the studio with its button while recording keeps "
      "the take", (tester) async {
    await recordOrbit(tester);

    await tester.tap(find.byKey(const ValueKey("studio_toggle")));
    await tester.runAsync(() => Future<void>.delayed(50.ms));
    await tester.pump();

    expectKept("its button");
  });

  testWidgets("leaving the talk with Escape while recording keeps the take", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      LauncherApp(
        talks: const {"talk": launchDeck},
        themeMemory: ThemeModeMemory.none,
        studios: {
          launchDeck: TalkStudio(talk.layer, openSession: talk.session),
        },
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pump();
    final studio =
        tester.widget<StudioScreen>(find.byType(StudioScreen)).controller
          ..select(const SelectedStage(orbitStage));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.pump();
    expect(studio.recording, isTrue, reason: "R records on the stage");

    Actions.invoke(
      tester.element(find.byType(TalkView)),
      const DismissIntent(),
    );
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(50.ms));
    await tester.pump();

    expect(
      find.byType(StudioScreen),
      findsNothing,
      reason: "Escape goes back to the picker",
    );
    expectKept("Escape");
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("a second R while the recorder starts starts nothing", (
    tester,
  ) async {
    talk.recorder.starting = Completer();
    final studio = await recordOrbit(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.pump();

    expect(
      talk.recorder.starts,
      1,
      reason: "R while the first start is pending should not start again",
    );
    talk.recorder.starting!.complete(true);
    await tester.pump();
    expect(studio.recording, isTrue, reason: "the first start records");
  });

  testWidgets("closing the studio while the recorder starts stops it", (
    tester,
  ) async {
    talk.recorder.starting = Completer();
    await recordOrbit(tester);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pump();
    talk.recorder.starting!.complete(true);
    await tester.runAsync(() => Future<void>.delayed(50.ms));
    await tester.pump();

    expect(
      talk.recorder.recording,
      isNull,
      reason: "a start that completes after the studio closed is stopped",
    );
    expect(talk.recorder.stops, 1, reason: "the recorder is stopped once");
    expect(
      talk.recorder.events,
      ["start", "started", "stop", "dispose"],
      reason:
          "the session should let go of the recorder only after the start "
          "that was pending completed and was stopped",
    );
    expect(
      talk.read().clips.where((clip) => clip.key == orbitStage),
      isEmpty,
      reason: "a take that never began records nothing",
    );
    expect(talk.takes(), isEmpty, reason: "its take file is removed");
  });

  testWidgets("a recorder that fails to start shows an error", (tester) async {
    talk.recorder.failure = Exception("no input device");
    final studio = await recordOrbit(tester);

    expect(studio.recording, isFalse, reason: "nothing records");
    expect(
      studio.error,
      contains("no input device"),
      reason: "the studio should say why the microphone did not start",
    );
    expect(
      find.byKey(const ValueKey("studio_error")),
      findsOneWidget,
      reason: "the error shows in the top bar",
    );
  });

  testWidgets("a take survives a write that fails", (tester) async {
    final studio = await recordOrbit(tester);
    studio.setLength(driftBeat, 300.ms);
    await tester.pump();
    File(talk.db).renameSync("${talk.db}.away");

    await tester.runAsync(() async {
      await studio.stopRecording();
    });
    await tester.pump();

    expect(
      talk.takes(),
      hasLength(1),
      reason: "the take should stay in build/studio_takes",
    );
    expect(
      studio.error,
      allOf(
        contains(talk.takes().single.path),
        contains("presentor studio clip add"),
      ),
      reason: "the studio should say where the take is and how to add it",
    );
  });

  testWidgets("the app going away while recording keeps the take", (
    tester,
  ) async {
    final studio = await recordOrbit(tester);
    expect(studio.recording, isTrue, reason: "R records on the stage");

    await tester.pumpWidget(const SizedBox());
    await tester.pump(10.ms);
    await tester.runAsync(() => Future<void>.delayed(100.ms));
    await tester.pump(10.ms);

    expect(
      talk.read().clips.where(
        (clip) => clip.track == ClipTrack.voice && clip.key == orbitStage,
      ),
      hasLength(1),
      reason: "the take should be kept when the app goes away",
    );
    expect(
      talk.takes(),
      isEmpty,
      reason: "the kept take should leave no file behind",
    );
  });

  testWidgets("quitting the app while recording keeps the take", (
    tester,
  ) async {
    await recordOrbit(tester);

    late final AppExitResponse response;
    await tester.runAsync(
      () async => response = await tester.binding.handleRequestAppExit(),
    );
    await tester.pump(10.ms);

    expect(response, AppExitResponse.exit, reason: "the app should still quit");
    expect(
      talk.read().clips.where(
        (clip) => clip.track == ClipTrack.voice && clip.key == orbitStage,
      ),
      hasLength(1),
      reason: "the take should be the stage's voice before the app quits",
    );
    expect(
      talk.takes(),
      isEmpty,
      reason: "the kept take should leave no file behind",
    );
  });

  testWidgets("quitting while the studio closes keeps the take", (
    tester,
  ) async {
    await recordOrbit(tester);
    final stopping = talk.recorder.stopping = Completer<void>();

    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    int? voices;
    AppExitResponse? response;
    unawaited(
      tester.binding.handleRequestAppExit().then((answer) {
        voices = talk
            .read()
            .clips
            .where(
              (clip) => clip.track == ClipTrack.voice && clip.key == orbitStage,
            )
            .length;
        response = answer;
      }),
    );
    for (var frame = 0; frame < 5; frame++) {
      await tester.runAsync(() => Future<void>.delayed(10.ms));
      await tester.pump(10.ms);
    }
    expect(
      response,
      isNull,
      reason: "the app should wait while the closing studio stops the take",
    );

    stopping.complete();
    for (var frame = 0; frame < 20 && response == null; frame++) {
      await tester.runAsync(() => Future<void>.delayed(10.ms));
      await tester.pump(10.ms);
    }

    expect(response, AppExitResponse.exit, reason: "the app should still quit");
    expect(
      voices,
      1,
      reason: "the take should be the stage's voice before the app quits",
    );
  });

  testWidgets("a session whose microphone fails to let go still closes", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    talk.recorder.disposeFailure = Exception("the microphone is gone");
    await tester.openStudio(talk);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.runAsync(() => Future<void>.delayed(10.ms));
    await tester.pump();

    expect(
      tester.takeException(),
      isNull,
      reason: "a part that fails to let go should not fail the app",
    );
    expect(
      talk.files.writers,
      0,
      reason: "the file should be let go even when the microphone was not",
    );
    AppExitResponse? response;
    await tester.runAsync(() async {
      response = await tester.binding.handleRequestAppExit();
    });
    expect(
      response,
      AppExitResponse.exit,
      reason: "the app should still quit after a studio that failed to close",
    );
  });

  testWidgets("quitting while a session fails to let go still quits", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    talk.recorder.disposeFailure = Exception("the microphone is gone");
    await tester.openStudio(talk);

    AppExitResponse? response;
    await tester.runAsync(() async {
      response = await tester.binding.handleRequestAppExit();
    });

    expect(
      response,
      AppExitResponse.exit,
      reason: "the app should quit even when the open studio fails to end",
    );
    expect(
      talk.files.writers,
      0,
      reason: "the file should be let go even when the microphone was not",
    );
  });
}
