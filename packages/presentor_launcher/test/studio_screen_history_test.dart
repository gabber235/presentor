import "dart:async";
import "dart:io";

import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_screen.dart";
import "package:presentor_launcher/src/studio/studio_selection.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio_live_io.dart";
import "package:presentor_studio/presentor_studio.dart";

import "studio_fakes.dart";
import "studio_talk.dart";

void main() {
  late ScreenTalk talk;

  setUp(() => talk = ScreenTalk());
  tearDown(() => talk.delete());

  test("a studio opened before the first read shows the talk's start "
      "layer and takes the read as no outside change", () async {
    final start = talk.read();
    final files = StudioFiles(
      {"launch": talk.db},
      start: {"launch": start},
      background: false,
      every: null,
    );
    addTearDown(files.dispose);
    final studio = StudioController(
      deck: launchDeck,
      session: StudioSession(
        file: files.writerOf("launch"),
        audio: RecordingStudioAudio(),
        recorder: ToneRecorder(),
      ),
    );
    addTearDown(studio.dispose);

    expect(
      studio.layer,
      start,
      reason: "before the first read the studio should show the start layer",
    );
    final tick = start.clips.singleWhere((clip) => clip.id == "tick");
    studio.setClip(tick.copyWith(gain: -3));
    await pumpEventQueue();

    expect(
      studio.toast,
      isNull,
      reason: "the first read should be no change by another process",
    );
    expect(
      studio.error,
      isNull,
      reason: "the edit sent before the first read should be written",
    );
    final written = talk.read();
    expect(
      written.clips.singleWhere((clip) => clip.id == "tick").gain,
      -3,
      reason: "the gain edit sent before the first read should be written",
    );
    expect(
      studio.layer,
      written,
      reason: "the studio should show what the file then holds",
    );
  });

  testWidgets("export waits for an edit and can retry after a failed save", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    talk.held!.holding = true;
    studio.setHold(orbitStage, 3210.ms);
    await tester.pump();
    final failed = expectLater(
      studio.flush(),
      throwsStateError,
      reason: "A rejected pending edit must stop the film",
    );
    expect(
      talk.held!.heldBack,
      hasLength(1),
      reason: "One save should still be waiting for acknowledgement",
    );
    talk.held!.heldBack[0] = const StudioFileFailed("Disk full");
    talk.held!.release();
    await tester.pump();
    await failed;
    studio.setHold(orbitStage, 3220.ms);
    await tester.pump();
    await studio.flush();
    expect(
      studio.selectedStage,
      isNull,
      reason: "Saving should leave the selection alone",
    );
    expect(
      talk.read().settings.valueOf<Duration>(StudioSetting.hold, orbitStage),
      3220.ms,
      reason: "A retry should read the latest saved timing",
    );
  });

  testWidgets("a studio file that broke is put back with one button", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await tester.openStudio(talk);
    await tester.pump();
    final whole = File(talk.db).readAsBytesSync();
    final before = studio.layer;
    File(talk.db).writeAsBytesSync(whole.sublist(0, whole.length ~/ 2));
    studio.setHold(orbitStage, 4.seconds);
    await tester.pump();
    await tester.pump();

    expect(
      find.byKey(const ValueKey("studio_broken_file")),
      findsOneWidget,
      reason: "the presenter should see that the talk's times do not read",
    );
    await tester.tap(find.byKey(const ValueKey("studio_repair")));
    await tester.pump();
    await tester.pump();
    expect(
      find.byKey(const ValueKey("studio_broken_file")),
      findsNothing,
      reason: "the file should read again",
    );
    expect(
      studio.layer,
      before,
      reason: "the studio should show what the copy holds",
    );
    await tester.pumpAndSettle(StudioController.toastTime);
  });

  testWidgets("undo and redo restore the cells", (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await tester.openStudio(talk);
    studio.select(const SelectedStage("Launch/orbit"));
    await tester.pump();
    final before = studio.timeline.stageOf(0, 1)!.length;
    final code = (before.inMicroseconds / 1000).round().ms;

    await tester.sendKeyEvent(LogicalKeyboardKey.period);
    await tester.sendKeyEvent(LogicalKeyboardKey.period);
    await tester.pump();
    Duration? hold() => talk.read().settings.valueOf<Duration>(
      StudioSetting.hold,
      "Launch/orbit",
    );
    expect(hold(), code + 20.ms, reason: "two periods nudge 20 ms later");

    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.pump();
    expect(hold(), code + 10.ms, reason: "Z undoes the last nudge");
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.pump();
    expect(hold(), isNull, reason: "Z again gives the stage back to its code");

    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(hold(), code + 10.ms, reason: "shift Z redoes the first nudge");
  });

  testWidgets("an agent's CLI change appears live with a toast", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await tester.openStudio(talk);

    StudioStore.create(talk.db)
      ..apply(
        StudioChange([
          RowEdit.cell(StudioSetting.hold.on("Launch/orbit"), 4.seconds),
        ]),
      )
      ..close();
    talk.follow();
    await tester.pump();

    expect(
      (studio.timeline.stageOf(0, 1)!.length - 4.seconds).abs(),
      lessThan(17.ms),
      reason: "the timeline should follow the file another process wrote",
    );
    expect(
      find.textContaining("hold of orbit"),
      findsOneWidget,
      reason: "the toast should name what the agent changed",
    );
    await tester.pump(StudioController.toastTime + 100.ms);
    expect(
      find.byKey(const ValueKey("studio_toast")),
      findsNothing,
      reason: "the toast goes after a few seconds",
    );
  });

  testWidgets("an undo keeps what another process changed since", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await tester.openStudio(talk);
    studio.select(const SelectedStage(orbitStage));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.period);
    await tester.pump();
    studio.setLength(driftBeat, 300.ms);
    await tester.pump();

    StudioStore.create(talk.db)
      ..apply(
        StudioChange([
          RowEdit.cell(StudioSetting.hold.on(orbitStage), 5.seconds),
        ]),
      )
      ..close();
    talk.follow();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.pump();

    expect(
      talk.read().settings.valueOf<Duration>(StudioSetting.hold, orbitStage),
      5.seconds,
      reason: "the agent's hold should survive the undo of the nudge",
    );
    expect(
      talk.read().settings.valueOf<Duration>(StudioSetting.length, driftBeat),
      isNull,
      reason: "the length nobody else changed should be undone",
    );
    expect(
      studio.toast,
      contains("Undo skipped hold of orbit"),
      reason: "the studio should say the undo skipped the hold",
    );
  });

  testWidgets("undo while an edit is still written undoes that edit and "
      "keeps its redo", (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await tester.openStudio(talk);
    final hold = StudioSetting.hold.on(orbitStage);
    studio.setHold(orbitStage, 3.seconds);
    await tester.pump();
    talk.held!.holding = true;
    studio.setHold(orbitStage, 4.seconds);
    await tester.pump();

    var undone = false;
    unawaited(studio.undo().then((_) => undone = true));
    await tester.pump();
    talk.held!.release();
    await tester.pump();
    await tester.pump();

    expect(undone, isTrue, reason: "the undo should complete");
    expect(
      talk.read().settings.cells[hold],
      3.seconds,
      reason: "the undo should undo the nudge that was still written",
    );
    expect(
      studio.canRedo,
      isTrue,
      reason: "the nudge's late result should not clear the undo's redo",
    );
    await studio.redo();
    await tester.pump();
    expect(
      talk.read().settings.cells[hold],
      4.seconds,
      reason: "the redo should do the nudge again",
    );
  });

  testWidgets("a skipped undo of a field edit says what it skipped and "
      "completes", (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await tester.openStudio(talk);
    final tick = studio.layer.clips.singleWhere((clip) => clip.id == "tick");
    studio.setClip(tick.copyWith(gain: -3));
    await tester.pump();

    StudioStore.create(talk.db)
      ..apply(
        StudioChange([
          RowEdit.clipFields(tick.copyWith(gain: -9), {ClipField.gain}),
        ]),
      )
      ..close();
    talk.follow();
    await tester.pump();
    var undone = false;
    unawaited(studio.undo().then((_) => undone = true));
    await tester.pump();
    await tester.pump();

    expect(
      undone,
      isTrue,
      reason: "the undo should complete even though it was skipped",
    );
    expect(
      studio.toast,
      contains("Undo skipped volume of tick"),
      reason: "the studio should say the undo skipped the gain",
    );
    expect(
      talk.read().clips.singleWhere((clip) => clip.id == "tick").gain,
      -9,
      reason: "the agent's gain should stay",
    );
  });

  testWidgets("the studio never shows an undo the file then skips", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await tester.openStudio(talk);
    studio.setHold(orbitStage, 3.seconds);
    await tester.pump();

    StudioStore.create(talk.db)
      ..apply(
        StudioChange([
          RowEdit.cell(StudioSetting.hold.on(orbitStage), 5.seconds),
        ]),
      )
      ..close();
    talk.follow();
    await tester.pump();
    unawaited(studio.undo());

    expect(
      studio.layer.settings.valueOf<Duration>(StudioSetting.hold, orbitStage),
      5.seconds,
      reason:
          "while the undo is written the studio should already show the "
          "agent's hold it keeps, not the hold of the code",
    );
    await tester.pump();
  });

  testWidgets("holding a nudge key says nothing of the studio's own edits", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await tester.openStudio(talk);
    studio.select(const SelectedStage(orbitStage));
    await tester.pump();
    final code = studio.selectedStage!.length;

    for (var repeat = 0; repeat < 6; repeat++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.period);
      talk.follow();
    }
    await tester.pump();

    expect(
      studio.toast,
      isNull,
      reason: "an own edit should never be told as another process's change",
    );
    expect(
      talk.read().settings.valueOf<Duration>(StudioSetting.hold, orbitStage),
      code + 60.ms,
      reason: "every repeat of the key should move the hold on",
    );
    expect(
      studio.layer,
      talk.read(),
      reason: "the studio should show what the file holds",
    );
  });

  testWidgets("an own edit builds the timeline once, as it is sent", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await tester.openStudio(talk);
    studio.select(const SelectedStage(orbitStage));
    await tester.pump();

    studio.nudge(1);
    final sent = studio.timeline;
    await tester.pump();

    expect(
      talk.read().settings.valueOf<Duration>(StudioSetting.hold, orbitStage),
      studio.selectedStage!.hold,
      reason: "the nudge should be written by now",
    );
    expect(
      identical(studio.timeline, sent),
      isTrue,
      reason:
          "the write of an own edit that holds what was sent should not "
          "build the timeline again",
    );
  });

  testWidgets("an outside change between two own edits gets its toast", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await tester.openStudio(talk);
    studio.select(const SelectedStage(orbitStage));
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.period);
    await tester.pump();
    StudioStore.create(talk.db)
      ..apply(
        StudioChange([
          RowEdit.cell(StudioSetting.hold.on("Launch/intro"), 4.seconds),
        ]),
      )
      ..close();
    await tester.sendKeyEvent(LogicalKeyboardKey.period);
    await tester.pump();

    expect(
      studio.layer.settings.cells[StudioSetting.hold.on("Launch/intro")],
      4.seconds,
      reason: "the outside change should show",
    );
    expect(
      studio.toast,
      contains("hold of intro"),
      reason:
          "an outside change should get its toast also when an own write "
          "brings it before the owner looked",
    );
  });

  testWidgets("an agent's gain change survives a studio nudge of that clip", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await tester.openStudio(talk);
    studio.select(const SelectedClip("tick"));
    await tester.pump();

    StudioStore.create(talk.db)
      ..update(
        (held) => StudioChange([
          RowEdit.clip(
            "tick",
            held.layer.clips
                .firstWhere((clip) => clip.id == "tick")
                .copyWith(gain: -6),
          ),
        ]),
      )
      ..close();
    await tester.sendKeyEvent(LogicalKeyboardKey.period);
    await tester.pump();

    final tick = talk.read().clips.firstWhere((clip) => clip.id == "tick");
    expect(
      (tick.offset, tick.gain),
      (110.ms, -6.0),
      reason: "the nudge should move the tick and keep the agent's gain",
    );
  });

  testWidgets("an undo that cannot be written keeps its entry", (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await tester.openStudio(talk);
    studio.select(const SelectedStage(orbitStage));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.period);
    await tester.pump();
    File(talk.db).renameSync("${talk.db}.away");

    await tester.runAsync(studio.undo);
    expect(
      studio.canUndo,
      isTrue,
      reason: "an undo that failed should keep its entry",
    );
    File("${talk.db}.away").renameSync(talk.db);
    unawaited(studio.undo());
    await tester.pump();
    expect(
      talk.read().settings.valueOf<Duration>(StudioSetting.hold, orbitStage),
      isNull,
      reason: "the next undo should undo the nudge the failed one kept",
    );
  });

  testWidgets("undo and redo pressed at once are both done", (tester) async {
    final studio = await tester.openStudio(talk);
    studio.select(const SelectedStage(orbitStage));
    await tester.pump();
    final code = studio.selectedStage!.length;

    studio.nudge(1);
    unawaited(studio.undo());
    unawaited(studio.redo());
    await tester.pumpAndSettle();

    expect(
      talk.read().settings.valueOf<Duration>(StudioSetting.hold, orbitStage),
      code + 10.ms,
      reason: "the redo should wait for the undo and bring the nudge back",
    );
    expect(studio.canRedo, isFalse, reason: "nothing should be left to redo");
  });

  testWidgets("a redo that cannot be written keeps its entry", (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await tester.openStudio(talk);
    studio.select(const SelectedStage(orbitStage));
    await tester.pump();
    final code = studio.selectedStage!.length;
    await tester.sendKeyEvent(LogicalKeyboardKey.period);
    await tester.pump();
    unawaited(studio.undo());
    await tester.pump();
    File(talk.db).renameSync("${talk.db}.away");

    await tester.runAsync(studio.redo);
    expect(
      studio.canRedo,
      isTrue,
      reason: "a redo that failed should keep its entry",
    );
    File("${talk.db}.away").renameSync(talk.db);
    unawaited(studio.redo());
    await tester.pump();
    expect(
      talk.read().settings.valueOf<Duration>(StudioSetting.hold, orbitStage),
      code + 10.ms,
      reason: "the next redo should bring back the nudge the failed one kept",
    );
  });

  testWidgets("every S opens a writer of the file and closes it again", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await tester.openStudio(talk);
    studio.select(const SelectedStage(orbitStage));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.period);
    await tester.pump();
    final connections = StudioStore.connections;

    for (var open = 0; open < 3; open++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.pump();
      tester
          .widget<StudioScreen>(find.byType(StudioScreen))
          .controller
          .setHold(orbitStage, (open + 1).seconds);
      await tester.pump();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pump();
    await tester.pump();

    expect(talk.sessions, 4, reason: "every S should open its own session");
    expect(
      talk.files.writers,
      0,
      reason: "every closed session should close its writer of the file",
    );
    expect(
      StudioStore.connections,
      connections,
      reason: "sessions should write through the one store of the file",
    );
  });
}
