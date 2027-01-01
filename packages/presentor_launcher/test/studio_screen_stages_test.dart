import "dart:ui" show PointerDeviceKind;

import "package:flutter/gestures.dart" show PointerScrollEvent;
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_selection.dart";

import "studio_talk.dart";

class _Overlaps extends Slide {
  const _Overlaps();

  @override
  String get id => "Overlaps";

  @override
  Widget build(BuildContext context) => const Center(child: Text("both"));

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("both", (ref) sync* {
      yield [
        Beat("long", 2.seconds, (time) => launchHeight(1, time)),
        Beat("short", 500.ms, wait).delayed(500.ms),
      ].all();
    });
    yield ref.stage("alone", (ref) sync* {
      yield ref.beat("later", 40.seconds, (time) => launchHeight(2, time));
    });
  }
}

const _overlapDeck = Deck(
  title: "Overlaps",
  slides: [_Overlaps()],
  designSize: Size(320, 180),
);

const _halfSecond = Offset(40, 0);

void main() {
  late ScreenTalk talk;

  setUp(() => talk = ScreenTalk());
  tearDown(() => talk.delete());

  testWidgets("the last stage grows only when requested", (tester) async {
    final studio = await tester.openStudio(talk);
    final before = studio.timeline.length;
    final starts = studio.timeline.stages.map((s) => s.start).toList();
    studio.insert(talk.voice, ClipTrack.narration, before - 400.ms);
    await tester.pumpAndSettle();
    expect(
      studio.timeline.length,
      before,
      reason: "Adding a recording never changes the talk",
    );
    await tester.ensureVisible(find.text("Extend final stage"));
    await tester.tap(find.text("Extend final stage"));
    await tester.pumpAndSettle();
    expect(
      studio.timeline.length,
      greaterThanOrEqualTo(studio.audioEnd),
      reason: "The video can include the entire take",
    );
    expect(
      studio.timeline.stages.map((s) => s.start),
      starts,
      reason: "Extending the end cannot move earlier stages",
    );
    await studio.undo();
    expect(
      studio.timeline.length,
      before,
      reason: "The last hold is one undoable edit",
    );
  });

  testWidgets("explicit stage takes convert without losing attachments", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    final start = studio.timeline.stages.last.start;
    studio.insert(talk.voice, ClipTrack.narration, start);
    final id = studio.placement!.clip.id;
    studio.setClip(
      studio.layer.clips
          .firstWhere((c) => c.id == "tick")
          .copyWith(key: StudioClip.attachedTo(id), offset: 230.ms),
    );
    await tester.pumpAndSettle();
    studio.useAsTake();
    await tester.pumpAndSettle();
    expect(
      studio.placement!.clip.id,
      orbitStage,
      reason: "Only an explicit conversion gives this recording a stage",
    );
    final length = studio.timeline.length;
    studio.moveTo(studio.placement!, ClipTrack.music);
    await tester.pumpAndSettle();
    final child = studio.timeline.clips.singleWhere((c) => c.clip.id == "tick");
    expect(
      child.clip.parentId,
      studio.placement!.clip.id,
      reason: "Followers transfer even if the primary key changes",
    );
    expect(
      child.start,
      start + 230.ms,
      reason: "Role changes do not move a follower",
    );
    expect(
      studio.timeline.length,
      length,
      reason: "A stage previously held by voice keeps its timing",
    );
    await studio.undo();
    await tester.pumpAndSettle();
    expect(
      studio.voiceOf(orbitStage),
      isNotNull,
      reason: "Undo brings back the original stage take",
    );
  });

  testWidgets("Shift moves the border of two stages and nothing after it", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await tester.openStudio(talk);
    final (intro, orbit) = (
      studio.timeline.stages.elementAt(0),
      studio.timeline.stages.elementAt(1),
    );
    final end = studio.timeline.length;
    final edge = find.descendant(
      of: find.byKey(const ValueKey("stage:Launch/intro")),
      matching: find.byKey(const ValueKey("edge")),
    );

    final hand = await tester.startGesture(
      tester.getCenter(edge),
      kind: PointerDeviceKind.mouse,
    );
    await hand.moveBy(const Offset(20, 0));
    await hand.moveBy(const Offset(20, 0));
    await tester.pump();
    expect(
      studio.timeline.length,
      end + 500.ms,
      reason: "without Shift everything after it moves along",
    );
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(
      (studio.timeline.stages.elementAt(1).start, studio.timeline.length),
      (orbit.start + 500.ms, end),
      reason: "pressing Shift during the drag keeps the end in place",
    );
    await hand.up();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    await tester.pump();
    expect(
      studio.timeline.stages.elementAt(1).speed,
      1,
      reason: "the next stage gives what it was held, not its motion",
    );
    expect(
      studio.timeline.length,
      end,
      reason: "letting go keeps what the drag showed",
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.pump();
    await tester.pump();
    expect(
      (studio.timeline.stages.elementAt(0).end, studio.timeline.length),
      (intro.end, end),
      reason: "one undo takes both stages back",
    );
  });

  testWidgets("no border drag moves what comes after the next stage", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    final (intro, orbit) = (
      studio.timeline.stages.elementAt(0),
      studio.timeline.stages.elementAt(1),
    );
    for (final by in [-9000, -1003, -217, -8, 9, 333, 1711, 3500, 9000]) {
      studio
        ..previewAll(studio.borderEdit(intro, orbit, intro.length + by.ms))
        ..commitPreview();
      await tester.pump();
      await tester.pump();
      expect(
        studio.timeline.stages.elementAt(1).end,
        orbit.end,
        reason: "the end of the next stage should stay for a move of $by ms",
      );
      expect(
        studio.timeline.stages.elementAt(1).start,
        allOf(greaterThan(intro.start), lessThan(orbit.end)),
        reason: "both stages should be left with some time",
      );
      await studio.undo();
      await tester.pump();
    }
  });

  testWidgets("dragging a hold, a length or an offset writes studio.db", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await tester.openStudio(talk);
    final orbit = studio.timeline.stageOf(0, 1)!;

    await tester.drag(
      find.descendant(
        of: find.byKey(const ValueKey("stage:Launch/orbit")),
        matching: find.byKey(const ValueKey("edge")),
      ),
      const Offset(80, 0),
    );
    await tester.pump();
    final hold = talk.read().settings.valueOf<Duration>(
      StudioSetting.hold,
      "Launch/orbit",
    );
    expect(
      hold,
      isNotNull,
      reason: "dragging the end of a stage should write its hold",
    );
    expect(
      (hold! - orbit.length - 1.seconds).inMilliseconds.abs(),
      lessThan(17),
      reason: "80 px at 80 px a second is a second longer, got $hold",
    );

    await tester.drag(
      find.descendant(
        of: find.byKey(const ValueKey("beat:Launch/intro/rise")),
        matching: find.byKey(const ValueKey("edge")),
      ),
      const Offset(-40, 0),
    );
    await tester.pump();
    final length = talk.read().settings.valueOf<Duration>(
      StudioSetting.length,
      "Launch/intro/rise",
    );
    expect(
      (length! - 500.ms).inMilliseconds.abs(),
      lessThan(17),
      reason: "40 px back should make the rise half a second, got $length",
    );

    final tick = find.byWidgetPredicate(
      (widget) =>
          widget.key is ValueKey<String> &&
          (widget.key! as ValueKey<String>).value.startsWith("clip:tick:"),
    );
    await tester.drag(tick, const Offset(24, 0));
    await tester.pump();
    final offset = talk
        .read()
        .clips
        .firstWhere((clip) => clip.id == "tick")
        .offset;
    expect(
      (offset - 400.ms).inMilliseconds.abs(),
      lessThan(17),
      reason:
          "dragging the tick 24 px should move it 300 ms later, got $offset",
    );
    expect(
      studio.timeline.stageOf(0, 1)!.length,
      greaterThan(orbit.length),
      reason: "the studio shows its own write at once",
    );
  });

  testWidgets("dragging a beat makes it wait and the inspector undoes it", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    const rise = "Launch/intro/rise";
    Duration? wait() =>
        talk.read().settings.valueOf<Duration>(StudioSetting.wait, rise);
    TimelineBeat beat() => studio.timeline.stages
        .expand((stage) => stage.beats)
        .firstWhere((beat) => beat.key == rise);
    final before = beat();
    final next = studio.timeline.stageOf(0, 1)!.start;

    await tester.drag(find.byKey(const ValueKey("beat:$rise")), _halfSecond);
    await tester.pumpAndSettle();
    expect(
      (wait()! - 500.ms).inMilliseconds.abs(),
      lessThan(17),
      reason: "40 px at 80 px a second should be half a second of wait",
    );
    expect(
      (beat().start, beat().length),
      (before.start + wait()!, before.length),
      reason: "the beat should start later and last as long as it did",
    );
    expect(
      find.byKey(const ValueKey("wait:$rise")),
      findsOneWidget,
      reason: "the timeline should show the wait",
    );
    expect(
      studio.timeline.stageOf(0, 1)!.start,
      greaterThanOrEqualTo(next),
      reason: "the next stage should never come sooner for a wait",
    );

    final once = wait()!;
    await tester.drag(find.byKey(const ValueKey("beat:$rise")), _halfSecond);
    await tester.pumpAndSettle();
    expect(
      (wait()! - once - 500.ms).inMilliseconds.abs(),
      lessThan(17),
      reason: "a second drag should go on from where the first one left it",
    );

    await tester.drag(
      find.byKey(const ValueKey("beat:$rise")),
      -_halfSecond * 4,
    );
    await tester.pumpAndSettle();
    expect(
      (wait(), beat().start),
      (Duration.zero, before.start),
      reason: "dragging back past the start should leave no wait",
    );
    studio.unset(StudioSetting.wait.on(rise));
    await tester.pumpAndSettle();
    expect(
      (wait(), beat()),
      (null, before),
      reason: "giving the wait back should leave the code's timing",
    );

    studio.setWait(rise, 300.ms);
    await tester.pumpAndSettle();
    expect(wait(), 300.ms, reason: "a wait set by value should be written");
    expect(
      find.byKey(const ValueKey("inspector_wait")),
      findsOneWidget,
      reason: "the inspector of the beat should show its wait",
    );
  });

  testWidgets("snap catches the playhead and N releases it without rebinding", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    final tick = studio.timeline.clips.firstWhere((p) => p.clip.id == "tick");
    final block = find.byKey(ValueKey("clip:tick:${tick.key}"));
    studio.seek(tick.start + 350.ms, sound: false);
    await tester.pump();
    await tester.drag(block, const Offset(24, 0));
    await tester.pump();
    expect(
      studio.placement!.start,
      studio.playhead,
      reason: "the playhead is four pixels from the drop",
    );
    await studio.undo();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.pump();
    await tester.drag(block, const Offset(24, 0));
    await tester.pump();
    expect(
      studio.placement!.start,
      tick.start + 300.ms,
      reason: "without snapping 24 pixels should move the sound 300 ms",
    );
    expect(
      studio.selectedClip!.key,
      tick.clip.key,
      reason: "snapping should never replace the attachment",
    );
  });

  group("the speed of a stage", () {
    Finder edge(String key) => find.descendant(
      of: find.byKey(ValueKey(key)),
      matching: find.byKey(const ValueKey("edge")),
    );

    double? speedOf(ScreenTalk talk) =>
        talk.read().settings.valueOf<double>(StudioSetting.speed, orbitStage);

    testWidgets("dragging a stage below its motion plays it faster, and "
        "dragging it out again slows it before it holds", (tester) async {
      await tester.binding.setSurfaceSize(const Size(1600, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final studio = await tester.openStudio(talk);
      TimelineStage orbit() => studio.timeline.stageOf(0, 1)!;
      studio.setHold(orbitStage, orbit().rests);
      await tester.pumpAndSettle();
      final beat = orbit().beats.single.length;

      await tester.drag(edge("stage:$orbitStage"), const Offset(-20, 0));
      await tester.pumpAndSettle();
      expect(
        speedOf(talk),
        closeTo(2, .1),
        reason: "half the time should need twice the speed",
      );
      expect(
        orbit().length,
        lessThan(300.ms),
        reason: "the stage should end where it was dragged",
      );
      expect(
        orbit().beats.single.length,
        lessThan(beat * .6),
        reason: "the beats should shrink along",
      );
      expect(
        find.textContaining("orbit  "),
        findsOneWidget,
        reason: "the block should say how fast it plays",
      );

      await tester.drag(edge("stage:$orbitStage"), const Offset(80, 0));
      await tester.pumpAndSettle();
      expect(
        speedOf(talk),
        isNull,
        reason: "a stage with room again should play as written",
      );
      expect(
        orbit().beats.single.length,
        beat,
        reason: "the beats should be back at their own length",
      );
      expect(
        orbit().length,
        greaterThan(orbit().rests + 500.ms),
        reason: "the rest of the drag should hold the stage",
      );
    });

    testWidgets("undo puts back the hold and the speed of one drag at once", (
      tester,
    ) async {
      final studio = await tester.openStudio(talk);
      final before = talk.read().settings;
      studio.setHold(orbitStage, 250.ms);
      await tester.pumpAndSettle();
      expect(speedOf(talk), 2, reason: "the stage should play faster");
      await studio.undo();
      await tester.pumpAndSettle();
      expect(
        talk.read().settings,
        before,
        reason: "one undo should take back the whole drag",
      );
    });

    testWidgets("the inspector sets it and keeps a held stage as long", (
      tester,
    ) async {
      final studio = await tester.openStudio(talk);
      studio
        ..setHold(orbitStage, 3.seconds)
        ..select(const SelectedStage(orbitStage));
      await tester.pumpAndSettle();
      studio.setStageSpeed(studio.timeline.stageOf(0, 1)!, 2);
      await tester.pumpAndSettle();
      final orbit = studio.timeline.stageOf(0, 1)!;
      expect(
        (orbit.speed, orbit.length),
        (2, 3.seconds),
        reason: "the motion should be faster in a stage as long as before",
      );
      expect(
        find.byKey(const ValueKey("inspector_speed")),
        findsOneWidget,
        reason: "a selected stage should offer its speed",
      );
      await tester.tap(find.byTooltip("Back to its own speed"));
      await tester.pumpAndSettle();
      expect(speedOf(talk), isNull, reason: "the reset should clear the speed");
    });

    testWidgets("a beat of a faster stage takes the length it is dragged to", (
      tester,
    ) async {
      final studio = await tester.openStudio(talk);
      studio.setHold(orbitStage, 250.ms);
      await tester.pumpAndSettle();
      studio.setLength(driftBeat, 400.ms);
      await tester.pumpAndSettle();
      expect(
        studio.timeline.stageOf(0, 1)!.beats.single.length,
        400.ms,
        reason: "the block should be as long as it was made",
      );
    });
  });

  testWidgets("overlapping beats take a row each while they are in sight", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await tester.openStudio(talk, deck: _overlapDeck);
    await tester.pumpAndSettle();
    Rect rect(String key) => tester.getRect(find.byKey(ValueKey(key)));
    double height() => rect("track:Beats").height;
    final open = height();
    final long = rect("beat:Overlaps/both/long");
    final short = rect("beat:Overlaps/both/short");
    expect(
      short.top,
      greaterThanOrEqualTo(long.bottom),
      reason: "a beat that plays along with another should lie below it",
    );
    expect(
      rect("track:Beats").bottom,
      greaterThanOrEqualTo(short.bottom),
      reason: "the track should be tall enough for both",
    );
    final voice = rect("track:Voice").top;

    Future<void> pan(double dx) => tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getCenter(find.byKey(const ValueKey("track:Voice"))),
        scrollDelta: Offset(dx, 0),
      ),
    );
    await pan(900);
    await tester.pump();
    await tester.pump(110.ms);
    expect(
      height(),
      allOf(lessThan(open), greaterThan(22)),
      reason: "the rows should close smoothly, not in a jump",
    );
    await tester.pumpAndSettle();
    expect(
      height(),
      22,
      reason: "one row is enough once the overlap is out of sight",
    );
    expect(
      rect("track:Voice").top,
      lessThan(voice),
      reason: "the tracks below should move up",
    );

    await pan(-900);
    await tester.pumpAndSettle();
    expect(height(), open, reason: "the rows should open again in sight");
    expect(studio.playhead, Duration.zero, reason: "panning should not seek");
  });

  testWidgets("dragging a stage follows the pointer before the talk is "
      "played again", (tester) async {
    final studio = await tester.openStudio(talk, deck: longDeck);
    await tester.pumpAndSettle();
    final stages = studio.timeline.stages.toList();
    final played = studio.play;
    for (var step = 1; step <= 5; step++) {
      final hold = stages.first.length + 1.seconds * step;
      studio.preview(studio.holdEdit(stages.first.key, hold));
      await tester.pump(16.ms);
      expect(
        studio.timeline.stages.first.length,
        hold,
        reason: "the dragged stage should follow in the same frame",
      );
      expect(
        studio.timeline.stages.last.start,
        stages.last.start + 1.seconds * step,
        reason: "the stages after it should move along",
      );
      expect(
        studio.play,
        same(played),
        reason: "a drag should not wait for the talk to be played again",
      );
    }
    final dragged = studio.timeline;
    studio.commitPreview();
    await tester.pumpAndSettle();
    expect(
      studio.play,
      isNot(same(played)),
      reason: "the talk should be played again once the drag ended",
    );
    expect(
      studio.timeline,
      dragged,
      reason: "the played talk should have the times the drag showed",
    );
  });

  testWidgets("a stage that only shifts along with a drag keeps its content", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    await tester.pumpAndSettle();
    final first = studio.timeline.stages.first;
    final last = studio.timeline.stages.last;
    Finder label(TimelineStage stage) => find.descendant(
      of: find.byKey(ValueKey("stage:${stage.key}")),
      matching: find.byType(Text),
    );
    final dragged = tester.widget(label(first));
    final shifted = tester.widget(label(last));
    final left = tester.getTopLeft(label(last)).dx;
    studio.preview(studio.holdEdit(first.key, first.length + 200.ms));
    await tester.pump();
    expect(
      tester.getTopLeft(label(last)).dx,
      greaterThan(left),
      reason: "the last stage should move along with the drag",
    );
    expect(
      tester.widget(label(last)),
      same(shifted),
      reason: "a stage that only moves should not be built again",
    );
    expect(
      tester.widget(label(first)),
      isNot(same(dragged)),
      reason: "the stage that got longer should be built again",
    );
    studio.preview(null);
    await tester.pumpAndSettle();
  });

  testWidgets("a stage can end on narration without splitting the audio", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await tester.openStudio(talk);
    final start = studio.timeline.stageOf(0, 1)!.start;
    studio
      ..select(const SelectedStage(orbitStage))
      ..seek(start + 1103.ms, sound: false);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey("stage_end_here")));
    await tester.pump();
    expect(
      studio.selectedStage!.hold,
      1103.ms,
      reason:
          "The hold should preserve the exact distance from the stage start",
    );
    await tester.tap(find.byTooltip("Go to start"));
    await tester.pump();
    expect(
      studio.playhead,
      start,
      reason: "The start time should seek to the selected stage",
    );
    expect(
      find.byKey(const ValueKey("stage_end_here")),
      findsNothing,
      reason: "The action should hide when it would erase the stage",
    );
    await tester.tap(find.byTooltip("Go to end"));
    await tester.pump();
    expect(
      studio.playhead,
      studio.selectedStage!.end,
      reason: "The end time should seek to the frame boundary",
    );
  });

  testWidgets("the inspector shows a hold's own length", (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await tester.openStudio(talk);
    studio
      ..setHold(orbitStage, 4010.ms)
      ..select(const SelectedStage(orbitStage));
    await tester.pump();
    await tester.pump();

    final field = tester.widget<TextField>(
      find.descendant(
        of: find.byKey(const ValueKey("inspector_hold")),
        matching: find.byType(TextField),
      ),
    );
    expect(
      field.controller!.text,
      "00:04.010",
      reason:
          "a hold of 4.01s should read as set, not as the whole frames it "
          "presses next on",
    );
    expect(
      studio.timeline.stageOf(0, 1)!.length,
      greaterThan(4010.ms),
      reason: "the stage itself presses next on the nearest whole frame",
    );
  });
}
