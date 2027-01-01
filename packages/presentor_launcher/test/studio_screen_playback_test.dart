import "dart:async";

import "package:flutter/gestures.dart" show kSecondaryButton;
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_selection.dart";

import "studio_talk.dart";

/// [cues] on a clock that starts at [start].
List<StudioCue> _from(List<StudioCue> cues, Duration start) => [
  for (final (:key, :kind, :at) in cues) (key: key, kind: kind, at: at - start),
];

void main() {
  late ScreenTalk talk;

  setUp(() => talk = ScreenTalk());
  tearDown(() => talk.delete());

  testWidgets("audio edits reuse the play unless a hold changes", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    final play = studio.play;
    studio
      ..select(const SelectedClip("tick"))
      ..nudge(1);
    await tester.pumpAndSettle();
    expect(
      studio.play,
      same(play),
      reason: "An audio offset does not recompile the deck",
    );
    studio.setHold("Launch/intro", 3.seconds);
    await tester.pumpAndSettle();
    expect(
      studio.play,
      isNot(same(play)),
      reason: "Changing the timing must rebuild the play",
    );
  });

  testWidgets("monitor mix changes live and solo restores prior mutes", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    final before = talk.read();
    final sounds = find.byKey(const ValueKey("monitor:Sounds"));
    final voice = find.byKey(const ValueKey("monitor:Voice"));
    studio.togglePlay();
    await tester.pump();
    await tester.tap(sounds);
    await tester.pump();
    expect(
      talk.audio.played.last.single.placed.clip.track,
      ClipTrack.voice,
      reason: "Muting Sounds restarts only the audible mix",
    );
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.tap(sounds);
    await tester.pump();
    expect(
      talk.audio.played.last.single.placed.clip.track,
      ClipTrack.sound,
      reason: "Solo should temporarily bypass the lane mute",
    );
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.tap(sounds);
    await tester.pump();
    expect(
      talk.audio.played.last.single.placed.clip.track,
      ClipTrack.voice,
      reason: "Leaving solo restores exactly the previous lanes",
    );
    studio.togglePlay();
    await tester.pump();
    await tester.tap(voice, buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text("Hear all tracks"));
    await tester.pumpAndSettle();
    expect(
      studio.monitorMix,
      hasLength(3),
      reason: "The lane menu restores the mix",
    );
    expect(
      talk.read(),
      before,
      reason: "Preview controls leave the saved talk untouched",
    );
    expect(
      studio.canUndo,
      isFalse,
      reason: "Listening does not displace a real edit from undo",
    );
  });

  testWidgets("solo preview starts under the head and Space stops it", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    studio
      ..select(const SelectedClip("Launch/intro"))
      ..seek(500.ms, sound: false);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip("Listen"));
    await tester.pump();
    expect(
      talk.audio.played.last.single.seek,
      500.ms,
      reason: "Listen starts at the selected point in the take",
    );
    expect(
      studio.listening,
      isTrue,
      reason: "The transport should show a stop button during audition",
    );
    final calls = talk.audio.played.length;
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(studio.listening, isFalse, reason: "Space ends the audition");
    expect(
      talk.audio.played,
      hasLength(calls),
      reason: "Stopping must not play the full mix",
    );
    expect(
      studio.playhead,
      500.ms,
      reason: "Auditioning does not disturb the edit point",
    );
  });

  testWidgets("the launcher's timeline is the film's", (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await tester.openStudio(talk);
    final timeline = studio.timeline;
    await tester.pumpWidget(const SizedBox());

    final filmed = launchDeck
        .withStudio(talk.read())
        .copyWith(autoplay: const Autoplay(loop: false));
    final cues = <StudioCue>[];
    final starts = <PresentationPosition, Duration>{};
    await tester.pumpWidget(MaterialApp(home: Builder(builder: filmed.build)));
    final presentor =
        tester.widget<PresentationData>(find.byType(PresentationData)).presentor
          ..listen((event) {
            if (event case PresentationCue(:final cue)) cues.add(cue);
          });
    await tester.pump();
    final frame = (1000 / 60).ms;
    final start = presentor.elapsed;
    for (var count = 0; frame * count < timeline.length + 1.seconds; count++) {
      starts.putIfAbsent(
        presentor.position.value,
        () => presentor.elapsed - start,
      );
      await tester.pump(frame);
    }

    for (final stage in timeline.stages) {
      expect(
        ((starts[stage.position] ?? Duration.zero) - stage.start).abs(),
        lessThanOrEqualTo(frame),
        reason:
            "the studio should start ${stage.key} where the film shows it, "
            "within a frame",
      );
    }
    final heard = [
      for (final placed in placeClips(_from(cues, start), talk.read().clips))
        (placed.clip.id, placed.key),
    ];
    expect(
      [for (final placed in timeline.clips) (placed.clip.id, placed.key)],
      heard,
      reason: "the studio should place the clips the film plays",
    );
    final film = {
      for (final placed in placeClips(_from(cues, start), talk.read().clips))
        placed.clip.id: placed.start,
    };
    for (final placed in timeline.clips) {
      expect(
        (film[placed.clip.id]! - placed.start).abs(),
        lessThanOrEqualTo(frame),
        reason: "${placed.clip.id} should start where the film starts it",
      );
    }
  });

  testWidgets("play from the playhead plays each clip at its placed time", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await tester.openStudio(talk);
    final tick = studio.timeline.clips.firstWhere(
      (placed) => placed.clip.id == "tick",
    );
    final voice = studio.timeline.clips.firstWhere(
      (placed) => placed.clip.track == ClipTrack.voice,
    );
    studio.seek(500.ms, sound: false);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();

    final plays = talk.audio.played.last;
    final byId = {for (final play in plays) play.placed.clip.id: play};
    expect(
      byId["Launch/intro"]?.delay,
      Duration.zero,
      reason: "the voice playing at the playhead starts at once",
    );
    expect(
      byId["Launch/intro"]?.seek,
      500.ms - voice.start,
      reason: "the voice starts as far into its sound as the playhead is",
    );
    expect(
      byId["tick"]?.delay,
      tick.start - 500.ms,
      reason: "the tick starts when the timeline places it, after the playhead",
    );
    expect(
      tick.start,
      studio.timeline.stageOf(0, 1)!.beats.single.start + 100.ms,
      reason: "the tick is placed 100 ms after its beat starts",
    );
    await tester.pump(200.ms);
    expect(
      studio.playhead,
      greaterThan(500.ms),
      reason: "the playhead moves on while it plays",
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(talk.audio.stops, greaterThan(0), reason: "space again stops");
  });

  testWidgets(
    "a failed start stops the transport instead of looping silently",
    (tester) async {
      final studio = await tester.openStudio(talk);
      final first = talk.audio.loading = Completer<void>();
      studio.togglePlay();
      first.completeError(StateError("Audio device disconnected"));
      await tester.pump();
      await tester.pump(500.ms);
      expect(
        studio.playing,
        isFalse,
        reason: "An unavailable device must stop playback",
      );
      expect(
        studio.playhead,
        Duration.zero,
        reason: "A retry should start at the same time",
      );
      expect(
        studio.error,
        contains("device disconnected"),
        reason: "The presenter should see why playback stopped",
      );
    },
  );

  testWidgets("the clock waits for the current mix after a seek", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk);
    final first = talk.audio.loading = Completer<void>();
    studio.togglePlay();
    await tester.pump(500.ms);
    expect(
      studio.playhead,
      Duration.zero,
      reason: "A cold decode must not put the slide ahead of narration",
    );
    final next = talk.audio.loading = Completer<void>();
    studio.seek(400.ms);
    first.complete();
    await tester.pump(500.ms);
    studio.advance(100.ms);
    expect(
      studio.playhead,
      400.ms,
      reason: "An older load cannot release the new playback clock",
    );
    next.complete();
    await tester.pump();
    await tester.pump(100.ms);
    expect(
      studio.playhead,
      500.ms,
      reason: "Time advances only after the new mix starts",
    );
    studio.togglePlay();
    await tester.pump();
  });

  testWidgets("a missing audio file mutes only its clip and is said once", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await tester.openStudio(talk);
    talk.audio.missing.add(talk.tick.hash);

    studio
      ..seek(Duration.zero, sound: false)
      ..togglePlay();
    await tester.pump();
    expect(
      [for (final play in talk.audio.played.last) play.placed.clip.id],
      containsAll(["Launch/intro", "tick"]),
      reason: "every clip is asked to play; the audio mutes the missing one",
    );
    expect(
      studio.toast,
      contains("Cannot play tick"),
      reason: "the studio should say which sound cannot play",
    );
    studio.togglePlay();
    await tester.pump(StudioController.toastTime);
    studio.togglePlay();
    await tester.pump();
    expect(
      studio.toast,
      isNull,
      reason: "a sound that still cannot play is said only once",
    );
    studio.togglePlay();

    talk.audio.missing.clear();
    studio.togglePlay();
    await tester.pump();
    talk.audio.missing.add(talk.tick.hash);
    studio
      ..togglePlay()
      ..togglePlay();
    await tester.pump();
    expect(
      studio.toast,
      contains("Cannot play tick"),
      reason: "a sound that played and went missing again is said again",
    );
    studio.togglePlay();
    await tester.pump(StudioController.toastTime);
  });

  testWidgets("scrubbing plays the sound under the playhead for a moment", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await tester.openStudio(talk);
    final voice = studio.timeline.clips.firstWhere(
      (placed) => placed.clip.track == ClipTrack.voice,
    );

    studio.seek(voice.start + 300.ms);
    await tester.pump();
    final scrub = talk.audio.played.last.single;
    expect(scrub.placed.clip.id, "Launch/intro", reason: "the voice sounds");
    expect(scrub.delay, Duration.zero, reason: "a scrub sounds at once");
    expect(scrub.seek, 300.ms, reason: "from the playhead into the voice");
    expect(
      scrub.plays,
      ClipMix.scrubLength,
      reason: "a scrub sounds for its length",
    );

    studio.seek(voice.end - 50.ms);
    await tester.pump();
    expect(
      talk.audio.played.last.single.plays,
      50.ms,
      reason: "a scrub at the end of a clip stops where the clip ends",
    );
    final count = talk.audio.played.length;
    studio.seek(voice.start + 10.ms, sound: false);
    await tester.pump();
    expect(
      talk.audio.played,
      hasLength(count),
      reason: "a seek without sound plays nothing",
    );
  });
}
