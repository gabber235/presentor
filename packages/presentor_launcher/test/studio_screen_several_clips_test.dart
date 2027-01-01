import "dart:ui" show PointerDeviceKind;

import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_selection.dart";
import "package:presentor_studio/presentor_studio.dart";

import "studio_talk.dart";

void main() {
  late ScreenTalk talk;

  setUp(() => talk = ScreenTalk());
  tearDown(() => talk.delete());

  group("several clips", () {
    StudioRows held() => StudioStore.read(talk.db, (store) => store.rows);

    /// The studio with only sounds at 1.2, 1.7 and 2.4 seconds.
    Future<(StudioController, List<PlacedClip>)> open(
      WidgetTester tester,
    ) async {
      final studio = await tester.openStudio(talk);
      if (studio.snapping) studio.toggleSnap();
      studio
        ..select(const SelectedClip("tick"))
        ..removePlacement();
      for (final at in [1200, 1700, 2400]) {
        studio.insert(talk.tick, ClipTrack.sound, at.ms);
      }
      studio.select(null);
      await tester.pumpAndSettle();
      return (
        studio,
        [
          for (final p in studio.timeline.clips)
            if (p.clip.track == ClipTrack.sound) p,
        ]..sort((a, b) => a.start.compareTo(b.start)),
      );
    }

    Finder block(PlacedClip placed) =>
        find.byKey(ValueKey("clip:${placed.clip.id}:${placed.key}"));

    List<Duration> starts(StudioController studio, List<PlacedClip> of) => [
      for (final p in of)
        studio.timeline.clips
            .firstWhere((now) => now.clip.id == p.clip.id)
            .start,
    ];

    Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    Future<void> shiftTap(WidgetTester tester, PlacedClip placed) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.tap(block(placed), kind: PointerDeviceKind.mouse);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
    }

    testWidgets("Shift and a click adds a clip and lets go of it", (
      tester,
    ) async {
      final (studio, sounds) = await open(tester);
      await tester.tap(block(sounds[0]), kind: PointerDeviceKind.mouse);
      await shiftTap(tester, sounds[1]);
      await shiftTap(tester, sounds[2]);
      expect(
        studio.placements.map((p) => p.clip.id),
        sounds.map((p) => p.clip.id),
        reason: "every clicked sound is selected",
      );
      expect(find.text("3 sounds"), findsOne, reason: "the panel counts them");

      await shiftTap(tester, sounds[0]);
      await shiftTap(tester, sounds[1]);
      expect(
        studio.selected,
        SelectedClip(sounds[2].clip.id),
        reason: "the one that is left is selected as any other",
      );
    });

    testWidgets("a drag of one moves them all as one edit", (tester) async {
      final (studio, sounds) = await open(tester);
      studio.selectPlacements(sounds.take(2));
      await tester.pumpAndSettle();
      final hand = await tester.startGesture(
        tester.getCenter(block(sounds[1])),
        kind: PointerDeviceKind.mouse,
      );
      await hand.moveBy(const Offset(20, 0));
      await hand.moveBy(const Offset(20, 0));
      await tester.pump();
      await hand.up();
      await tester.pumpAndSettle();
      expect(starts(studio, sounds), [
        1700.ms,
        2200.ms,
        2400.ms,
      ], reason: "40 pixels are half a second, for the selected ones only");
      expect(
        studio.placements,
        hasLength(2),
        reason: "they stay selected after the drag",
      );

      await press(tester, LogicalKeyboardKey.period);
      expect(starts(studio, sounds), [
        1710.ms,
        2210.ms,
        2400.ms,
      ], reason: "period nudges them together");
      await press(tester, LogicalKeyboardKey.keyZ);
      await press(tester, LogicalKeyboardKey.keyZ);
      expect(starts(studio, sounds), [
        1200.ms,
        1700.ms,
        2400.ms,
      ], reason: "one undo takes the whole drag back");
    });

    testWidgets("they keep their distance at the start of the talk", (
      tester,
    ) async {
      final (studio, sounds) = await open(tester);
      studio
        ..previewAll(studio.movedTogether(sounds, -(5.seconds)))
        ..commitPreview();
      await tester.pumpAndSettle();
      expect(starts(studio, sounds), [
        Duration.zero,
        500.ms,
        1200.ms,
      ], reason: "the first one stops them all at zero");
    });

    testWidgets("a clip that follows another of them moves once", (
      tester,
    ) async {
      final (studio, sounds) = await open(tester);
      studio
        ..selectPlacement(sounds[1])
        ..attach(
          studio
              .targets(sounds[1].clip)
              .firstWhere(
                (target) =>
                    target.key == StudioClip.attachedTo(sounds[0].clip.id),
              ),
        );
      await tester.pumpAndSettle();
      studio.selectPlacements([
        for (final p in studio.timeline.clips)
          if (sounds.any((sound) => sound.clip.id == p.clip.id)) p,
      ]);
      expect(studio.placements, hasLength(3), reason: "all three are chosen");
      studio.nudge(10);
      await tester.pumpAndSettle();
      expect(starts(studio, sounds), [
        1300.ms,
        1800.ms,
        2500.ms,
      ], reason: "the follower should not move twice as far");
    });

    testWidgets("Shift and a drag over empty tracks draws a box", (
      tester,
    ) async {
      final (studio, sounds) = await open(tester);
      final first = tester.getRect(block(sounds[0]));
      final second = tester.getRect(block(sounds[1]));
      final from = Offset(first.left - 6, first.top + 6);
      final hand = TestPointer(9, PointerDeviceKind.mouse);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendEventToBinding(hand.down(from));
      await tester.sendEventToBinding(hand.move(from + const Offset(20, 4)));
      await tester.sendEventToBinding(
        hand.move(Offset(second.left + 4, first.top + 20)),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey("studio_box")),
        findsOne,
        reason: "the box shows what it takes",
      );
      await tester.sendEventToBinding(hand.up());
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(studio.placements.map((p) => p.clip.id), [
        sounds[0].clip.id,
        sounds[1].clip.id,
      ], reason: "the box takes the sounds it touches");
      expect(
        find.byKey(const ValueKey("studio_box")),
        findsNothing,
        reason: "the box goes with the drag",
      );
    });

    testWidgets("Control and A takes the sounds of the marked range", (
      tester,
    ) async {
      final (studio, sounds) = await open(tester);
      studio.selectRange(1100.ms, 2.seconds);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(studio.placements.map((p) => p.clip.id), [
        sounds[0].clip.id,
        sounds[1].clip.id,
      ], reason: "only what starts in the range is taken");

      await press(tester, LogicalKeyboardKey.backspace);
      expect(
        held().layer.clips.map((clip) => clip.id),
        allOf(contains(sounds[2].clip.id), hasLength(2)),
        reason: "Backspace removes the two and nothing else",
      );
      await press(tester, LogicalKeyboardKey.keyZ);
      expect(
        held().layer.clips,
        hasLength(4),
        reason: "one undo brings both back",
      );
    });

    testWidgets("one remark leaves a note on each of them", (tester) async {
      final (studio, sounds) = await open(tester);
      Future<void> write(String text) async {
        await press(tester, LogicalKeyboardKey.keyM);
        await tester.enterText(find.byKey(const ValueKey("note_text")), text);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
      }

      studio.selectPlacement(sounds[2]);
      await write("longer");
      studio.selectPlacements(sounds.take(2));
      await write("too harsh");
      expect(
        [for (final note in held().notes) (note.id, note.clip, note.text)],
        [
          ("1", sounds[2].clip.id, "longer"),
          ("2", sounds[0].clip.id, "too harsh"),
          ("3", sounds[1].clip.id, "too harsh"),
        ],
        reason: "each sound has a note of its own with the same words",
      );

      await press(tester, LogicalKeyboardKey.keyM);
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey("note_text")))
            .controller!
            .text,
        "too harsh",
        reason: "the words they share can be written on",
      );
      await press(tester, LogicalKeyboardKey.escape);

      studio.selectPlacements(sounds);
      await write("and softer");
      expect(
        [for (final note in held().notes) note.text],
        [
          "longer\nand softer",
          "too harsh\nand softer",
          "too harsh\nand softer",
        ],
        reason: "words that differ are kept, with the new ones after them",
      );
      await press(tester, LogicalKeyboardKey.keyZ);
      expect(
        [for (final note in held().notes) note.text],
        ["longer", "too harsh", "too harsh"],
        reason: "one undo takes the remark off all of them",
      );
    });

    testWidgets("they are muted together", (tester) async {
      final (studio, sounds) = await open(tester);
      studio.selectPlacements(sounds);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey("clips_mute")));
      await tester.pumpAndSettle();
      expect(
        studio.placements.every((p) => p.clip.muted),
        isTrue,
        reason: "the button mutes every one",
      );
      expect(find.text("Unmute"), findsOne, reason: "and then lets them back");
    });
  });
}
