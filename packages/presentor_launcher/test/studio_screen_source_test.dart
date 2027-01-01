import "dart:ui" show PointerDeviceKind;

import "package:flutter/rendering.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_selection.dart";
import "package:presentor_launcher/src/studio/studio_time.dart";
import "package:presentor_studio/presentor_studio.dart";

import "studio_talk.dart";

void main() {
  late ScreenTalk talk;

  setUp(() => talk = ScreenTalk());
  tearDown(() => talk.delete());

  testWidgets(
    "source view protects the clip and uses source time for seeking",
    (tester) async {
      final studio = await tester.openStudio(talk);
      studio.select(const SelectedClip("Launch/intro"));
      studio.setClip(
        studio.selectedClip!.copyWith(
          cutIn: () => 400.ms,
          cutOut: () => 900.ms,
        ),
      );
      studio.openWaveform(at: 100.ms);
      await tester.pumpAndSettle();
      expect(
        find.text("Source  00:00.500"),
        findsOneWidget,
        reason: "The clock matches the source ruler, including the cut",
      );
      expect(
        find.byKey(const ValueKey("inspector_offset")),
        findsNothing,
        reason: "The waveform edits samples and keeps placement fixed",
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(
        studio.waveform,
        isNotNull,
        reason: "Backspace or Delete must not silently remove a recording",
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
      await tester.pumpAndSettle();
      final field = find.byKey(const ValueKey("seek_time"));
      await tester.enterText(field, "0.65");
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(
        studio.playhead,
        250.ms,
        reason: "650 ms in the source is 250 ms on the talk clock",
      );
      final p = studio.placement!;
      studio.preview(studio.sourceEdit(p, -300.ms, ClipField.cutIn));
      expect(
        studio.placement!.start,
        Duration.zero,
        reason: "Revealing previous samples cannot push the start before zero",
      );
      studio.preview(null);
      await tester.sendKeyEvent(LogicalKeyboardKey.period);
      await tester.pump();
      expect(
        studio.selectedClip!.cutIn,
        390.ms,
        reason: "Nudging in source view slips the waveform",
      );
      expect(
        studio.placement!.start,
        Duration.zero,
        reason: "Slipping leaves placement untouched",
      );
    },
  );

  testWidgets("a cut dragged in the waveform keeps the one someone else made", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    studio
      ..select(const SelectedClip("Launch/intro"))
      ..setClip(
        studio.selectedClip!.copyWith(
          cutIn: () => 400.ms,
          cutOut: () => 900.ms,
        ),
      )
      ..openWaveform(at: 100.ms);
    await tester.pumpAndSettle();
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey("source_view"))),
      kind: PointerDeviceKind.mouse,
    );
    for (var i = 0; i < 3; i++) {
      await gesture.moveBy(const Offset(-15, 0));
      await tester.pump();
    }
    final shown = studio.selectedClip!.cutIn;
    expect(shown, isNot(400.ms), reason: "The drag should slip the cut");
    StudioStore.open(talk.db)
      ..apply(
        StudioChange([
          RowEdit.clipFields(
            studio.layer.clips
                .singleWhere((clip) => clip.id == "Launch/intro")
                .withValues({ClipField.cutIn: 123.ms}),
            {ClipField.cutIn},
          ),
        ]),
      )
      ..close();
    talk.follow();
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(
      studio.selectedClip!.cutIn,
      shown,
      reason: "The cut should be where it was let go",
    );
    expect(
      StudioStore.read(
        talk.db,
        (store) => store.conflicts,
      ).firstWhere((one) => one.column == ClipField.cutIn.columnName).versions,
      [shown!.inMilliseconds, 123],
      reason: "Both cuts should be there to choose",
    );
  });

  testWidgets("manual split in the source keeps the editor and return time", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    studio
      ..select(const SelectedClip("Launch/intro"))
      ..seek(200.ms, sound: false)
      ..openWaveform(at: 600.ms)
      ..split();
    await tester.pumpAndSettle();
    expect(
      studio.waveform?.start,
      600.ms,
      reason: "The editor follows the right piece at the cut",
    );
    expect(studio.playhead, 600.ms, reason: "The source head stays on the cut");
    studio.closeWaveform();
    expect(
      studio.playhead,
      200.ms,
      reason: "Back restores the previous talk time",
    );
  });

  testWidgets("trackpad movement over the waveform cannot edit a take", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    studio.select(const SelectedClip("Launch/intro"));
    final original = studio.selectedClip!;
    studio.openWaveform();
    await tester.pumpAndSettle();
    final pad = await tester.createGesture(kind: PointerDeviceKind.trackpad);
    final at = tester.getCenter(find.byKey(const ValueKey("source_view")));
    await pad.panZoomStart(at);
    await pad.panZoomUpdate(at, pan: const Offset(50, 0));
    await pad.panZoomEnd();
    await tester.pumpAndSettle();
    expect(
      studio.selectedClip,
      original,
      reason: "Navigating the waveform cannot change the recording",
    );
    expect(
      studio.canUndo,
      isFalse,
      reason: "A scroll must not create even a no-op source edit",
    );
  });

  testWidgets(
    "lifting a range edits one take and preserves every other clock",
    (tester) async {
      final studio = await tester.openStudio(talk);
      studio.insert(talk.voice, ClipTrack.narration, 100.ms);
      final original = studio.placement!;
      studio.selectRange(400.ms, 800.ms);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      final takes = studio.timeline.clips.where(
        (p) => p.clip.track == ClipTrack.narration,
      );
      expect(takes.map((p) => (p.start, p.end)), [
        (100.ms, 400.ms),
        (800.ms, 1600.ms),
      ], reason: "Lifting leaves a gap exactly the length of the range");
      expect(
        takes.last.from,
        700.ms,
        reason: "The tail keeps its sync with the original source",
      );
      expect(
        studio.voiceOf("Launch/intro"),
        isNotNull,
        reason: "Other audio under the range remains unchanged",
      );
      await studio.undo();
      await tester.pumpAndSettle();
      expect(
        studio.layer.clips,
        contains(original.clip),
        reason: "One undo restores the entire recording",
      );
    },
  );

  testWidgets(
    "source editing replaces the tracks and restores the talk clock",
    (tester) async {
      final studio = await tester.openStudio(talk);
      studio.seek(300.ms, sound: false);
      await tester.pump();
      final block = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith("clip:Launch/intro:"),
      );
      final ruler = find.byKey(const ValueKey("studio_ruler"));
      final top = tester.getTopLeft(ruler).dy;
      await tester.tap(block);
      await tester.pump(80.ms);
      await tester.tap(block);
      await tester.pump();
      final source = find.byKey(const ValueKey("source_view"));
      expect(
        ruler,
        findsNothing,
        reason: "source editing uses the timeline panel",
      );
      expect(
        tester.getTopLeft(source).dy,
        top,
        reason: "the preview should keep its height",
      );
      await tester.dragFrom(
        tester.getTopLeft(source) +
            Offset(16 + (tester.getSize(source).width - 32) / 12, 100),
        const Offset(50, 0),
      );
      await tester.pump();
      final trim = studio.selectedClip!;
      expect(
        trim.offset,
        greaterThan(Duration.zero),
        reason: "trimming the left edge preserves sample alignment",
      );
      await tester.drag(source, const Offset(25, 0));
      await tester.pump();
      final slipped = studio.selectedClip!;
      expect(
        slipped.offset,
        trim.offset,
        reason: "slipping leaves placement unchanged",
      );
      expect(
        slipped.cutIn,
        lessThan(trim.cutIn!),
        reason: "dragging right reveals earlier audio",
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(
        studio.playhead,
        300.ms,
        reason: "Escape restores the talk playhead",
      );
      expect(ruler, findsOneWidget, reason: "Escape restores the tracks");
      await studio.undo();
      expect(
        studio.selectedClip,
        trim,
        reason: "one undo reverses only the slip",
      );
    },
  );

  testWidgets("the zoomed waveform follows a seek beyond its window", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    studio
      ..select(const SelectedClip("Launch/intro"))
      ..openWaveform(at: 200.ms);
    await tester.pumpAndSettle();
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byTooltip("Zoom into source"));
      await tester.pumpAndSettle();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pumpAndSettle();
    final cursor = tester.getCenter(
      find.byKey(const ValueKey("source_cursor")),
    );
    expect(
      tester
          .getRect(find.byKey(const ValueKey("source_view")))
          .contains(cursor),
      isTrue,
      reason:
          "Going to the end should reveal the edit point without resetting zoom",
    );
  });

  testWidgets("slipping a zoomed clip keeps both trim handles anchored", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    studio.select(const SelectedClip("Launch/intro"));
    studio.setClip(
      studio.selectedClip!.copyWith(cutIn: () => 400.ms, cutOut: () => 900.ms),
    );
    studio.openWaveform();
    await tester.pumpAndSettle();
    final ruler = find.byKey(const ValueKey("source_ruler"));
    final left = find.byKey(const ValueKey("source_in"));
    final right = find.byKey(const ValueKey("source_out"));
    await tester.tap(ruler);
    await tester.pump();
    expect(
      (studio.playhead - studio.placement!.start - 250.ms).abs(),
      lessThan(1.ms),
      reason: "A short cut should open centered with a little context",
    );
    await tester.tap(find.byTooltip("Zoom into source"));
    await tester.pumpAndSettle();
    final a = tester.getCenter(left).dx;
    final b = tester.getCenter(right).dx;
    await tester.drag(
      find.byKey(const ValueKey("source_view")),
      const Offset(45, 0),
    );
    await tester.pumpAndSettle();
    expect(
      studio.selectedClip!.cutIn,
      lessThan(400.ms),
      reason: "A rightward slip should bring earlier samples into view",
    );
    expect(
      tester.getCenter(left).dx,
      closeTo(a, .01),
      reason: "The in point stays fixed on screen during slip",
    );
    expect(
      tester.getCenter(right).dx,
      closeTo(b, .01),
      reason: "The out point stays fixed on screen during slip",
    );
    await tester.tap(find.byTooltip("Fit source"));
    await tester.pumpAndSettle();
    expect(
      tester.getCenter(right).dx - tester.getCenter(left).dx,
      lessThan(tester.getSize(ruler).width / 3),
      reason: "Fit source reveals the rest of the original recording",
    );
  });

  testWidgets("leaving a trim field keeps its time, and Escape does not", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await tester.openStudio(talk);
    studio
      ..select(const SelectedClip("Launch/intro"))
      ..openWaveform();
    await tester.pumpAndSettle();
    final field = find.descendant(
      of: find.byKey(const ValueKey("inspector_in")),
      matching: find.byType(TextField),
    );
    String displayed() => tester.widget<TextField>(field).controller!.text;
    final original = displayed();
    await tester.enterText(field, "320ms");
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(
      displayed(),
      original,
      reason: "Escape discards the draft without leaving the source view",
    );
    await tester.enterText(field, "oops");
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(
      displayed(),
      "oops",
      reason: "An invalid entry stays available for correction",
    );
    await tester.tapAt(const Offset(400, 200));
    await tester.pumpAndSettle();
    expect(
      (
        displayed(),
        tester.widget<TextField>(field).decoration!.errorText == null,
        studio.selectedClip!.cutIn,
      ),
      ("oops", false, null),
      reason: "a time that does not read should stay, saying why it is no time",
    );
    expect(
      tester
          .renderObject<RenderParagraph>(
            find.descendant(
              of: field,
              matching: find.textContaining("Try 1.5s"),
            ),
          )
          .didExceedMaxLines,
      isFalse,
      reason: "how to write a time should be readable to its end",
    );
    await tester.tap(field);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(
      displayed(),
      original,
      reason: "Escape should put the time in effect back",
    );
    for (final (typed, leave) in [
      ("320ms", () => tester.tapAt(const Offset(400, 200))),
      ("340ms", () => tester.sendKeyEvent(LogicalKeyboardKey.tab)),
    ]) {
      await tester.tap(field);
      await tester.enterText(field, typed);
      await leave();
      await tester.pumpAndSettle();
      expect(
        displayed(),
        studioTime(StudioValue.duration.parse(typed) as Duration),
        reason: "leaving the field should keep the typed time",
      );
    }
    expect(
      studio.selectedClip!.cutIn,
      340.ms,
      reason: "the clip should play from the time that shows",
    );
  });
}
