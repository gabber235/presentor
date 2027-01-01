import "dart:math";
import "dart:ui" show PointerDeviceKind;

import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_screen.dart";

import "studio_talk.dart";

void main() {
  late ScreenTalk talk;

  setUp(() => talk = ScreenTalk());
  tearDown(() => talk.delete());

  testWidgets("go to time and mark a range from the keyboard", (tester) async {
    final studio = await tester.openStudio(talk);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey("seek_time"));
    await tester.enterText(field, "00:00.450");
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(studio.playhead, 450.ms, reason: "The clock accepts a precise time");
    await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("studio_time")));
    await tester.pumpAndSettle();
    await tester.enterText(field, "1.2");
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyO);
    await tester.pumpAndSettle();
    expect(
      studio.range,
      (start: 450.ms, end: 1200.ms),
      reason: "I and O mark a range without pulling the head back to its start",
    );
    expect(
      studio.playhead,
      1200.ms,
      reason: "Typing seconds uses the same clock",
    );
    await tester.ensureVisible(find.text("voice").first);
    await tester.pumpAndSettle();
    await tester.tap(find.text("voice").first);
    await tester.pumpAndSettle();
    expect(
      studio.placement!.clip.track,
      ClipTrack.voice,
      reason: "At playhead selects the audible take",
    );
  });

  group("the rows of the timeline", () {
    Finder track(String name) => find.byKey(ValueKey("track:$name"));

    testWidgets("scroll up and down under the stages, and sideways in time", (
      tester,
    ) async {
      final studio = await tester.openStudio(talk);
      studio.setHold(orbitStage, 60.seconds);
      await tester.pump();
      final stage = find.byKey(const ValueKey("stage:Launch/intro"));
      final before = tester.getTopLeft(stage);
      final voice = tester.getTopLeft(track("Voice"));
      final music = tester.getTopLeft(track("Music"));

      await tester.wheel(const Offset(3, 30));
      expect(
        tester.getTopLeft(track("Voice")) - voice,
        const Offset(0, -30),
        reason: "scrolling down should bring up the tracks below",
      );
      expect(
        tester.getTopLeft(stage),
        before,
        reason: "the stages should stay, and a slight slant not move the time",
      );

      await tester.wheel(const Offset(0, 4000));
      final panel = tester.getRect(find.byType(StudioScreen));
      expect(
        tester.getRect(track("Music")).bottom,
        lessThan(panel.bottom),
        reason: "the last track should come wholly in sight",
      );
      expect(
        tester.getTopLeft(track("Music")).dy,
        lessThan(music.dy),
        reason: "it should have come up",
      );

      await tester.pump(1.seconds);
      final pad = await tester.createGesture(kind: PointerDeviceKind.trackpad);
      final at = tester.getCenter(stage);
      final rows = tester.getTopLeft(track("Music"));
      await pad.panZoomStart(at);
      await pad.panZoomUpdate(at, pan: const Offset(-40, 4));
      await pad.panZoomUpdate(at, pan: const Offset(-60, 30));
      await pad.panZoomEnd();
      await tester.pump();
      expect(
        tester.getTopLeft(stage).dx,
        closeTo(before.dx - 60, .01),
        reason: "two fingers sideways should move the time",
      );
      expect(
        tester.getTopLeft(track("Music")),
        rows,
        reason: "a gesture that began sideways should leave the rows alone",
      );
    });

    testWidgets("grow one at a time with Option, in place, and by hand", (
      tester,
    ) async {
      await tester.openStudio(talk);
      final sounds = tester.getRect(track("Sounds"));
      final voice = tester.getRect(track("Voice"));
      final at = Offset(voice.center.dx, voice.top + voice.height * .75);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.wheel(const Offset(0, -150), at: at);
      final grown = tester.getRect(track("Voice"));
      expect(
        grown.height,
        closeTo(voice.height * exp(.6), .01),
        reason: "Option and scrolling up should make the row taller",
      );
      expect(
        grown.top + grown.height * .75,
        closeTo(at.dy, .5),
        reason: "what lies under the pointer should stay under it",
      );
      expect(
        tester.getRect(track("Sounds")).height,
        sounds.height,
        reason: "the other tracks should keep their height",
      );
      final stages = tester.getRect(track("Stages"));
      await tester.wheel(const Offset(0, -150), at: stages.center);
      expect(
        tester.getRect(track("Stages")).height,
        greaterThan(stages.height * 1.5),
        reason: "the stages should grow too when they are pointed at",
      );
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);

      final grip = find.byKey(const ValueKey("grow:Stages"));
      await tester.tap(grip);
      await tester.pump(50.ms);
      await tester.tap(grip);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(track("Stages")).height,
        stages.height,
        reason: "a double tap on the grip should put the height back",
      );
      await tester.drag(
        grip,
        const Offset(0, 20),
        kind: PointerDeviceKind.touch,
        touchSlopY: 0,
      );
      await tester.pump(500.ms);
      expect(
        tester.getRect(track("Stages")).height,
        closeTo(stages.height + 20, 1),
        reason: "the grip should work without a keyboard",
      );
    });

    testWidgets("give each sound that overlaps a whole row, in sight", (
      tester,
    ) async {
      final studio = await tester.openStudio(talk);
      final one = tester.getSize(track("Sounds")).height;
      studio.insert(
        talk.voice,
        ClipTrack.sound,
        studio.placement?.start ?? 1.seconds,
      );
      await tester.pumpAndSettle();
      studio.insert(talk.voice, ClipTrack.sound, 1100.ms);
      await tester.pumpAndSettle();
      final block = tester.getRect(clipBlock(studio.placement!.clip.id));
      expect(
        block.height,
        one,
        reason: "a sound should not shrink when others play with it",
      );
      expect(
        tester.getRect(track("Beats")).bottom,
        lessThan(block.bottom),
        reason: "a sound just placed should be scrolled into sight",
      );
    });
  });

  testWidgets("dragging blank track space pans without seeking or editing", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    final stage = find.byKey(const ValueKey("stage:Launch/intro"));
    final pivot = tester.getCenter(stage);
    final pad = await tester.createGesture(kind: PointerDeviceKind.trackpad);
    await pad.panZoomStart(pivot);
    await pad.panZoomUpdate(pivot, scale: 3);
    await pad.panZoomEnd();
    await tester.pump();
    await tester.wheel(const Offset(0, 400));
    final origin = tester.getCenter(stage);
    final blank = tester.getCenter(find.byKey(const ValueKey("track:Music")));
    final head = studio.playhead;
    final selected = studio.selected;
    await tester.dragFrom(
      blank,
      const Offset(-75, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    expect(
      tester.getCenter(stage).dx,
      closeTo(origin.dx - 75, 1),
      reason: "Dragging left should reveal later material",
    );
    expect(
      studio.playhead,
      head,
      reason: "A pan should leave the playhead alone",
    );
    expect(
      studio.selected,
      selected,
      reason: "Panning should preserve selection",
    );
    expect(
      studio.canUndo,
      isFalse,
      reason: "A pan should leave the edit history unchanged",
    );
    await tester.dragFrom(
      blank,
      const Offset(75, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    expect(
      tester.getCenter(stage).dx,
      closeTo(origin.dx, 1),
      reason: "Dragging right should return to the original view",
    );
    await tester.tapAt(blank);
    await tester.pump();
    expect(
      studio.playhead,
      isNot(head),
      reason: "A click in the same lane should still seek",
    );
  });

  testWidgets("trackpad zoom stays under the pointer and panning never edits", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    final stage = find.byKey(const ValueKey("stage:Launch/intro"));
    final pivot = tester.getCenter(stage);
    final width = tester.getSize(stage).width;
    final pad = await tester.createGesture(kind: PointerDeviceKind.trackpad);
    await pad.panZoomStart(pivot);
    await pad.panZoomUpdate(pivot, scale: 2);
    await tester.pump();
    expect(
      tester.getSize(stage).width,
      closeTo(width * 2, 1),
      reason: "pinching should zoom the timeline",
    );
    expect(
      tester.getCenter(stage).dx,
      closeTo(pivot.dx, 1),
      reason: "the instant under the pointer stays fixed",
    );
    await pad.panZoomUpdate(pivot, scale: 2, pan: const Offset(-45, 0));
    await pad.panZoomEnd();
    await tester.pump();
    expect(
      tester.getCenter(stage).dx,
      closeTo(pivot.dx - 45, 1),
      reason: "the trackpad moves the timeline by its pan distance",
    );
    expect(
      studio.canUndo,
      isFalse,
      reason: "panning and zooming should never retime the stage",
    );
  });

  testWidgets("range handles keep the opposite edge and cancel cleanly", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    studio.selectRange(500.ms, 2.seconds);
    await tester.pump();
    final left = find.byKey(const ValueKey("range_start"));
    final right = find.byKey(const ValueKey("range_end"));
    await tester.drag(left, const Offset(40, 0));
    await tester.pump();
    expect(
      studio.range,
      (start: 1.seconds, end: 2.seconds),
      reason:
          "Dragging the left grip should preserve the end and the grab offset",
    );
    final gesture = await tester.startGesture(tester.getCenter(right));
    await gesture.moveBy(const Offset(-100, 0));
    await tester.pump();
    expect(
      studio.range!.end,
      1.seconds + 1.frames,
      reason: "Crossing the other edge should keep one frame selected",
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await gesture.up();
    await tester.pump();
    expect(studio.range, (
      start: 1.seconds,
      end: 2.seconds,
    ), reason: "Escape should restore the range before the second drag");
    await tester.drag(right, const Offset(-40, 0));
    await tester.pump();
    expect(studio.range, (
      start: 1.seconds,
      end: 1500.ms,
    ), reason: "Dragging the right grip should preserve the start");
  });

  testWidgets(
    "a plain ruler drag scrubs without marking or replacing a range",
    (tester) async {
      final studio = await tester.openStudio(talk);
      final ruler = tester.getRect(find.byKey(const ValueKey("studio_ruler")));
      await tester.dragFrom(
        ruler.centerLeft + const Offset(24, 0),
        const Offset(56, 0),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      expect(
        studio.playhead,
        1.seconds,
        reason: "The playhead should land under the pointer",
      );
      expect(
        studio.range,
        isNull,
        reason: "Scrubbing should not mark an interval",
      );
      studio.selectRange(200.ms, 1200.ms);
      await tester.pump();
      final before = studio.range;
      await tester.dragFrom(
        ruler.centerLeft + const Offset(55, 0),
        const Offset(65, 0),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      expect(
        studio.range,
        before,
        reason: "A previous selection should survive a scrub",
      );
    },
  );

  testWidgets("a ruler drag held at the edge scrolls a long talk and stops on "
      "release", (tester) async {
    final studio = await tester.openStudio(talk);
    studio.setHold(orbitStage, 60.seconds);
    await tester.pump();
    final ruler = tester.getRect(find.byKey(const ValueKey("studio_ruler")));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    final gesture = await tester.startGesture(
      ruler.centerLeft + const Offset(120, 0),
    );
    await gesture.moveTo(ruler.centerRight - const Offset(4, 0));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    final reached = studio.range!.end;
    await tester.pump(500.ms);
    await tester.pump(500.ms);
    expect(
      studio.range!.end,
      greaterThan(reached + 2.seconds),
      reason: "holding the pointer at the right edge should keep selecting",
    );
    expect(
      studio.range!.start,
      lessThan(reached),
      reason: "the anchor of the range should stay where the drag began",
    );
    await gesture.up();
    await tester.pump();
    final released = studio.range;
    await tester.pump(1.seconds);
    await tester.pumpAndSettle();
    expect(
      studio.range,
      released,
      reason: "nothing should scroll or select after the release",
    );
    expect(
      tester.binding.hasScheduledFrame,
      isFalse,
      reason: "the edge scroll should leave no ticker running",
    );
  });

  testWidgets("Escape abandons a ruler drag and keeps the old range", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    studio.setHold(orbitStage, 60.seconds);
    await tester.pump();
    studio
      ..selectRange(1.seconds, 2.seconds)
      ..seek(1500.ms, sound: false);
    await tester.pump();
    final ruler = tester.getRect(find.byKey(const ValueKey("studio_ruler")));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    final gesture = await tester.startGesture(
      ruler.centerLeft + const Offset(300, 0),
    );
    await gesture.moveBy(const Offset(120, 0));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(
      studio.range!.start,
      greaterThan(2.seconds),
      reason: "the drag should select a new range before it is abandoned",
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(studio.range, (
      start: 1.seconds,
      end: 2.seconds,
    ), reason: "Escape should bring back the range from before the drag");
    expect(
      studio.playhead,
      1500.ms,
      reason: "Escape should bring back the playhead from before the drag",
    );
    await gesture.moveBy(const Offset(60, 0));
    await tester.pump();
    expect(studio.range, (
      start: 1.seconds,
      end: 2.seconds,
    ), reason: "an abandoned drag should select nothing more");
    await gesture.up();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(
      studio.range,
      isNull,
      reason: "after the drag Escape should clear the range as before",
    );
  });

  testWidgets("a clip held at the edge keeps moving along a long talk, and "
      "only inside the tracks", (tester) async {
    final studio = await tester.openStudio(talk);
    studio.setHold(orbitStage, 60.seconds);
    await tester.pump();
    Duration start() =>
        studio.timeline.clips.firstWhere((p) => p.clip.id == "tick").start;
    final before = start();
    final ruler = tester.getRect(find.byKey(const ValueKey("studio_ruler")));
    final from = tester.getCenter(clipBlock("tick"));

    final outside = await tester.startGesture(from);
    await outside.moveTo(Offset(ruler.right - 4, ruler.top - 60));
    await tester.pump();
    final above = start();
    await tester.pump(500.ms);
    await tester.pump(500.ms);
    expect(
      start(),
      above,
      reason: "a pointer that left the timeline upward should not scroll it",
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await outside.up();
    await tester.pump();
    expect(start(), before, reason: "Escape should put the clip back");

    final gesture = await tester.startGesture(from);
    await gesture.moveTo(Offset(ruler.right - 4, from.dy));
    await tester.pump();
    final reached = start();
    await tester.pump(500.ms);
    await tester.pump(500.ms);
    expect(
      start(),
      greaterThan(reached + 2.seconds),
      reason: "holding the clip at the right edge should carry it on",
    );
    await gesture.up();
    await tester.pump();
    final dropped = start();
    await tester.pump(1.seconds);
    expect(
      start(),
      dropped,
      reason: "the clip should stay where it was released",
    );
    expect(
      studio.canUndo,
      isTrue,
      reason: "the whole scrolled move should be one undoable edit",
    );
    expect(
      tester.binding.hasScheduledFrame,
      isFalse,
      reason: "the edge scroll should leave no ticker running",
    );
  });
}
