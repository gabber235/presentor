import "dart:async";
import "dart:io";
import "dart:math";

import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_selection.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_studio/testing.dart";

import "studio_talk.dart";

void main() {
  late ScreenTalk talk;

  setUp(() => talk = ScreenTalk());
  tearDown(() => talk.delete());

  testWidgets(
    "importing a credited sound again keeps its credits and the selection",
    (tester) async {
      final studio = await tester.openStudio(talk);
      studio.select(const SelectedClip("tick"));
      final wav = File("${talk.folder}/save.wav")
        ..writeAsBytesSync(
          wavOf([
            for (var i = 0; i < 9600; i++)
              if (i.isEven) 4000 else -4000,
          ], rate: 48000),
        );
      final sound = wav
          .measuredWav(name: "Space")
          .withCredits(source: "own", license: "CC0-1.0", author: "author");
      StudioStore.create(talk.db)
        ..apply(
          StudioChange(
            [RowEdit.sound(sound.hash, sound)],
            audio: {sound.hash: wav.path},
          ),
          folder: talk.folder,
        )
        ..close();
      talk.follow();
      await tester.pumpAndSettle();
      await studio.importAudio([wav.path]);
      await tester.pumpAndSettle();
      expect(
        studio.assets.where((s) => s.hash == sound.hash).single,
        sound,
        reason: "The original name and credits survive reuse",
      );
      expect(
        studio.selected,
        const SelectedClip("tick"),
        reason: "A source import does not take selection away from the editor",
      );
    },
  );

  testWidgets("importing and reusing a recording keeps one local copy", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    final wav = File("${talk.folder}/new.wav")
      ..writeAsBytesSync(
        wavOf([
          for (var i = 0; i < 48000; i++)
            if (i.isEven) 4000 else -4000,
        ], rate: 48000),
      );
    final importing = studio.importAudio([wav.path, wav.path]);
    expect(
      studio.importStatus,
      contains("1 of 2"),
      reason: "A batch reports progress before its first file finishes",
    );
    await importing;
    expect(
      studio.importStatus,
      isNull,
      reason: "The batch indicator clears when the write completes",
    );
    await tester.pumpAndSettle();
    final source = studio.assets.singleWhere((s) => s.name == "new");
    final saved = File("${talk.folder}/${source.file}");
    expect(
      saved.readAsBytesSync(),
      wav.readAsBytesSync(),
      reason: "A source without a placement is stored in the talk",
    );
    await studio.importAudio([wav.path], track: ClipTrack.music, at: 400.ms);
    await tester.pumpAndSettle();
    expect(
      studio.assets,
      hasLength(3),
      reason: "Repeated imports reuse the same hash",
    );
    expect(
      studio.placement!.start,
      400.ms,
      reason: "An external drop starts where the pointer landed",
    );
    wav.deleteSync();
    await studio.undo();
    await tester.pumpAndSettle();
    expect(
      saved.existsSync(),
      isTrue,
      reason: "The source is independent of the original path",
    );
    expect(
      studio.assets,
      contains(source),
      reason: "Undoing a placement keeps the imported recording",
    );
  });

  testWidgets("dragging from the browser places the file at the drop point", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    await tester.tap(find.byTooltip("Show audio"));
    await tester.pumpAndSettle();
    final row = find.byKey(ValueKey("browser:sound:${talk.tick.hash}"));
    await tester.wheel(const Offset(0, 400));
    final band = tester.getRect(find.byKey(const ValueKey("track:Music")));
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    final wave = find.byKey(ValueKey("browser:wave:${talk.tick.hash}"));
    await tester.ensureVisible(wave);
    await tester.pumpAndSettle();
    final rect = tester.getRect(wave);
    await tester.dragFrom(
      rect.centerLeft + Offset(rect.width * .25, 0),
      Offset(rect.width * .5, 0),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    final start = tester.getCenter(row);
    final gesture = await tester.startGesture(start);
    await gesture.moveBy(const Offset(26, 0));
    await tester.pump();
    await gesture.moveTo(Offset(band.left + 40, band.center.dy));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(
      studio.placement?.start,
      500.ms,
      reason: "The drop uses the timeline scale",
    );
    expect(
      studio.placement?.clip.track,
      ClipTrack.music,
      reason: "The target lane sets the role",
    );
    expect(
      studio.placement?.sound,
      talk.tick,
      reason: "A browser drag reuses its source",
    );
    expect(
      studio.placement!.from,
      50.ms,
      reason: "The dragged clip should start at the marked sample",
    );
    expect(
      studio.placement!.played,
      100.ms,
      reason: "A drop on Music should retain just the selected part",
    );
    final saved = talk.read().clips.singleWhere(
      (c) => c.id == studio.placement!.clip.id,
    );
    expect(
      (saved.cutIn, saved.cutOut),
      (50.ms, 150.ms),
      reason: "The source cut should survive reopening the talk",
    );
    await tester.tap(find.byTooltip("Show inspector"));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey("studio_inspector")),
      findsOneWidget,
      reason: "The inspector stays accessible on small screens",
    );
  });

  testWidgets("a library drag can reach later audio without zooming out", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    studio.setHold(orbitStage, 60.seconds);
    await tester.pump();
    await tester.tap(find.byTooltip("Show audio"));
    await tester.pumpAndSettle();
    final row = find.byKey(ValueKey("browser:sound:${talk.tick.hash}"));
    await tester.ensureVisible(row);
    await tester.wheel(const Offset(0, 400));
    final band = tester.getRect(find.byKey(const ValueKey("track:Music")));
    final gesture = await tester.startGesture(tester.getCenter(row));
    await gesture.moveBy(const Offset(26, 0));
    await tester.pump();
    await gesture.moveTo(band.centerRight - const Offset(4, 0));
    await tester.pump();
    await tester.pump(500.ms);
    await tester.pump(500.ms);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(
      studio.placement!.start,
      greaterThan((band.width / 80 + 3).seconds),
      reason:
          "Holding the source near an edge should reach past the visible timeline",
    );
    expect(
      studio.placement!.clip.track,
      ClipTrack.music,
      reason: "A scrolled drop keeps the chosen lane",
    );
  });

  testWidgets("import progress and clip labels use a readable source title", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ready = Completer<StudioSound>();
    talk.readAudio = (_) => ready.future;
    final studio = await tester.openStudio(talk);
    const name = "starlink_score_music_only_polished";
    const title = "Starlink score music only polished";
    final wav = File("${talk.folder}/$name.wav")
      ..writeAsBytesSync(
        wavOf([
          for (var i = 0; i < 48000 * 5; i++) (sin(i / 10) * 9000).round(),
        ], rate: 48000),
      );
    final pending = studio.importAudio([wav.path], track: ClipTrack.music);
    await tester.pump();
    expect(
      find.text("Importing"),
      findsOneWidget,
      reason: "The current action should be visible",
    );
    expect(
      find.text(title),
      findsOneWidget,
      reason: "The progress indicator should show a readable title",
    );
    expect(
      find.byTooltip("$name.wav"),
      findsOneWidget,
      reason: "Hover reveals the exact source file",
    );
    ready.complete(wav.measuredWav(name: name));
    await pending;
    await tester.pumpAndSettle();
    expect(
      find.text("Importing"),
      findsNothing,
      reason: "Progress disappears when the file is saved",
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey("track:Music")),
        matching: find.text(title),
      ),
      findsOneWidget,
      reason: "The timeline should use the readable title",
    );
    expect(
      studio.placement?.sound.name,
      name,
      reason: "Presentation metadata preserves the original name",
    );
  });

  testWidgets("the audio picker tolerates cancellation, failure and retry", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    await tester.tap(find.byTooltip("Show audio"));
    await tester.pumpAndSettle();
    final button = find.byKey(const ValueKey("browser:import"));
    final pending = Completer<List<String>?>();
    var calls = 0;
    final wav = File("${talk.folder}/picker.wav")
      ..writeAsBytesSync(wavOf(List.filled(48000, 3000), rate: 48000));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel("plugins.flutter.io/file_selector"),
      (call) async {
        calls++;
        if (calls == 1) return pending.future;
        if (calls == 2) throw PlatformException(code: "unavailable");
        return [wav.path];
      },
    );
    await tester.tap(button);
    await tester.tap(button);
    expect(calls, 1, reason: "Only one native sheet can be open");
    pending.complete(null);
    await tester.pumpAndSettle();
    expect(studio.error, isNull, reason: "Cancelling is a normal exit");
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(
      studio.error,
      contains("file picker"),
      reason: "A native failure should offer an alternative",
    );
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(
      studio.assets.map((s) => s.name),
      contains("new"),
      reason: "A new attempt should still import audio",
    );
  });

  testWidgets("the desktop drop channel imports directly onto Voice", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    final wav = File("${talk.folder}/voice.wav")
      ..writeAsBytesSync(
        wavOf([
          for (var i = 0; i < 48000; i++)
            if (i.isEven) 4000 else -4000,
        ], rate: 48000),
      );
    final band = tester.getRect(find.byKey(const ValueKey("track:Voice")));
    Future<void> send(String event, List<Object> values) async {
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        "desktop_drop",
        const StandardMethodCodec().encodeMethodCall(MethodCall(event, values)),
        (_) {},
      );
      await tester.pump();
    }

    await send("entered", [band.left + 40, band.center.dy]);
    await send("performOperation_macos", [
      for (final path in [wav.path, "${talk.folder}/unreadable.wav"])
        {
          "path": path,
          "apple-bookmark": null,
          "isDirectory": false,
          "fromPromise": false,
        },
    ]);
    await tester.pumpAndSettle();
    expect(
      studio.placement?.start,
      500.ms,
      reason:
          "The desktop pointer uses the same timeline scale as a browser drag",
    );
    expect(
      studio.placement?.clip.track,
      ClipTrack.narration,
      reason: "The Voice lane never infers stages from silence",
    );
    expect(
      studio.toast,
      contains("unreadable.wav"),
      reason: "One damaged file should not discard its valid neighbours",
    );
    expect(
      studio.assets.map((s) => s.name),
      contains("new"),
      reason: "The file is available in the browser too",
    );
  });

  testWidgets("a waveform is read again once its file arrives", (tester) async {
    talk.audio.missing.add(talk.voice.hash);
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await tester.openStudio(talk);
    await tester.pump();
    final asked = talk.audio.peaksAsked[talk.voice.hash] ?? 0;

    talk.audio.missing.clear();
    studio.seek(10.ms, sound: false);
    await tester.pump();
    await tester.pump();

    expect(
      talk.audio.peaksAsked[talk.voice.hash],
      greaterThan(asked),
      reason: "a waveform that could not be read should be read again",
    );
  });
}
