import "dart:async";
import "dart:ui" show PointerDeviceKind;

import "package:flutter/gestures.dart" show kSecondaryButton;
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_screen.dart";
import "package:presentor_launcher/src/studio/studio_selection.dart";
import "package:presentor_studio/presentor_studio.dart";

import "studio_talk.dart";

void main() {
  late ScreenTalk talk;

  setUp(() => talk = ScreenTalk());
  tearDown(() => talk.delete());

  group("notes", () {
    Future<void> press(
      WidgetTester tester,
      LogicalKeyboardKey key, {
      bool shift = false,
    }) async {
      if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(key);
      if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      await tester.pump(300.ms);
    }

    Future<void> write(WidgetTester tester, String text) async {
      await press(tester, LogicalKeyboardKey.keyM);
      await tester.enterText(find.byKey(const ValueKey("note_text")), text);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.pump(300.ms);
    }

    StudioRows held() => StudioStore.read(talk.db, (store) => store.rows);

    /// Another process answers the note [id] with the library's whooshes.
    void answer(String id) {
      StudioStore.open(talk.db)
        ..update(
          (held) => held.rows.offering(
            held.rows.note(id)!,
            talk.whooshes,
            library: StudioStore.read(
              talk.libraryFile,
              (store) => store.library,
              schema: StudioSchema.library,
            ),
            audio: (sound) => "${talk.folder}/sounds/${sound.file}",
            reply: "Softer",
          ),
          folder: talk.folder,
        )
        ..close();
      talk.follow();
    }

    for (final (how, end, isKept)
        in <(String, Future<void> Function(WidgetTester), bool)>[
          (
            "Enter",
            (tester) =>
                tester.testTextInput.receiveAction(TextInputAction.done),
            true,
          ),
          (
            "a second Enter",
            (tester) async {
              await tester.testTextInput.receiveAction(TextInputAction.done);
              await tester.testTextInput.receiveAction(TextInputAction.done);
            },
            true,
          ),
          (
            "its button",
            (tester) => tester.tap(find.byKey(const ValueKey("note_save"))),
            true,
          ),
          (
            "a click beside it",
            (tester) => tester.tapAt(const Offset(5, 5)),
            true,
          ),
          (
            "Escape",
            (tester) => tester.sendKeyEvent(LogicalKeyboardKey.escape),
            false,
          ),
          ("Studio that closes", (_) async {}, true),
        ]) {
      for (final wait in [Duration.zero, 40.ms, 300.ms]) {
        testWidgets("a note ended by $how is ${isKept ? "saved once" : "gone"} "
            "when Studio closes ${wait.inMilliseconds} ms later", (
          tester,
        ) async {
          final studio = await tester.openStudio(talk);
          await press(tester, LogicalKeyboardKey.keyM);
          await tester.enterText(
            find.byKey(const ValueKey("note_text")),
            "a pop when it lands",
          );
          await end(tester);
          await tester.pump();
          await tester.pump(wait);
          expect(await studio.settle(), isTrue, reason: "All of it is known");
          expect(
            find.byType(StudioScreen),
            findsOneWidget,
            reason: "Only the note should go away",
          );
          await studio.close();
          await tester.pumpAndSettle();
          expect(
            [for (final note in held().notes) note.text],
            [if (isKept) "a pop when it lands"],
            reason: "It should end once, as the presenter ended it",
          );
        });
      }
    }

    testWidgets("words that are typed on a note stay with it when another one "
        "is shown", (tester) async {
      final studio = await tester.openStudio(talk);
      await write(tester, "softer");
      studio.seek(studio.playhead + 2.seconds, sound: false);
      await tester.pumpAndSettle();
      await write(tester, "later");
      studio.goToNote("1");
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey("note_words:1")),
        "much softer",
      );
      await tester.pump();
      studio.goToNote("2");
      await tester.pumpAndSettle();
      expect(
        {for (final note in held().notes) note.id: note.text},
        {"1": "much softer", "2": "later"},
        reason: "Nobody wrote on the second one",
      );
    });

    testWidgets("a note that is written when the studio closes is saved", (
      tester,
    ) async {
      final studio = await tester.openStudio(talk);
      await press(tester, LogicalKeyboardKey.keyM);
      await tester.enterText(
        find.byKey(const ValueKey("note_text")),
        "a pop when it lands",
      );
      await studio.close();
      await tester.pumpAndSettle();
      expect(
        [for (final note in held().notes) note.text],
        ["a pop when it lands"],
        reason: "Nobody gave it up",
      );
    });

    testWidgets("the words of a note that are changed when the studio closes "
        "are saved", (tester) async {
      final studio = await tester.openStudio(talk);
      await write(tester, "softer");
      studio.goToNote("1");
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey("note_words:1")),
        "much softer",
      );
      await tester.pump();
      await studio.close();
      await tester.pumpAndSettle();
      expect(
        [for (final note in held().notes) note.text],
        ["much softer"],
        reason: "Nobody gave them up",
      );
    });

    testWidgets("M while playing notes the moment and plays on", (
      tester,
    ) async {
      final studio = await tester.openStudio(talk);
      studio.seek(300.ms, sound: false);
      await press(tester, LogicalKeyboardKey.space);
      expect(studio.playing, isTrue, reason: "the talk should play");

      await press(tester, LogicalKeyboardKey.keyM);
      final at = studio.playhead;
      expect(studio.playing, isFalse, reason: "the talk waits for the note");
      await tester.enterText(
        find.byKey(const ValueKey("note_text")),
        "a pop when it lands",
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();

      expect(studio.playing, isTrue, reason: "it plays on once saved");
      await press(tester, LogicalKeyboardKey.space);
      final note = held().notes.single;
      expect(note.text, "a pop when it lands", reason: "the words are kept");
      expect(note.clip, isNull, reason: "nothing was selected");
      expect(
        studio.notes.single.start,
        at.inMilliseconds.ms,
        reason: "the note is where the playhead was",
      );
      expect(
        find.byKey(const ValueKey("note:1")),
        findsOne,
        reason: "the timeline shows the note",
      );
    });

    testWidgets("Escape leaves no note", (tester) async {
      await tester.openStudio(talk);
      await press(tester, LogicalKeyboardKey.keyM);
      await press(tester, LogicalKeyboardKey.escape);
      expect(
        find.byKey(const ValueKey("note_composer")),
        findsNothing,
        reason: "Escape closes the box",
      );
      expect(held().notes, isEmpty, reason: "nothing should be written");
      expect(
        find.byKey(const ValueKey("track:Notes")),
        findsNothing,
        reason: "without notes there is no row for them",
      );
    });

    testWidgets("M on a selected sound asks to replace it, once", (
      tester,
    ) async {
      final studio = await tester.openStudio(talk);
      studio.selectPlacement(
        studio.timeline.clips.firstWhere((p) => p.clip.id == "tick"),
      );
      await tester.pump();

      await write(tester, "");
      final empty = held().notes.single;
      expect(empty.clip, "tick", reason: "the note sticks to the sound");
      expect(empty.text, isNull, reason: "no words mean just replace it");

      await write(tester, "too dry");
      expect(
        held().notes.single.text,
        "too dry",
        reason: "a second remark on a sound goes on in its note",
      );

      studio.setClip(studio.selectedClip!.copyWith(offset: 400.ms));
      await tester.pump();
      expect(
        studio.notes.single.start,
        studio.placement!.start,
        reason: "the note moves along with its sound",
      );
    });

    testWidgets("the range counts only while the playhead is in it", (
      tester,
    ) async {
      final studio = await tester.openStudio(talk);
      studio.selectRange(200.ms, 900.ms);
      await write(tester, "rain here");
      final region = held().notes.single;
      expect(region.length, 700.ms, reason: "the note covers the range");
      expect(studio.notes.single.start, 200.ms, reason: "from its start");

      studio.seek(1200.ms, sound: false);
      await write(tester, "and here");
      final moment = held().notes.last;
      expect(moment.length, isNull, reason: "the playhead left the range");
      expect(
        studio.notes.last.start,
        1200.ms,
        reason: "the note is at the playhead",
      );
      expect(studio.range, (
        start: 200.ms,
        end: 900.ms,
      ), reason: "the range stays marked");
    });

    testWidgets("the last thing pointed at is what the note is about", (
      tester,
    ) async {
      final studio = await tester.openStudio(talk);
      final tick = studio.timeline.clips.firstWhere(
        (placed) => placed.clip.id == "tick",
      );
      studio
        ..selectRange(Duration.zero, 1.seconds)
        ..selectPlacement(tick);
      expect(
        (studio.noteSpot.sounds.singleOrNull, studio.noteSpot.range),
        (tick, null),
        reason: "a sound chosen outside the range goes before the range",
      );
      studio.turnToRange();
      expect(
        (studio.noteSpot.sounds.singleOrNull, studio.noteSpot.range),
        (null, (start: Duration.zero, end: 1.seconds)),
        reason: "a range marked away from the sound lets go of the sound",
      );
    });

    testWidgets("the box hangs from its spot and keeps words on a click away", (
      tester,
    ) async {
      final studio = await tester.openStudio(talk);
      studio.seek(1.seconds, sound: false);
      await press(tester, LogicalKeyboardKey.keyM);
      final box = tester.getRect(find.byKey(const ValueKey("note_composer")));
      final ruler = tester.getRect(find.byKey(const ValueKey("studio_ruler")));
      expect(
        box.bottom,
        lessThanOrEqualTo(ruler.top),
        reason: "the tracks stay in sight below it",
      );
      expect(
        box.left,
        lessThan(ruler.left + 80),
        reason: "it is over the moment it is about, a second in",
      );

      await tester.enterText(find.byKey(const ValueKey("note_text")), "a pop");
      await tester.tapAt(const Offset(790, 20));
      await tester.pump();
      await tester.pump(300.ms);
      expect(
        held().notes.single.text,
        "a pop",
        reason: "a click away should not lose what was written",
      );
    });

    void writeElsewhere(RowEdit edit) => StudioStore.open(talk.db)
      ..apply(StudioChange([edit]))
      ..close();

    testWidgets("a note never takes the place of one of another window", (
      tester,
    ) async {
      final studio = await tester.openStudio(talk);
      final theirs = StudioNote(id: "1", key: "Launch/intro", text: "theirs");
      writeElsewhere(RowEdit(StudioTable.notes, ["1"], theirs.toRow()));

      unawaited(studio.leaveNote(studio.noteSpot, "mine"));
      await tester.pump();

      expect(
        {for (final note in held().notes) note.id: note.text},
        {"1": "theirs", "2": "mine"},
        reason: "both windows left a note",
      );
      expect(
        studio.toast,
        "Note 2 saved",
        reason: "the number said should be the one the note got",
      );
    });

    testWidgets("words for a note keep what another window wrote in it", (
      tester,
    ) async {
      final studio = await tester.openStudio(talk);
      unawaited(studio.leaveNote(studio.noteSpot, "too loud"));
      await tester.pump();
      final note = studio.notes.single.note;
      writeElsewhere(
        RowEdit.noteChange(note, note.copyWith(text: () => "too long")),
      );

      unawaited(studio.setNoteText(note, "too late"));
      await tester.pump();

      expect(
        held().notes.single.text,
        "too long\ntoo late",
        reason: "neither remark should be lost",
      );

      writeElsewhere(RowEdit(StudioTable.notes, [note.id], null));
      unawaited(studio.setNoteText(note, "still too late"));
      await tester.pump();
      expect(
        [for (final note in held().notes) note.text],
        ["still too late"],
        reason: "words for a note that is gone become a note of their own",
      );
    });

    testWidgets("an edit of a sound someone else removed keeps both", (
      tester,
    ) async {
      final studio = await tester.openStudio(talk);
      writeElsewhere(RowEdit.clip("tick", null));

      studio
        ..select(const SelectedClip("tick"))
        ..setClip(studio.selectedClip!.copyWith(gain: -6));
      await tester.pump();

      expect(
        studio.layer.clips.singleWhere((clip) => clip.id == "tick").gain,
        -6,
        reason: "The sound should be there as it was made",
      );
      expect(
        (studio.toast, studio.conflicts.single.versions.last),
        ("1 new choice to make", null),
        reason: "Without it should be there to choose",
      );
    });

    testWidgets("the mouse on a note shows all it says", (tester) async {
      final studio = await tester.openStudio(talk);
      unawaited(
        studio.leaveNote(studio.noteSpot, "first remark\nand a second one"),
      );
      await tester.pump();
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(
        tester.getTopLeft(find.byKey(const ValueKey("note:1"))) +
            const Offset(10, 8),
      );
      await tester.pump();
      await tester.pump(400.ms);
      expect(
        find.text("first remark\nand a second one"),
        findsOne,
        reason: "the card holds every line of the note",
      );
    });

    /// Drags with the mouse from [from] by [dx], past every snap.
    Future<void> drag(WidgetTester tester, Offset from, double dx) async {
      final hand = await tester.startGesture(
        from,
        kind: PointerDeviceKind.mouse,
      );
      await hand.moveBy(Offset(dx / 2, 0));
      await hand.moveBy(Offset(dx / 2, 0));
      await tester.pump();
      await hand.up();
      await tester.pump();
      await tester.pump();
    }

    testWidgets("a note drags along the talk and by its edges", (tester) async {
      final studio = await tester.openStudio(talk);
      if (studio.snapping) studio.toggleSnap();
      studio.selectRange(200.ms, 1200.ms);
      await write(tester, "rain here");
      studio.clearRange();
      final note = find.byKey(const ValueKey("note:1"));

      await drag(tester, tester.getCenter(note), 80);
      expect(
        (studio.notes.single.start, studio.notes.single.end),
        (1200.ms, 2200.ms),
        reason: "80 pixels are a second and it stays as long",
      );
      expect(
        held().notes.single.length,
        1.seconds,
        reason: "the move is kept in the file",
      );

      await drag(
        tester,
        tester.getCenter(
          find.descendant(
            of: note,
            matching: find.byKey(const ValueKey("grip:out_ms")),
          ),
        ),
        40,
      );
      expect(
        (studio.notes.single.start, studio.notes.single.end),
        (1200.ms, 2700.ms),
        reason: "the right edge only changes the end",
      );
      await drag(
        tester,
        tester.getCenter(
          find.descendant(
            of: note,
            matching: find.byKey(const ValueKey("grip:in_ms")),
          ),
        ),
        -40,
      );
      expect(
        (studio.notes.single.start, studio.notes.single.end),
        (700.ms, 2700.ms),
        reason: "the left edge only changes the start",
      );

      await press(tester, LogicalKeyboardKey.period);
      expect(
        studio.notes.single.start,
        710.ms,
        reason: "period nudges a note as it does a clip",
      );
      await press(tester, LogicalKeyboardKey.keyZ);
      await press(tester, LogicalKeyboardKey.keyZ);
      expect(
        studio.notes.single.start,
        1200.ms,
        reason: "undo takes back one drag at a time",
      );
      await press(tester, LogicalKeyboardKey.backspace);
      expect(held().notes, isEmpty, reason: "Backspace removes the note");
    });

    testWidgets("a note on a moment gets a length and loses it again", (
      tester,
    ) async {
      final studio = await tester.openStudio(talk);
      if (studio.snapping) studio.toggleSnap();
      unawaited(
        studio.leaveNote((at: 300.ms, range: null, sounds: const []), "a pop"),
      );
      await tester.pump();
      final placed = studio.notes.single;
      studio
        ..preview(
          studio.noteSpanEdit(
            placed,
            start: placed.start,
            end: 900.ms,
            least: 50.ms,
          ),
        )
        ..commitPreview();
      await tester.pump();
      expect(held().notes.single.length, 600.ms, reason: "it covers a part");
      studio
        ..preview(
          studio.noteSpanEdit(
            studio.notes.single,
            start: placed.start,
            end: 320.ms,
            least: 50.ms,
          ),
        )
        ..commitPreview();
      await tester.pump();
      expect(
        held().notes.single.length,
        isNull,
        reason: "dragged all but shut it is about one moment again",
      );
    });

    testWidgets("a note leaves its sound only with words to say", (
      tester,
    ) async {
      final studio = await tester.openStudio(talk);
      studio.selectPlacement(
        studio.timeline.clips.firstWhere((p) => p.clip.id == "tick"),
      );
      await write(tester, "");
      RowEdit moved() => studio.moveNoteEdit(studio.notes.single, 300.ms);
      studio
        ..preview(moved())
        ..commitPreview();
      await tester.pump();
      expect(
        held().notes.single.clip,
        "tick",
        reason: "asking to replace nothing would say nothing",
      );

      unawaited(studio.setNoteText(studio.notes.single.note, "a pop"));
      await tester.pump();
      studio
        ..preview(moved())
        ..commitPreview();
      await tester.pump();
      expect(
        (held().notes.single.clip, studio.notes.single.start),
        (null, 300.ms),
        reason: "with words it can ask for a sound somewhere else",
      );
    });

    testWidgets("every row keeps its name once notes come in", (tester) async {
      await tester.openStudio(talk);
      await write(tester, "a pop");
      final named = [
        for (final name in ["Notes", "Stages", "Beats", "Voice"])
          tester.getTopLeft(find.text(name).last).dy,
      ];
      expect(
        named,
        [...named]..sort(),
        reason: "the names should be there, in the order of the rows",
      );
    });

    testWidgets("right drag marks a range and right click still opens a menu", (
      tester,
    ) async {
      final studio = await tester.openStudio(talk);
      final track = tester.getRect(find.byKey(const ValueKey("track:Voice")));
      final from = track.centerLeft + const Offset(16, 0);
      final drag = await tester.startGesture(
        from,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryButton,
      );
      await drag.moveBy(const Offset(20, 0));
      await drag.moveBy(const Offset(60, 0));
      await tester.pump();
      expect(
        studio.shown!.stage.start + studio.shown!.within,
        1200.ms,
        reason: "the slide shows the side that is dragged",
      );
      expect(
        studio.playhead,
        Duration.zero,
        reason: "the playhead stays where it was during the drag",
      );
      await drag.up();
      await tester.pump();
      expect(studio.range, (
        start: 200.ms,
        end: 1200.ms,
      ), reason: "80 pixels a second from 16 to 96 pixels");
      expect(
        (studio.playhead, studio.shown!.within),
        (Duration.zero, Duration.zero),
        reason: "letting go shows the playhead again, where it was",
      );
      expect(
        studio.noteSpot.range,
        studio.range,
        reason: "a note right after the drag is about what was marked",
      );
      studio.seek(1300.ms, sound: false);
      expect(
        studio.noteSpot.range,
        isNull,
        reason: "once the playhead moves elsewhere it is about that moment",
      );

      await tester.tapAt(
        tester.getCenter(find.byKey(const ValueKey("clip:tick:$driftBeat"))),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryButton,
      );
      await tester.pumpAndSettle();
      expect(
        find.text("Remove clip"),
        findsOne,
        reason: "a right click without a drag is for the menu",
      );
      expect(
        studio.range,
        isNotNull,
        reason: "opening the menu leaves the range",
      );
    });

    testWidgets("an answer is heard, swapped, and kept", (tester) async {
      talk.delete();
      talk = ScreenTalk(library: true);
      tester.view.physicalSize = const Size(1440, 900) * 3;
      addTearDown(tester.view.reset);
      final studio = await tester.openStudio(talk);
      studio.selectPlacement(
        studio.timeline.clips.firstWhere((p) => p.clip.id == "tick"),
      );
      await write(tester, "softer");
      studio.select(null);

      answer("1");
      await tester.pump();
      expect(
        studio.toast,
        "Note 1 has an answer to check",
        reason: "the presenter should hear of the answer",
      );
      await press(tester, LogicalKeyboardKey.keyM, shift: true);
      expect(
        studio.selected,
        const SelectedNote("1"),
        reason: "Shift M goes to the answer",
      );
      expect(studio.trying, isTrue, reason: "it plays with the slide");
      expect(find.text("Softer"), findsOne, reason: "the reply is shown");
      expect(
        studio.chosenFor(studio.selectedNote!),
        talk.whooshes.first,
        reason: "the best sound is in place already",
      );

      await tester.tap(
        find.byKey(ValueKey("note_choice:${talk.whooshes.last.name}")),
      );
      await tester.pump();
      await tester.pump();
      expect(
        studio.placement ?? studio.selectedNote!.sound!.sound,
        talk.whooshes.last,
        reason: "the runner up takes its place",
      );
      expect(studio.trying, isTrue, reason: "it plays right away");

      await tester.tap(find.byKey(const ValueKey("note_before")));
      await tester.pump();
      await tester.pump();
      expect(
        studio.selectedNote!.sound!.sound.name,
        "tick",
        reason: "the sound from before can be heard again",
      );

      await tester.tap(
        find.byKey(ValueKey("note_choice:${talk.whooshes.first.name}")),
      );
      await tester.pump();
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey("note_keep")));
      await tester.pump();
      expect(held().notes, isEmpty, reason: "a kept answer needs no note");
      expect(
        held().layer.clips.firstWhere((clip) => clip.id == "tick").played,
        talk.whooshes.first,
        reason: "the sound that was chosen stays",
      );

      await press(tester, LogicalKeyboardKey.keyZ);
      await tester.pump();
      expect(held().notes, hasLength(1), reason: "undo brings the note back");
      studio.stopPreview();
      await tester.pump(5.seconds);
    });

    testWidgets("an answer is sent back with what is wrong", (tester) async {
      talk.delete();
      talk = ScreenTalk(library: true);
      tester.view.physicalSize = const Size(1440, 900) * 3;
      addTearDown(tester.view.reset);
      final studio = await tester.openStudio(talk);
      studio.selectPlacement(
        studio.timeline.clips.firstWhere((p) => p.clip.id == "tick"),
      );
      await write(tester, "softer");
      answer("1");
      await tester.pump();
      studio.goToNote("1");
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey("note_back")));
      await tester.pump(300.ms);
      await tester.enterText(
        find.byKey(const ValueKey("note_text")),
        "still too loud",
      );
      await tester.tap(find.byKey(const ValueKey("note_save")));
      await tester.pump();
      await tester.pump(300.ms);

      final note = held().notes.single;
      expect(note.state, NoteState.open, reason: "it waits for an answer");
      expect(
        note.text,
        "softer\nstill too loud",
        reason: "the new remark comes after the first",
      );
      expect(note.sounds, hasLength(2), reason: "what was offered is known");
      await tester.pump(5.seconds);
    });
  });
}
