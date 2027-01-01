import "dart:io";

import "package:flutter/gestures.dart" show kSecondaryButton;
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_studio/testing.dart";

import "studio_talk.dart";

const _whoosh = SoundKind("whoosh", importance: SoundImportance.low);

class _Kinds extends Slide {
  const _Kinds([
    this.kind = _whoosh,
    this.length = const Duration(milliseconds: 600),
  ]);

  final SoundKind kind;
  final Duration length;

  @override
  String get id => "Kinds";

  @override
  Widget build(BuildContext context) => const Center(child: Text("kinds"));

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("hit", (ref) sync* {
      yield ref.beat(
        "swoosh",
        length,
        (time) => launchHeight(1.0, time),
        sounds: [kind],
      );
    });
  }
}

const _kindDeck = Deck(
  title: "Kinds",
  slides: [_Kinds()],
  designSize: Size(320, 180),
);

const _chimeDeck = Deck(
  title: "Chime",
  slides: [_Kinds(SoundKind("chime"))],
  designSize: Size(320, 180),
);

const _slideDeck = Deck(
  title: "Slide",
  slides: [_Kinds(_whoosh, Duration(milliseconds: 300))],
  designSize: Size(320, 180),
);

const _strokeDeck = Deck(
  title: "Stroke",
  slides: [
    _Kinds(
      SoundKind("whoosh", ending: SoundEnding.beat),
      Duration(milliseconds: 60),
    ),
  ],
  designSize: Size(320, 180),
);

void main() {
  late ScreenTalk talk;

  setUp(() => talk = ScreenTalk());
  tearDown(() => talk.delete());

  testWidgets("a pick keeps its hit on its moment when dragged and trimmed", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final kinds = ScreenTalk(library: true);
    addTearDown(kinds.delete);
    final studio = await tester.openStudio(kinds, deck: _kindDeck);
    const key = "Kinds/hit/swoosh";
    PlacedClip pick() => studio.timeline.clips.singleWhere(
      (placed) => placed.clip.track == ClipTrack.pick,
    );

    final before = pick();
    expect(
      (before.lands, before.start, before.lead > 50.ms),
      (before.at, before.at - before.lead, true),
      reason: "a tone that swells should start before its beat, to hit on it",
    );

    await tester.timedDrag(
      find.byKey(const ValueKey("clip:$key:$key")),
      const Offset(120, 0),
      200.ms,
    );
    await tester.pumpAndSettle();
    final moved = pick();
    expect(
      (moved.lands - before.lands > 20.ms, moved.lead, moved.lands - moved.at),
      (true, before.lead, moved.clip.offset),
      reason: "a drag should move the moment it lands on, not how it starts",
    );

    studio.setClip(
      studio.trimmedStart(moved, moved.clip.copyWith(cutIn: () => 40.ms)),
    );
    await tester.pumpAndSettle();
    final trimmed = pick();
    expect(
      (trimmed.lands, trimmed.start),
      (moved.lands, moved.start + 40.ms),
      reason: "cutting its start should leave the rest of the sound in place",
    );
  });

  testWidgets("a tile from a kind shows its kind and the chooser swaps it", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final kinds = ScreenTalk(library: true);
    addTearDown(kinds.delete);
    final studio = await tester.openStudio(kinds, deck: _kindDeck);
    const key = "Kinds/hit/swoosh";

    final pick = studio.timeline.clips.singleWhere(
      (placed) => placed.clip.track == ClipTrack.pick,
    );
    expect(
      find.byTooltip("whoosh: ${pick.sound.name}"),
      findsOneWidget,
      reason: "the tile of an automatic pick should name its kind and sound",
    );

    final other = kinds.whooshes.firstWhere(
      (sound) => sound.hash != pick.sound.hash,
    );
    await tester.tap(
      find.byKey(const ValueKey("clip:$key:$key")),
      buttons: kSecondaryButton,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey("choose:${other.hash}")));
    await tester.pumpAndSettle();
    expect(
      kinds.read().clips.pickRowOf(key),
      isNull,
      reason: "listening to a sound should not choose it yet",
    );
    await tester.tap(find.byKey(const ValueKey("choose:use")));
    await tester.pumpAndSettle();
    kinds.follow();
    await tester.pump();

    final pinned = kinds.read().clips.singleWhere(
      (clip) => clip.track == ClipTrack.pick,
    );
    expect(
      (pinned.track, pinned.id, pinned.sound),
      (ClipTrack.pick, key, PinnedSound(other.hash)),
      reason: "the chooser should pin the sound that was taken in studio.db",
    );
    expect(
      File("${kinds.folder}/${other.file}").existsSync(),
      isFalse,
      reason: "a pin should name the library sound, with no copy in the talk",
    );
    expect(
      studio.timeline.clips
          .singleWhere((placed) => placed.clip.track == ClipTrack.pick)
          .sound
          .hash,
      other.hash,
      reason: "the timeline should play the pinned sound",
    );

    await tester.tap(
      find.byKey(const ValueKey("clip:$key:$key")),
      buttons: kSecondaryButton,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("choose:auto")));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("choose:use")));
    await tester.pumpAndSettle();
    kinds.follow();
    await tester.pump();
    expect(
      kinds.read().clips.where((clip) => clip.track == ClipTrack.pick),
      isEmpty,
      reason: "going back to the automatic pick should remove the pin row",
    );
  });

  group("how long an automatic sound plays", () {
    const key = "Kinds/hit/swoosh";
    late ScreenTalk kinds;
    late StudioController studio;

    Future<void> open(WidgetTester tester, Deck deck) async {
      await tester.binding.setSurfaceSize(const Size(1600, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      kinds = ScreenTalk(library: true);
      addTearDown(kinds.delete);
      studio = await tester.openStudio(kinds, deck: deck);
      studio.selectPlacement(
        studio.timeline.clips.singleWhere((placed) => placed.kind != null),
      );
      await tester.pumpAndSettle();
    }

    PlacedClip pick() => studio.timeline.clips.singleWhere(
      (placed) => placed.clip.track == ClipTrack.pick,
    );

    testWidgets("it ends with its beat until a side is dragged", (
      tester,
    ) async {
      await open(tester, _strokeDeck);
      final before = pick();
      expect(
        (before.isCut, before.end),
        (true, before.beatEnd),
        reason: "a kind that ends with its beat should stop where it ends",
      );
      expect(
        find.byKey(const ValueKey("beat_span")),
        findsOneWidget,
        reason: "the selected sound should show how long its beat lasts",
      );

      final grip = find.byKey(const ValueKey("grip:out_ms"));
      final drag = await tester.startGesture(tester.getCenter(grip));
      await drag.moveBy(const Offset(-2, 0));
      await drag.moveBy(const Offset(-6, 0));
      await tester.pump();
      final heard = pick();
      expect(
        heard.end,
        lessThan(before.end),
        reason: "the side should follow the pointer",
      );
      expect(
        find.text(
          "${((heard.end - heard.start).inMilliseconds / 1000).toStringAsFixed(2)} s",
        ),
        findsWidgets,
        reason: "a drag should say how long the sound gets",
      );
      await drag.up();
      await tester.pumpAndSettle();
      kinds.follow();
      await tester.pump();
      final row = kinds.read().clips.pickRowOf(key)!;
      expect(
        (row.sound, row.cutOut != null, pick().start),
        (PinnedSound(before.sound.hash), true, before.start),
        reason: "a cut should stay with the sound it was made in",
      );

      await tester.tap(find.byKey(const ValueKey("inspector_fit_cut")));
      await tester.pumpAndSettle();
      expect(
        (pick().end, pick().clip.cutOut),
        (before.beatEnd, null),
        reason: "cut should put the end back at the end of the beat",
      );
    });

    testWidgets("the fade knob and the side are apart", (tester) async {
      await open(tester, _kindDeck);
      for (var press = 0; press < 3; press++) {
        await tester.tap(find.byTooltip("Zoom in"));
        await tester.pumpAndSettle();
      }
      final block = tester.getRect(
        find.byKey(const ValueKey("clip:$key:$key")),
      );
      final grip = tester.getRect(find.byKey(const ValueKey("grip:out_ms")));
      final knob = tester.getRect(find.byKey(const ValueKey("fade_out_ms")));
      expect(
        (grip.left >= block.right - .5, knob.center.dx < block.right),
        (true, true),
        reason: "the side should stand outside the clip and the fade in it",
      );
      await tester.dragFrom(knob.center, const Offset(-30, 0));
      await tester.pumpAndSettle();
      expect(
        (pick().fadeOut > Duration.zero, pick().clip.cutOut),
        (true, null),
        reason: "the knob should fade the sound and leave its length",
      );
    });

    testWidgets("a part of it is chosen in its waveform", (tester) async {
      await open(tester, _strokeDeck);
      final before = pick();
      final heard = before.part;
      await tester.tap(find.text("Edit waveform"));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey("source_view")),
        findsOneWidget,
        reason: "an automatic sound should open in the waveform editor",
      );

      final out = tester.getCenter(find.byKey(const ValueKey("source_out")));
      await tester.dragFrom(out, const Offset(40, 0));
      await tester.pumpAndSettle();
      final longer = pick();
      expect(
        (longer.part.start, longer.part.end > heard.end, longer.isCut),
        (heard.start, true, false),
        reason: "the side should follow the pointer past the end of the beat",
      );
      expect(
        longer.clip.sound,
        PinnedSound(before.sound.hash),
        reason: "a part should stay with the sound it was chosen in",
      );

      final into = tester.getCenter(find.byKey(const ValueKey("source_in")));
      await tester.dragFrom(into, const Offset(60, 0));
      await tester.pumpAndSettle();
      final later = pick();
      expect(
        (later.part.start > heard.start, later.part.end, later.lands),
        (true, longer.part.end, before.lands),
        reason: "the part should play at the moment of the sound",
      );

      final sides = [
        for (final side in ["source_in", "source_out"])
          tester.getCenter(find.byKey(ValueKey(side))),
      ];
      await tester.dragFrom(
        (sides.first + sides.last) / 2,
        const Offset(30, 0),
      );
      await tester.pumpAndSettle();
      final slipped = pick();
      expect(
        (
          slipped.part.start < later.part.start,
          slipped.part.end - slipped.part.start,
        ),
        (true, later.part.end - later.part.start),
        reason: "a drag inside should choose another part as long",
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey("inspector_fit_cut")));
      await tester.pumpAndSettle();
      expect(
        pick().end,
        before.beatEnd,
        reason: "cut should have it stop with its beat again",
      );
    });

    testWidgets("a part of a stretched sound still fills its beat", (
      tester,
    ) async {
      await open(tester, _slideDeck);
      studio.setFit(pick(), ClipFit.stretch);
      await tester.pumpAndSettle();
      final before = pick();
      final source = before.part;
      expect(
        (source.start, source.end),
        (before.clip.fromIn(before.sound), before.clip.toIn(before.sound)),
        reason: "a stretched sound should show all it plays of the recording",
      );
      expect(
        (before.timeAt(before.sourceAt(before.lands)) - before.lands).abs(),
        lessThan(1.ms),
        reason: "the talk and the recording should agree on a moment",
      );
      studio.setPart(before, ClipField.cutOut, source.end - 30.ms);
      await tester.pumpAndSettle();
      expect(
        (pick().fit, (pick().end - pick().beatEnd!).abs() < 5.ms),
        (ClipFit.stretch, true),
        reason: "the part should be stretched to the beat",
      );
    });

    testWidgets("a part that leaves out the hit starts at its moment", (
      tester,
    ) async {
      await open(tester, _kindDeck);
      final before = pick();
      expect(
        before.lead,
        greaterThan(50.ms),
        reason: "the whole sound should start before its moment",
      );
      studio.setPart(before, ClipField.cutOut, 40.ms);
      await tester.pumpAndSettle();
      expect(
        (pick().start, pick().lands),
        (before.lands, before.lands),
        reason: "without its hit it should start on the moment",
      );
    });

    testWidgets("the chooser goes on to the waveform", (tester) async {
      await open(tester, _kindDeck);
      final other = kinds.whooshes.firstWhere(
        (sound) => sound.hash != pick().sound.hash,
      );
      await tester.tap(find.byKey(const ValueKey("inspector_choose")));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey("choose:${other.hash}")));
      await tester.pump(100.ms);
      await tester.tap(find.byKey(const ValueKey("choose:edit")));
      await tester.pumpAndSettle();
      expect(
        (
          find.byKey(const ValueKey("sound_chooser")).evaluate().length,
          studio.waveform?.sound.hash,
        ),
        (0, other.hash),
        reason: "the sound just chosen should open in the waveform editor",
      );
    });

    testWidgets("a sound tried here plays its movement to the end", (
      tester,
    ) async {
      await open(tester, _slideDeck);
      final before = pick();
      final beat = studio.timeline.stages.single.beats.single;
      studio
        ..triesSounds = true
        ..choosing = before.key
        ..audition(before.sound);
      await tester.pump();
      final last = [before.end, beat.end].reduce((a, b) => a > b ? a : b);
      expect(
        beat.end > before.end,
        isTrue,
        reason: "the movement should outlast its sound here",
      );
      studio.advance(last + 900.ms - studio.playhead);
      expect(
        (studio.trying, studio.playhead),
        (true, last + 900.ms),
        reason: "the slide should show the whole movement and a moment more",
      );
      studio.advance(200.ms);
      await tester.pumpAndSettle();
      expect(
        (studio.trying, studio.playhead),
        (false, before.lands),
        reason: "the playhead should then go back to the moment",
      );
      studio.choosing = null;
      await tester.pumpAndSettle();
    });

    testWidgets("it plays slower or faster on its moment", (tester) async {
      await open(tester, _kindDeck);
      final before = pick();
      final slider = find.byKey(const ValueKey("inspector_speed"));
      await tester.ensureVisible(slider);
      final drag = await tester.startGesture(tester.getCenter(slider));
      await drag.moveBy(const Offset(20, 0));
      await drag.moveBy(const Offset(20, 0));
      await tester.pump();
      expect(
        (pick().stretch > 1, pick().played < before.played, studio.canUndo),
        (true, true, false),
        reason: "the clip should show its new length before the drag ends",
      );
      await drag.up();
      await tester.pumpAndSettle();
      expect(
        (pick().stretch > 1, studio.canUndo),
        (true, true),
        reason: "the end of the drag should keep the speed as one edit",
      );

      await tester.tap(find.text("${pick().stretch.toStringAsFixed(2)}×"));
      await tester.pumpAndSettle();
      await tester.enterText(typedIn("Speed"), "9");
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(
        find.text("Enter 0.25 to 4×."),
        findsOneWidget,
        reason: "a speed out of reach should say what is possible",
      );
      await tester.enterText(typedIn("Speed"), "0,5");
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      final slow = pick();
      expect(
        (slow.stretch, slow.lands, slow.part, slow.clip.sound),
        (.5, before.lands, before.part, PinnedSound(before.sound.hash)),
        reason: "half the speed should play the same part on the same moment",
      );
      expect(
        (slow.played - before.played * 2).abs(),
        lessThan(3.ms),
        reason: "half the speed should take twice as long",
      );

      studio.setPart(slow, ClipField.cutOut, slow.part.end - 40.ms);
      await tester.pumpAndSettle();
      expect(
        (
          (pick().stretch - .5).abs() < .01,
          (slow.played - pick().played - 80.ms).abs() < 3.ms,
        ),
        (true, true),
        reason: "a part chosen later should keep the speed",
      );

      studio.setSpeed(pick(), 1);
      await tester.pumpAndSettle();
      expect(
        (pick().stretch, pick().clip.fit, pick().clip.length),
        (1.0, null, null),
        reason: "a speed of one should play the sound as recorded",
      );
    });

    testWidgets("a sound cut by its beat keeps its part at another speed", (
      tester,
    ) async {
      await open(tester, _strokeDeck);
      final before = pick();
      studio.setSpeed(before, 2);
      await tester.pumpAndSettle();
      final fast = pick();
      expect(
        (
          (fast.part.end - before.part.end).abs() < 2.ms,
          (fast.played * 2 - before.played).abs() < 4.ms,
          fast.lands,
          fast.fadeOut,
        ),
        (true, true, before.lands, before.fadeOut * .5),
        reason: "what was heard should play in half the time",
      );
      studio.setSpeed(fast, 1);
      await tester.pumpAndSettle();
      expect(
        ((pick().played - before.played).abs() < 2.ms, pick().stretch),
        (true, 1.0),
        reason: "as recorded, the same part should last as long as before",
      );
    });

    testWidgets("it stretches to its beat", (tester) async {
      await open(tester, _slideDeck);
      final before = pick();
      await tester.tap(find.byKey(const ValueKey("inspector_fit_stretch")));
      await tester.pumpAndSettle();
      final after = pick();
      expect(
        (after.end - after.beatEnd!).abs(),
        lessThan(5.ms),
        reason: "a stretched sound should end when its beat does",
      );
      expect(
        (after.lands, after.sound),
        (before.lands, before.sound),
        reason: "it should still hit on its moment, with the same sound",
      );
    });
  });

  testWidgets("a sound of the talk can be chosen for a beat", (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final kinds = ScreenTalk(library: true);
    addTearDown(kinds.delete);
    final recorded = File("${kinds.folder}/tock.wav")
      ..writeAsBytesSync(
        wavOf([for (var i = 0; i < 9600; i++) i % 90], rate: 48000),
      );
    final tock = recorded.measuredWav(name: "tock");
    StudioStore.open(kinds.db)
      ..apply(
        StudioChange(
          [RowEdit.sound(tock.hash, tock)],
          audio: {tock.hash: recorded.path},
        ),
        folder: kinds.folder,
      )
      ..close();
    kinds.follow();
    final studio = await tester.openStudio(kinds, deck: _kindDeck);
    studio.selectPlacement(
      studio.timeline.clips.singleWhere((placed) => placed.kind != null),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("inspector_choose")));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey("choose:search")), "tock");
    await tester.pump(100.ms);
    await tester.tap(find.byKey(ValueKey("choose:${tock.hash}")));
    await tester.pump(100.ms);
    expect(
      kinds.audio.played.last.map((mix) => mix.placed.sound.hash),
      contains(tock.hash),
      reason: "choosing a sound should let the presenter hear it",
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(
      (
        find.byKey(const ValueKey("sound_chooser")).evaluate().length,
        studio.timeline.clips.singleWhere((p) => p.kind != null).sound.hash,
        studio.layer.library.sounds.containsKey(tock.hash),
        studio.layer.library.groupOf("whoosh").contains(tock),
      ),
      (0, tock.hash, true, false),
      reason: "Enter should use it here only, and keep it in the library",
    );
  });

  testWidgets("a sound that cannot be used keeps the chooser open", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final kinds = ScreenTalk(library: true);
    addTearDown(kinds.delete);
    final studio = await tester.openStudio(kinds, deck: _kindDeck);
    studio.selectPlacement(
      studio.timeline.clips.singleWhere((placed) => placed.kind != null),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("inspector_choose")));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey("choose:search")), "tick");
    await tester.pump(100.ms);
    final lost = File("${kinds.folder}/${kinds.tick.file}");
    if (lost.existsSync()) lost.deleteSync();
    await tester.tap(find.byKey(ValueKey("choose:${kinds.tick.hash}")));
    await tester.pump(100.ms);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    for (var frame = 0; frame < 30; frame++) {
      await tester.pump(16.ms);
    }
    expect(
      (
        find.byKey(const ValueKey("sound_chooser")).evaluate().length,
        studio.error != null,
        studio.timeline.clips.singleWhere((p) => p.kind != null).sound.hash ==
            kinds.tick.hash,
      ),
      (1, true, false),
      reason: "the chooser should stay to say what went wrong",
    );
  });

  testWidgets("music loops, stops at a beat and fades over", (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await tester.openStudio(talk)
      ..insert(talk.tick, ClipTrack.music, Duration.zero);
    await tester.pumpAndSettle();
    PlacedClip music() => studio.timeline.clips.singleWhere(
      (p) => p.clip.track == ClipTrack.music,
    );
    await tester.ensureVisible(find.byKey(const ValueKey("inspector_loop")));
    await tester.tap(find.byKey(const ValueKey("inspector_loop")));
    await tester.pumpAndSettle();
    expect(
      (music().loops, music().end),
      (true, studio.timeline.length),
      reason: "a loop should play until the talk ends",
    );
    expect(
      find.byKey(const ValueKey("grip:out_ms")),
      findsNothing,
      reason: "a loop has no end of its own to drag",
    );
    final round = music().kept;
    studio.setSpeed(music(), 2);
    await tester.pumpAndSettle();
    expect(
      (music().loops, (music().kept * 2 - round).abs() < 3.ms, music().end),
      (true, true, studio.timeline.length),
      reason: "a faster loop should play shorter rounds until the talk ends",
    );
    studio.setSpeed(music(), 1);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey("inspector_until")));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Stage · orbit"));
    await tester.pumpAndSettle();
    final orbit = studio.timeline.stages.last.start;
    expect(
      (music().fadeAt, music().end),
      (orbit, orbit + music().clip.handover),
      reason: "the music should fade out where the stage starts",
    );
  });

  testWidgets("a kind without sounds shows where one belongs and takes one", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final kinds = ScreenTalk(library: true);
    addTearDown(kinds.delete);
    final studio = await tester.openStudio(kinds, deck: _chimeDeck);
    final spot = find.byKey(const ValueKey("silent:Kinds/hit/swoosh"));
    expect(
      find.descendant(of: spot, matching: find.textContaining("chime")),
      findsOneWidget,
      reason: "the empty spot should name the kind of sound that belongs there",
    );

    await tester.tap(spot);
    await tester.pumpAndSettle();
    final saved = kinds.whooshes.first;
    await tester.tap(find.byKey(ValueKey("choose:${saved.hash}")));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("choose:everywhere")));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("choose:use")));
    await tester.pumpAndSettle();
    kinds.follow();
    await tester.pumpAndSettle();
    expect(
      studio.timeline.clips.singleWhere((p) => p.kind != null).sound.hash,
      saved.hash,
      reason: "a sound given to the kind should play at the beat by itself",
    );
    expect(
      studio.layer.library.groupOf("whoosh"),
      contains(saved),
      reason: "the sound should stay in the kinds it was in",
    );
    expect(spot, findsNothing, reason: "the spot should be filled");
  });

  testWidgets("one automatic sound can stay silent and play again", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final kinds = ScreenTalk(library: true);
    addTearDown(kinds.delete);
    final studio = await tester.openStudio(kinds, deck: _kindDeck);
    const key = "Kinds/hit/swoosh";
    await tester.tap(
      find.byKey(const ValueKey("clip:$key:$key")),
      buttons: kSecondaryButton,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("choose:silent")));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("choose:use")));
    await tester.pumpAndSettle();
    expect(
      (studio.timeline.clips.length, studio.timeline.silentHits.single.muted),
      (0, true),
      reason: "the beat should play nothing and say it is muted",
    );

    await tester.tap(find.byKey(const ValueKey("silent:$key")));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("choose:auto")));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("choose:use")));
    await tester.pumpAndSettle();
    kinds.follow();
    await tester.pump();
    expect(
      (studio.timeline.silentHits.length, kinds.read().clips.pickRowOf(key)),
      (0, null),
      reason: "playing again should leave no change behind",
    );
  });

  testWidgets("a pinned pick's cut past its library sound is refused", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final kinds = ScreenTalk(library: true);
    addTearDown(kinds.delete);
    final studio = await tester.openStudio(kinds, deck: _kindDeck);
    const key = "Kinds/hit/swoosh";
    studio.pin(key, kinds.whooshes.first);
    await tester.pumpAndSettle();
    kinds.follow();
    await tester.pump();
    final pinned = kinds.read().clips.singleWhere(
      (clip) => clip.track == ClipTrack.pick,
    );

    studio.setClip(pinned.copyWith(cutIn: () => 10.seconds));
    await tester.pumpAndSettle();
    kinds.follow();
    await tester.pump();
    expect(
      studio.error,
      contains("keeps nothing"),
      reason: "the studio should say the cut keeps nothing of the sound",
    );
    expect(
      kinds.read().clips.singleWhere((clip) => clip.track == ClipTrack.pick),
      pinned,
      reason: "a cut past the pinned sound should not be written",
    );
  });
}
