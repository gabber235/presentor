import "dart:ui" show PointerDeviceKind;

import "package:flutter/gestures.dart" show kSecondaryButton;
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_screen.dart";
import "package:presentor_launcher/src/studio/studio_selection.dart";

import "studio_talk.dart";

void main() {
  late ScreenTalk talk;

  setUp(() => talk = ScreenTalk());
  tearDown(() => talk.delete());

  testWidgets("placement search accepts a time and the fixed clock", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    for (var i = 0; i < 9; i++) {
      studio.insert(talk.tick, ClipTrack.sound, (100 * i).ms);
    }
    await tester.pumpAndSettle();
    studio.select(const SelectedClip("tick"));
    await tester.pumpAndSettle();
    final position = studio.placement!.start;
    await tester.tap(find.byKey(const ValueKey("placement")));
    await tester.pumpAndSettle();
    final search = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(search, "00:00.500");
    await tester.pumpAndSettle();
    expect(
      find.textContaining("tick · 00:00.500"),
      findsOneWidget,
      reason: "The time separates uses of the same recording",
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(
      studio.placement!.clip.parentId,
      isNotNull,
      reason: "Enter attaches the selected effect to the result",
    );
    expect(
      studio.placement!.start,
      position,
      reason: "Choosing a target must not move the clip",
    );
  });

  testWidgets("gain accepts a precise value and returns focus to shortcuts", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    studio.select(const SelectedClip("tick"));
    await tester.pumpAndSettle();
    String shown(double decibels) =>
        "${decibels.toStringAsFixed(1).replaceFirst("-", "−")} dB";
    final level = studio.placement!.level;
    expect(
      find.text(shown(level)),
      findsOneWidget,
      reason: "An effect nobody changed should show the level it is heard at",
    );
    expect(
      tester.widget<Slider>(find.byKey(const ValueKey("inspector_gain"))).value,
      closeTo(level, 1e-9),
      reason: "The slider should stand at the level that is heard",
    );
    await tester.tap(find.text(shown(level)));
    await tester.pumpAndSettle();
    await tester.enterText(typedIn("Volume"), "${level - 7.3}");
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(
      studio.placement!.clip.gain,
      -7.3,
      reason: "Numeric entry supports steps smaller than the slider",
    );
    expect(
      find.text(shown(level - 7.3)),
      findsOneWidget,
      reason: "The readout should follow the change",
    );
    await tester.tap(find.byTooltip("Back to automatic"));
    await tester.pumpAndSettle();
    expect(
      studio.placement!.clip.gain,
      0,
      reason: "Reset should leave the effect at its automatic level",
    );
    await studio.undo();
    await tester.pumpAndSettle();
    expect(
      studio.placement!.clip.gain,
      -7.3,
      reason: "Undo should restore the precise gain",
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(
      studio.playing,
      isTrue,
      reason: "Space resumes playback after submitting",
    );
    studio.togglePlay();
  });

  testWidgets("a clip fades by the dots at its corners and by typing", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await tester.openStudio(talk);
    studio
      ..toggleSnap()
      ..insert(talk.voice, ClipTrack.music, Duration.zero);
    await tester.pumpAndSettle();
    final id = studio.placement!.clip.id;
    final fadeIn = find.descendant(
      of: clipBlock(id),
      matching: find.byKey(const ValueKey("fade_in_ms")),
    );
    StudioClip saved() => talk.read().clips.singleWhere((c) => c.id == id);

    final drag = await tester.startGesture(tester.getCenter(fadeIn));
    await drag.moveBy(const Offset(40, 0));
    await tester.pump();
    await tester.pump();
    expect(
      studio.placement!.fadeIn,
      500.ms,
      reason: "the fade should follow the dot, 80 pixels a second",
    );
    expect(
      saved().fadeIn,
      Duration.zero,
      reason: "the drag should be saved only once it is let go",
    );
    await drag.up();
    await tester.pumpAndSettle();
    expect(saved().fadeIn, 500.ms, reason: "letting go should save the fade");
    expect(
      studio.placement!.start,
      Duration.zero,
      reason: "a fade should leave the clip where it is",
    );

    final typed = find.descendant(
      of: find.byKey(const ValueKey("inspector_fade_out")),
      matching: find.byType(TextField),
    );
    await tester.enterText(typed, "60");
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(
      saved().fadeOut,
      studio.placement!.played - 500.ms,
      reason: "a fade out should take no more than the fade in leaves",
    );
    await tester.enterText(typed, "0.3 s");
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(saved().fadeOut, 300.ms, reason: "plain seconds should be read");

    await tester.dragFrom(tester.getCenter(fadeIn), const Offset(-38, 0));
    await tester.pumpAndSettle();
    expect(
      saved().fadeIn,
      Duration.zero,
      reason: "a dot all but back at the side should take the fade away",
    );

    studio
      ..setClip(studio.placement!.clip.copyWith(fadeIn: 200.ms))
      ..seek(700.ms, sound: false)
      ..split();
    await tester.pumpAndSettle();
    final parts = [
      for (final p in studio.timeline.clips)
        if (p.clip.track == ClipTrack.music) p,
    ]..sort((a, b) => a.start.compareTo(b.start));
    expect(
      [for (final p in parts) (p.fadeIn, p.fadeOut)],
      [(200.ms, Duration.zero), (Duration.zero, 300.ms)],
      reason: "a split should keep each fade at the end it was on",
    );
  });

  testWidgets("a slowed sound keeps its speed when it is split or lifted", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    studio.insert(talk.voice, ClipTrack.sound, Duration.zero);
    await tester.pumpAndSettle();
    final whole = studio.placement!;
    studio.setSpeed(whole, .5);
    await tester.pumpAndSettle();
    final slow = studio.placement!;
    expect(slow.stretch, .5, reason: "the sound should play at half speed");
    final id = slow.clip.id;
    final others = {
      for (final p in studio.timeline.clips)
        if (p.clip.id != id) p.clip.id,
    };
    final middle = slow.start + (slow.end - slow.start) * .75;
    final source = slow.sourceAt(middle);

    studio
      ..seek(middle, sound: false)
      ..split();
    await tester.pumpAndSettle();
    List<PlacedClip> parts() => [
      for (final p in studio.timeline.clips)
        if (!others.contains(p.clip.id)) p,
    ]..sort((a, b) => a.start.compareTo(b.start));
    expect(
      [for (final p in parts()) p.stretch],
      [closeTo(.5, .01), closeTo(.5, .01)],
      reason: "both pieces should play as fast as the whole did",
    );
    expect(
      [
        (parts().first.end - parts().last.start).inMilliseconds.abs(),
        (parts().last.end - slow.end).inMilliseconds.abs(),
        (parts().last.part.start - source).inMilliseconds.abs(),
      ],
      everyElement(lessThan(5)),
      reason: "the pieces should meet where the sound was split",
    );

    final last = parts().last;
    studio
      ..selectPlacement(last)
      ..selectRange(last.start, last.start + 100.ms)
      ..lift();
    await tester.pumpAndSettle();
    final left = parts().last;
    expect(
      [
        (left.start - last.start - 100.ms).inMilliseconds.abs(),
        (left.end - last.end).inMilliseconds.abs(),
        (left.part.start - last.sourceAt(last.start + 100.ms)).inMilliseconds
            .abs(),
      ],
      everyElement(lessThan(5)),
      reason: "what is left should play where and as fast as it did",
    );
  });

  testWidgets("a sideways preview followed by a lane change moves only once", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    studio
      ..toggleSnap()
      ..insert(talk.voice, ClipTrack.narration, 200.ms);
    await tester.pumpAndSettle();
    final block = clipBlock(studio.placement!.clip.id);
    final start = tester.getCenter(block);
    final drag = await tester.startGesture(start);
    await drag.moveBy(const Offset(80, 0));
    await tester.pump();
    await tester.pump();
    final preview = studio.placement!.start;
    expect(
      preview,
      1200.ms,
      reason: "The initial horizontal drag previews one second of motion",
    );
    final target = tester.getCenter(find.byKey(const ValueKey("track:Music")));
    await drag.moveTo(Offset(start.dx + 80, target.dy));
    await drag.up();
    await tester.pumpAndSettle();
    expect(
      studio.placement!.start,
      preview,
      reason: "Changing lanes must not apply the horizontal distance twice",
    );
    expect(
      studio.placement!.clip.track,
      ClipTrack.music,
      reason: "The lane change commits on release",
    );
  });

  testWidgets(
    "lifting the visible tail of a music handover leaves no extra piece",
    (tester) async {
      final studio = await tester.openStudio(talk);
      studio.insert(talk.voice, ClipTrack.music, Duration.zero);
      final first = studio.placement!;
      studio.insert(talk.voice, ClipTrack.music, 500.ms);
      await tester.pumpAndSettle();
      studio.selectPlacement(first);
      final end = studio.placement!.end;
      expect(
        end,
        800.ms,
        reason: "The earlier piece ends after the handover fade",
      );
      studio
        ..selectRange(400.ms, end)
        ..lift();
      await tester.pumpAndSettle();
      expect(
        studio.placement!.end,
        400.ms,
        reason: "The selected visible end is trimmed",
      );
      expect(
        studio.layer.clips.where((c) => c.track == ClipTrack.music),
        hasLength(2),
        reason: "The hidden part must not take over again",
      );
    },
  );

  for (final (way, name, track) in [
    ("the menu", "Voice", ClipTrack.narration),
    ("a drag", "Sounds", ClipTrack.sound),
  ]) {
    testWidgets("looping music that stops at a key leaves Music by $way", (
      tester,
    ) async {
      final studio = await tester.openStudio(talk);
      final stop = studio.timeline.stages.last;
      studio.insert(talk.voice, ClipTrack.music, stop.start - 300.ms);
      await tester.pumpAndSettle();
      final id = studio.placement!.clip.id;
      studio.setClip(
        studio.placement!.clip.copyWith(
          loop: true,
          until: () => stop.key,
          handover: 100.ms,
        ),
      );
      await tester.pumpAndSettle();
      final music = studio.placement!;
      expect(
        music.fadeAt,
        isNotNull,
        reason: "the music should stop at the key before its sound ends",
      );
      if (way == "the menu") {
        await tester.tap(clipBlock(id), buttons: kSecondaryButton);
        await tester.pumpAndSettle();
        await tester.tap(find.text("Move to $name"));
      } else {
        final lane = tester.getCenter(find.byKey(ValueKey("track:$name")));
        await tester.drag(
          clipBlock(id),
          Offset(0, lane.dy - tester.getCenter(clipBlock(id)).dy),
        );
      }
      await tester.pumpAndSettle();
      final moved = studio.placement!;
      expect(moved.clip.track, track, reason: "it should be on the new track");
      expect(
        (moved.clip.loop, moved.clip.until),
        (false, null),
        reason: "only music loops or stops at a key",
      );
      expect(
        (moved.start, moved.end),
        (music.start, music.end),
        reason: "it should be heard exactly when it was",
      );
      expect(
        moved.end - moved.fadeOut,
        music.fadeAt,
        reason: "it should fade out from the key it stopped at",
      );
      expect(
        talk.read().clips.firstWhere((clip) => clip.id == id).track,
        track,
        reason: "the move should be in the studio file",
      );
    });
  }

  testWidgets("a vertical drag changes tracks and leaves the timing alone", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    final before = studio.timeline.clips.firstWhere((p) => p.clip.id == "tick");
    final tick = clipBlock("tick");
    final dy =
        tester.getCenter(find.byKey(const ValueKey("track:Voice"))).dy -
        tester.getCenter(tick).dy;
    await tester.drag(tick, Offset(0, dy));
    await tester.pumpAndSettle();
    final moved = studio.placement!;
    expect(
      moved.clip.track,
      ClipTrack.narration,
      reason: "Voice accepts continuous narration",
    );
    expect(
      moved.start,
      before.start,
      reason: "A vertical move never snaps sideways",
    );
    expect(moved.key, before.key, reason: "The cue stays attached");
    expect(moved.sound, before.sound, reason: "Moving reuses the source");
    expect(
      talk.read().clips.firstWhere((c) => c.id == "tick").track,
      ClipTrack.narration,
      reason: "The new track must persist in the studio file",
    );
    await studio.undo();
    await tester.pumpAndSettle();
    expect(
      studio.placement!.clip,
      before.clip,
      reason: "One undo restores all fields",
    );
  });

  testWidgets(
    "a manual narration cut follows its source and keeps children in sync",
    (tester) async {
      final studio = await tester.openStudio(talk);
      final length = studio.timeline.length;
      studio.insert(talk.voice, ClipTrack.narration, 100.ms);
      final id = studio.selectedClip!.id;
      studio.setClip(
        studio.layer.clips
            .firstWhere((c) => c.id == "tick")
            .copyWith(key: StudioClip.attachedTo(id), offset: 910.ms),
      );
      studio.seek(600.ms, sound: false);
      await tester.pumpAndSettle();
      expect(
        studio.timeline.length,
        length,
        reason: "Inserting narration leaves stage holds alone",
      );
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pumpAndSettle();
      final right = studio.placement!;
      final left = studio.timeline.clips.firstWhere((p) => p.clip.id == id);
      final child = studio.timeline.clips.firstWhere(
        (p) => p.clip.id == "tick",
      );
      expect(
        right.start,
        600.ms,
        reason: "The right half begins exactly at the cursor",
      );
      expect(
        left.end,
        right.start,
        reason: "Playback is continuous across the cut",
      );
      expect(
        right.from,
        500.ms,
        reason: "The right half starts within the same recording",
      );
      expect(
        child.clip.parentId,
        right.clip.id,
        reason: "A later sound follows the right half",
      );
      expect(
        child.start,
        1010.ms,
        reason: "A split never shifts attached sounds",
      );
      expect(
        studio.assets,
        hasLength(2),
        reason: "The cut does not duplicate any source",
      );
      expect(
        tester
            .getRect(clipBlock(id))
            .overlaps(tester.getRect(clipBlock("Launch/intro"))),
        isFalse,
        reason: "Both overlapping recordings must be reachable",
      );
      studio.removePlacement();
      await tester.pumpAndSettle();
      expect(
        studio.timeline.clips.firstWhere((p) => p.clip.id == "tick").start,
        child.start,
        reason: "Removing the parent keeps the child audible at the same time",
      );
      await studio.undo();
      await studio.undo();
      await tester.pumpAndSettle();
      expect(
        studio.layer.clips.firstWhere((c) => c.id == "tick").parentId,
        id,
        reason: "Undoing the cut also restores the original attachment",
      );
      expect(
        studio.layer.clips,
        hasLength(3),
        reason: "The right piece is removed on undo",
      );
    },
  );

  testWidgets("Delete with a disjoint range leaves the selected clip intact", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    studio.insert(talk.tick, ClipTrack.sound, Duration.zero);
    final original = studio.placement!.clip;
    studio.selectRange(400.ms, 800.ms);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();
    expect(
      studio.layer.clips,
      contains(original),
      reason: "A range outside a clip never deletes the whole clip",
    );
  });

  testWidgets("muting keeps an editable placement out of playback", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    await tester.tap(clipBlock("tick"), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text("Mute"));
    await tester.pumpAndSettle();
    expect(
      clipBlock("tick"),
      findsOneWidget,
      reason: "A muted clip stays visible",
    );
    final p = studio.placement!;
    expect(p.clip.muted, isTrue, reason: "The mute survives a database write");
    expect([p].mixFrom(p.start), isEmpty, reason: "Muting silences playback");
    studio.listen();
    await tester.pump();
    expect(
      talk.audio.played.last.single.placed.clip.id,
      "tick",
      reason: "Solo preview remains available when muted",
    );
    await tester.tap(clipBlock("tick"), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text("Unmute"));
    await tester.pumpAndSettle();
    expect(
      studio.placement!.clip.muted,
      isFalse,
      reason: "A muted clip can be unmuted without undo",
    );
  });

  testWidgets("trim keeps children synced and moving still carries them", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    studio.insert(talk.voice, ClipTrack.narration, Duration.zero);
    final p = studio.placement!;
    studio.setClip(
      studio.layer.clips
          .firstWhere((c) => c.id == "tick")
          .copyWith(key: StudioClip.attachedTo(p.clip.id), offset: 800.ms),
    );
    await tester.pumpAndSettle();
    Duration child() =>
        studio.timeline.clips.singleWhere((c) => c.clip.id == "tick").start;
    studio.preview(studio.sourceEdit(p, 50.ms, ClipField.cutIn));
    studio.preview(studio.sourceEdit(p, 150.ms, ClipField.cutIn));
    expect(
      child(),
      800.ms,
      reason: "A live trim must not move existing followers",
    );
    studio.commitPreview();
    await tester.pumpAndSettle();
    expect(
      child(),
      800.ms,
      reason: "Trimming does not shift audio that should line up with speech",
    );
    studio.nudge(1);
    await tester.pumpAndSettle();
    expect(
      child(),
      810.ms,
      reason: "Moving the entire recording carries its followers",
    );
    await studio.undo();
    await studio.undo();
    expect(
      studio.placement!.from,
      Duration.zero,
      reason: "The first edit restores the source cut",
    );
    expect(
      child(),
      800.ms,
      reason: "The first edit restores the attachment too",
    );
    studio
      ..seek(400.microseconds, sound: false)
      ..split();
    expect(
      studio.layer.clips,
      hasLength(3),
      reason:
          "A cut shorter than storage precision cannot duplicate a recording",
    );
  });

  testWidgets("Escape abandons a drag and system shortcuts do not edit", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    final before = studio.layer;
    final gesture = await tester.startGesture(
      tester.getCenter(clipBlock("tick")),
    );
    await gesture.moveBy(const Offset(35, 0));
    await tester.pump();
    expect(studio.previewing, isTrue, reason: "A drag is in progress");
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await gesture.moveBy(const Offset(15, 0));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(
      studio.layer,
      before,
      reason: "Pointer release after Escape must not write an edit",
    );
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pumpAndSettle();
    expect(
      find.byType(StudioScreen),
      findsOneWidget,
      reason: "The system save command must not close Studio",
    );
    expect(
      studio.snapping,
      isTrue,
      reason: "Modified N does not toggle the magnet",
    );
  });

  testWidgets("cancelling a drag restores the preview without a write", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    final original = studio.timeline.length;
    final edge = find.descendant(
      of: find.byKey(const ValueKey("stage:Launch/intro")),
      matching: find.byKey(const ValueKey("edge")),
    );
    final gesture = await tester.startGesture(tester.getCenter(edge));
    await gesture.moveBy(const Offset(80, 0));
    await tester.pump();
    expect(
      studio.timeline.length,
      original + 1.seconds,
      reason: "the edit should be visible before release",
    );
    await gesture.cancel();
    await tester.pump();
    expect(
      studio.timeline.length,
      original,
      reason: "a cancelled drag restores the old timeline",
    );
    expect(
      studio.canUndo,
      isFalse,
      reason: "a cancelled drag adds no undo entry",
    );
    expect(
      talk.read().settings.cells,
      isEmpty,
      reason: "a cancelled hold must never reach the file",
    );
  });

  testWidgets("the compact clip controls share history with the inspector", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    studio.select(const SelectedClip("Launch/intro"));
    await tester.pump();
    await tester.tap(find.byTooltip("Hide inspector"));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip("Mute clip"));
    await tester.pumpAndSettle();
    expect(
      studio.selectedClip!.muted,
      isTrue,
      reason: "The compact mute action should edit the selected clip",
    );
    await tester.tap(find.byTooltip("Undo (Z)"));
    await tester.pumpAndSettle();
    expect(
      studio.selectedClip!.muted,
      isFalse,
      reason: "The toolbar should undo the same saved mute",
    );
    await tester.tap(find.text("Edit waveform"));
    await tester.pumpAndSettle();
    expect(
      studio.waveform,
      isNotNull,
      reason: "The waveform should open directly from the strip",
    );
    await tester.tap(find.byTooltip("Go to clip end"));
    await tester.pumpAndSettle();
    expect(
      studio.playhead,
      studio.waveform!.end,
      reason: "Skip should reach the selected clip edge in the source view",
    );
  });

  testWidgets("selecting a loop clips audio and preserves overshoot", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    final ruler = find.byKey(const ValueKey("studio_ruler"));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.dragFrom(
      tester.getTopLeft(ruler) + const Offset(100, 12),
      const Offset(-80, 0),
    );
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(studio.range, (
      start: 250.ms,
      end: 1250.ms,
    ), reason: "a reverse drag selects the same interval as a forward drag");
    await tester.tap(find.byTooltip("Loop range"));
    await tester.pump();
    expect(
      talk.audio.played.last.single.plays,
      1.seconds,
      reason: "audio must stop at the right boundary",
    );
    studio.advance(2120.ms);
    expect(
      studio.playhead,
      370.ms,
      reason: "a late tick keeps the elapsed part of the next pass",
    );
    expect(
      talk.audio.played.last.single.seek,
      370.ms,
      reason: "the voice resumes with the slide",
    );
    studio.togglePlay();
    await tester.pump();
    await tester.tap(find.byTooltip("Zoom to range"));
    await tester.pump();
    expect(
      tester.getSize(find.byKey(const ValueKey("studio_range"))).width,
      closeTo(tester.getSize(ruler).width, 1),
      reason: "zoom fills the ruler with the selected range",
    );
    await tester.tap(find.byTooltip("Fit talk"));
    await tester.pump();
    await tester.tap(find.byTooltip("Clear range"));
    await tester.pump();
    expect(
      studio.looping,
      isFalse,
      reason: "clearing the range stops repetition",
    );
    studio.seek(Duration.zero, sound: false);
    for (var i = 0; i < 60; i++) {
      studio.stepFrame(1);
    }
    expect(
      studio.playhead,
      1.seconds,
      reason: "sixty frame steps should land on one second without drift",
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    expect(
      studio.playhead,
      59.frames,
      reason: "left arrow moves back one frame",
    );
  });

  testWidgets("a drag previews downstream clips before one undoable write", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    studio.seek(900.ms, sound: false);
    final original = studio.timeline.clips.last.start;
    final edge = find.descendant(
      of: find.byKey(const ValueKey("stage:Launch/intro")),
      matching: find.byKey(const ValueKey("edge")),
    );
    final gesture = await tester.startGesture(tester.getCenter(edge));
    await gesture.moveBy(const Offset(40, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(40, 0));
    await tester.pump();
    expect(
      studio.playhead,
      900.ms,
      reason: "dragging a stage edge keeps the preview on the same instant",
    );
    expect(
      studio.timeline.clips.last.start,
      original + 1.seconds,
      reason: "the following sound moves with the preview",
    );
    expect(
      talk.read().settings.cells,
      isEmpty,
      reason: "pointer movement leaves the file alone",
    );
    await gesture.up();
    await tester.pump();
    expect(
      talk.read().settings.cells,
      isNotEmpty,
      reason: "release commits the new hold",
    );
    await studio.undo();
    await tester.pump();
    expect(
      studio.timeline.clips.last.start,
      original,
      reason: "one undo restores the entire drag",
    );
  });

  testWidgets(
    "Shift dragging a sound onto voice links it and fixed time releases it",
    (tester) async {
      final studio = await tester.openStudio(talk);
      Finder block(String id) => find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith("clip:$id:"),
      );
      final before = studio.timeline.clips
          .firstWhere((p) => p.clip.id == "tick")
          .start;
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.drag(
        block("tick"),
        tester.getCenter(block("Launch/intro")) -
            tester.getCenter(block("tick")),
      );
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(
        studio.selectedClip?.parentId,
        "Launch/intro",
        reason: "dropping on a voice should follow it",
      );
      expect(
        studio.placement?.start,
        before,
        reason: "relinking should keep the audible position",
      );
      final voice = studio.voiceOf("Launch/intro")!;
      studio.setClip(voice.copyWith(offset: 200.ms));
      await tester.pump();
      expect(
        studio.placement?.start,
        before + 200.ms,
        reason: "the sound should follow the take",
      );
      await tester.tap(find.byKey(const ValueKey("placement")));
      await tester.pumpAndSettle();
      await tester.tap(find.text("Fixed time").last);
      await tester.pumpAndSettle();
      studio.setClip(voice);
      await tester.pump();
      expect(
        studio.placement?.start,
        before + 200.ms,
        reason: "a fixed sound ignores subsequent edits to the voice",
      );
      expect(
        talk.read().clips.firstWhere((c) => c.id == "tick").key,
        StudioClip.fixed,
        reason: "the placement persists to studio.db",
      );
    },
  );

  testWidgets("a plain drag onto the stages or beats links a sound", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    Finder tick() => find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith("clip:tick:"),
    );
    final before = studio.timeline.clips
        .firstWhere((p) => p.clip.id == "tick")
        .start;
    for (final (block, key) in [
      ("stage:Launch/orbit", "Launch/orbit"),
      ("beat:Launch/intro/rise", "Launch/intro/rise"),
    ]) {
      final target = tester.getRect(find.byKey(ValueKey(block)));
      final gesture = await tester.startGesture(
        tester.getCenter(tick()),
        kind: PointerDeviceKind.mouse,
      );
      await gesture.moveBy(const Offset(0, -20));
      await gesture.moveTo(target.centerLeft + const Offset(4, 0));
      await tester.pump();
      expect(
        find.textContaining("Link to "),
        findsOneWidget,
        reason: "the drag should say what it will link to at $block",
      );
      await gesture.up();
      await tester.pumpAndSettle();
      expect(
        studio.selectedClip?.key,
        key,
        reason: "letting go on $block should have the sound follow it",
      );
      expect(
        studio.placement?.start,
        before,
        reason: "linking should keep when the sound is heard",
      );
    }
  });

  testWidgets("the side panel changes gain and cut", (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await tester.openStudio(talk);
    studio.select(const SelectedClip("Launch/intro"));
    await tester.pump();

    expect(
      find.byKey(const ValueKey("inspector_in")),
      findsNothing,
      reason: "The basic inspector hides source trim fields",
    );
    await tester.tap(find.text("Edit waveform"));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey("inspector_in")),
        matching: find.byType(TextField),
      ),
      "200ms",
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey("inspector_out")),
        matching: find.byType(TextField),
      ),
      "1200ms",
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    final gain = find.byKey(const ValueKey("inspector_gain"));
    final drag = await tester.startGesture(tester.getCenter(gain));
    await drag.moveBy(const Offset(-60, 0));
    await tester.pump();
    final preview = tester.widget<Slider>(gain).value;
    expect(preview, lessThan(0), reason: "the thumb should follow the drag");
    expect(
      find.text("${preview.toStringAsFixed(1).replaceFirst("-", "−")} dB"),
      findsOneWidget,
      reason: "the readout should match the thumb before release",
    );
    expect(
      talk
          .read()
          .clips
          .firstWhere((clip) => clip.track == ClipTrack.voice)
          .gain,
      0,
      reason: "dragging should leave the saved gain alone until release",
    );
    await drag.up();
    await tester.pump();

    final voice = talk.read().clips.firstWhere(
      (clip) => clip.track == ClipTrack.voice,
    );
    expect(voice.cutIn, 200.ms, reason: "the cut in should be written");
    expect(voice.cutOut, 1200.ms, reason: "the cut out should be written");
    expect(
      voice.offset,
      200.ms,
      reason: "the retained voice samples stay in sync",
    );
    expect(voice.gain, preview, reason: "release should save the preview");
    expect(
      (studio.timeline.stageOf(0, 0)!.length - 1200.ms).abs(),
      lessThan(17.ms),
      reason: "the stage lasts through the offset and retained audio",
    );
  });
}
