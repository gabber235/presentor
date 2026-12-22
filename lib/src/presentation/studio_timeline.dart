import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";

/// Every stage, beat and mark of a play of a deck with its times, where
/// each value comes from, and the clips placed on them ([placeClips]): the
/// one timeline that `presentor studio show` prints, the launcher's studio
/// draws and plays, and a film mixes.
///
/// Each stage, beat and mark says, per setting of its kind
/// ([StudioSetting.kind]), where it comes from ([StudioLayer.sourceOf]):
/// the studio, the code, or for the hold of a stage its voice gives, the
/// voice. Each stage and beat lists the clips that play with it, at its
/// start, a mark or its end, placed as a film places them, each with where
/// it starts on the talk's clock; the clips on a key no play reaches for
/// their track ([ClipTrack.reaches]) are [unreachedClips], and so are the
/// rows of the pick track on a key no sound of a beat hits. A beat's
/// sounds ([Beat.sounds]) are clips declared in code: each lists its pick,
/// from the library of [StudioLayer.library] or the library sound a pick
/// row pins. The kinds the library has no sounds for are [silentKinds],
/// and play nothing; pins of a sound the library lacks are [unknownPins],
/// pins of a sound of another kind's group are [strayPins], and picks
/// whose cut keeps nothing of their sound are [emptyPicks].
///
/// Times are on the talk's clock: a slide starts where the one before it
/// ended, a stage at the press that starts it and lasts its
/// [ScriptStep.length]: its hold, or without one what the play's pacing
/// gives it. A beat starts on the talk's clock too; a mark lies at its
/// time within its beat.
@immutable
class StudioTimeline {
  const StudioTimeline._(
    this.play,
    this.slides,
    this.clips,
    this.kinds,
    this.silentHits,
    this.unreached,
    this.unreachedClips,
    this.silentKinds,
    this.unknownPins,
    this.strayPins,
    this.emptyPicks,
    this._shown,
  );

  /// The timeline of [deck] as a film films it, the launcher's studio shows
  /// it and `presentor studio show` prints it: played with its studio layer
  /// ([Deck.studio]) and [knobs] over its own overrides, and each stage
  /// without a hold paced as the deck's [Autoplay] paces it, or the
  /// default [Autoplay] for a deck without one. [json] and [text] show the
  /// [slides] given (by index from 0), or every slide. [includeMuted]
  /// keeps muted clips visible for editing.
  factory StudioTimeline.filmed(
    Deck deck, {
    Overrides knobs = Overrides.none,
    Iterable<int>? slides,
    bool includeMuted = false,
  }) => StudioTimeline.of(
    Playthrough(
      deck.slides,
      overrides: deck.playedOverrides.merge(knobs),
      pacing: (deck.autoplay ?? const Autoplay()).pacing,
    ),
    studio: deck.studio ?? StudioLayer.none,
    slides: slides,
    includeMuted: includeMuted,
  );

  /// The timeline of [play], a play of the deck with its studio layer
  /// merged over its own overrides ([Deck.playedOverrides]). [studio] is
  /// what the studio file gives: its settings, and its clips, which are
  /// placed on the stage or beat they play with. [json] and [text] show
  /// the [slides] given (by index from 0), or every slide.
  ///
  /// A chapter that [play] has not played yet stands as it is expected
  /// ([Playthrough.expectedSteps]).
  factory StudioTimeline.of(
    Playthrough play, {
    required StudioLayer studio,
    Iterable<int>? slides,
    bool includeMuted = false,
  }) {
    final cues = <StudioCue>[];
    final kinds = <String, SoundKind>{};
    final keys = <StudioKind, Set<String>>{};
    final shapes = <_SlideShape>[];
    var nextFrame = 0;
    for (var chapter = 0; chapter < play.slides.length; chapter++) {
      final steps = play.expectedSteps(chapter);
      final slideFrame = nextFrame;
      if (steps.isNotEmpty) nextFrame += steps.last.endFrame;
      final slideStart = Animator.timeOf(slideFrame);
      shapes.add((
        chapter: chapter,
        frame: slideFrame,
        start: slideStart,
        steps: steps,
      ));
      for (final step in steps) {
        final stageStart = Animator.timeOf(slideFrame + step.startFrame);
        if (step.key case final key?) {
          cues.add((key: key, kind: StudioKind.stage, at: stageStart));
          (keys[StudioKind.stage] ??= {}).add(key);
        }
        for (final beat in step.beats) {
          final beatStart = stageStart + beat.start;
          for (final cue in beat.cues) {
            cues.add((key: cue.key, kind: cue.kind, at: beatStart + cue.at));
            (keys[cue.kind] ??= {}).add(cue.key);
          }
          kinds.addAll(beat.sounds);
        }
      }
    }
    final placed = placeClips(
      cues,
      studio.clips,
      kinds: kinds,
      library: studio.library,
      includeMuted: includeMuted,
    );
    final byKey = <String, List<PlacedClip>>{};
    for (final clip in placed) {
      (byKey[clip.key] ??= []).add(clip);
    }
    StudioSource from(StudioSetting setting, String key) =>
        studio.sourceOf(setting, key);
    final timelineSlides = [
      for (final (:chapter, :frame, :start, :steps) in shapes)
        TimelineSlide._(
          index: chapter,
          id: play.slides[chapter].id,
          start: start,
          stages: [
            for (final (index, step) in steps.indexed)
              TimelineStage._(
                slide: chapter,
                index: index,
                key: step.key ?? "",
                start: Animator.timeOf(frame + step.startFrame),
                length:
                    Animator.timeOf(frame + step.endFrame) -
                    Animator.timeOf(frame + step.startFrame),
                hold: step.hold,
                rests: step.duration,
                holdFrom: from(StudioSetting.hold, step.key ?? ""),
                clips: byKey[step.key ?? ""] ?? const [],
                beats: [
                  for (final beat in step.beats)
                    TimelineBeat._(
                      key: beat.key,
                      start:
                          Animator.timeOf(frame + step.startFrame) + beat.start,
                      length: beat.length,
                      sounds: beat.sounds,
                      lengthFrom: from(StudioSetting.length, beat.key),
                      wait: beat.wait,
                      waitFrom: from(StudioSetting.wait, beat.key),
                      marks: [
                        for (final MapEntry(key: mark, value: at)
                            in beat.marks.entries)
                          (
                            key: mark,
                            at: at,
                            atFrom: from(StudioSetting.at, mark),
                          ),
                      ],
                      clips: [for (final cue in beat.cues) ...?byKey[cue.key]]
                        ..sort((a, b) => a.start.compareTo(b.start)),
                    ),
                ],
              ),
          ],
        ),
    ];
    bool reached(StudioKind kind, String key) =>
        (keys[kind] ?? const {}).any((found) => ScriptKey.covers(key, found));
    bool hit(StudioKind kind, String key) =>
        kinds.keys.any((found) => ScriptKey.covers(key, found));
    final rows = {for (final clip in studio.clips) clip.id: clip};
    bool reachedClip(StudioClip clip) {
      final root = clip.rootIn(rows);
      return root != null &&
          (root.key == StudioClip.fixed ||
              root.track.reaches(
                root.key,
                root.track == ClipTrack.pick ? hit : reached,
              ));
    }

    return StudioTimeline._(
      play,
      List.unmodifiable(timelineSlides),
      List.unmodifiable(placed),
      Map.unmodifiable(kinds),
      List.unmodifiable(_silentHits(cues, kinds, placed, studio.clips)),
      studio.settings.unreachedIn(play),
      List.unmodifiable([
        for (final clip in studio.clips)
          if (!reachedClip(clip)) clip,
      ]),
      List.unmodifiable(
        studio.library.silentKindsOf([
          for (final kind in kinds.values) kind.name,
        ]),
      ),
      List.unmodifiable([
        for (final clip in studio.clips)
          if (clip.sound case PinnedSound(
            :final hash,
          ) when !studio.library.sounds.containsKey(hash))
            clip,
      ]),
      List.unmodifiable([
        for (final clip in placed)
          if ((clip.kind, clip.clip.sound) case (
            final kind?,
            PinnedSound(),
          ) when studio.library.strays(clip.sound, kind.name))
            clip,
      ]),
      List.unmodifiable([
        for (final clip in placed)
          if (clip.kind != null &&
              clip.clip.fromIn(clip.sound) >= clip.clip.toIn(clip.sound))
            clip,
      ]),
      slides?.toSet(),
    );
  }

  /// The play the timeline was built from, which shows the slides at each
  /// moment of it.
  final Playthrough play;

  /// Every slide of the play, in order.
  final List<TimelineSlide> slides;

  /// Every clip as the play places it, in the order they start.
  final List<PlacedClip> clips;

  /// The sound kinds the play's beats hit ([Beat.sounds]), by the key of
  /// the cue each plays at: the clips the code declares on the pick track,
  /// as [placeClips] takes them.
  final Map<String, SoundKind> kinds;

  /// The moments a beat hits a sound kind and nothing plays, in the order
  /// they come: the library has no sound for the kind, the pick's sound is
  /// gone, or the pick is muted.
  final List<SilentHit> silentHits;

  static List<SilentHit> _silentHits(
    List<StudioCue> cues,
    Map<String, SoundKind> kinds,
    List<PlacedClip> placed,
    List<StudioClip> rows,
  ) {
    final heard = {
      for (final clip in placed)
        if (clip.kind != null) clip.key,
    };
    return [
      for (final cue in cues)
        if (kinds[cue.key] case final kind? when !heard.contains(cue.key))
          (
            key: cue.key,
            kind: kind,
            at: cue.at,
            muted: rows.pickRowOf(cue.key)?.muted ?? false,
          ),
    ]..sort((a, b) => a.at.compareTo(b.at));
  }

  /// The studio settings that no stage, beat or mark of the play has.
  final UnreachedKeys unreached;

  /// The clips on a key no play reaches for their track.
  final List<StudioClip> unreachedClips;

  /// The names of the sound kinds the play's beats hit that the library
  /// has no sounds for, sorted: they play nothing until the library has a
  /// group of them.
  final List<String> silentKinds;

  /// The rows of the pick track that pin a sound the library does not
  /// have: they play nothing until it has it again.
  final List<StudioClip> unknownPins;

  /// The picks, as placed, pinned to a sound of the library that is in
  /// another kind's group and not in the group of the kind their cue hits,
  /// such as after the code changed the beat's kind: they play the old
  /// kind's sound. A pinned sound in no group, such as one removed from its
  /// group and kept until a prune, is no stray.
  final List<PlacedClip> strayPins;

  /// The picks, as placed, whose cut keeps nothing of the sound they play,
  /// such as a cut in past the end of the library sound they are pinned
  /// to: they play nothing. A cut out past its end, which writes refuse,
  /// still plays the sound to its end, so it is no empty pick.
  final List<PlacedClip> emptyPicks;

  final Set<int>? _shown;

  /// How long the play lasts: where its last slide ends.
  Duration get length => slides.isEmpty ? Duration.zero : slides.last.end;

  /// The output frames to encode, including [skip] and excluding [stop].
  /// A selection rounds to the nearest output frames, with at least one
  /// frame for a short excerpt. The last frame covers any remaining time.
  ({int skip, int stop}) filmFrames(
    int fps, {
    ({Duration start, Duration end})? range,
  }) {
    if (fps <= 0 || Animator.framesPerSecond % fps != 0) {
      throw ArgumentError.value(
        fps,
        "fps",
        "Choose a divisor of ${Animator.framesPerSecond}",
      );
    }
    final stride = Animator.framesPerSecond ~/ fps;
    final frames = Animator.frameOf(length);
    final last = frames == 0 ? 1 : (frames + stride - 1) ~/ stride;
    if (range == null) return (skip: 0, stop: last);
    if (range.start.isNegative ||
        range.start >= length ||
        range.start >= range.end) {
      throw const FormatException(
        "Choose a range containing at least one frame of the talk",
      );
    }
    int frameAt(Duration time) =>
        (time.inMicroseconds * fps / Duration.microsecondsPerSecond).round();
    final skip = frameAt(range.start).clamp(0, last - 1);
    final stop = range.end >= length
        ? last
        : frameAt(range.end).clamp(skip + 1, last);
    return (skip: skip, stop: stop);
  }

  /// Every stage of the play, in order.
  Iterable<TimelineStage> get stages => slides.expand((slide) => slide.stages);

  /// The stage that is up at [time] on the talk's clock and how long after
  /// its press [time] lies, clamped to the play: before the start it is
  /// the first stage at its press, past the end the last stage at its end.
  ({TimelineStage stage, Duration within})? at(Duration time) {
    final all = stages.toList();
    if (all.isEmpty) return null;
    if (time <= Duration.zero) return (stage: all.first, within: Duration.zero);
    for (final stage in all) {
      if (time < stage.end) return (stage: stage, within: time - stage.start);
    }
    final last = all.last;
    return (stage: last, within: last.length);
  }

  /// The stage [stage] of slide [slide], both from 0, or null when the
  /// play has no such stage.
  TimelineStage? stageOf(int slide, int stage) =>
      slides.elementAtOrNull(slide)?.stages.elementAtOrNull(stage);

  /// The timeline as JSON: `slides`, each with its `stages`, each with its
  /// `beats`, each with its `marks`, and the studio settings no play
  /// reaches under `unreached`, by setting, such as `hold`.
  Map<String, Object?> get json => {
    "slides": [
      for (final slide in _shownSlides)
        {
          "slide": slide.index + 1,
          "id": slide.id,
          "startMs": slide.start.inMilliseconds,
          "stages": [for (final stage in slide.stages) stage._json],
        },
    ],
    if (clips.any((c) => c.key == StudioClip.fixed))
      "fixedClips": [
        for (final c in clips)
          if (c.key == StudioClip.fixed) _clipJson(c),
      ],
    "unreached": unreached.toJson(),
    "unreachedClips": [
      for (final clip in unreachedClips)
        {"id": clip.id, "key": clip.key, "track": clip.track.name},
    ],
    "kinds": {
      for (final MapEntry(key: cue, value: kind) in kinds.entries)
        cue: {"name": kind.name, "importance": kind.importance.name},
    },
    "silentKinds": silentKinds,
    "unknownPins": [
      for (final clip in unknownPins)
        {"key": clip.key, "sound": clip.sound.hash},
    ],
    "strayPins": [for (final clip in strayPins) _pickJson(clip)],
    "emptyPicks": [for (final clip in emptyPicks) _pickJson(clip)],
  };

  static Map<String, Object?> _pickJson(PlacedClip placed) => {
    "key": placed.key,
    "sound": placed.sound.hash,
    "kind": placed.kind?.name,
  };

  /// The timeline as text, one line per slide, stage, beat, mark and clip.
  String get text => [
    for (final slide in _shownSlides) ...[
      "${slide.index + 1}  ${slide.id}  at ${_seconds(slide.start)}",
      for (final stage in slide.stages) ...stage._lines,
    ],
    for (final c in clips)
      if (c.key == StudioClip.fixed) _clipLine(c),
    for (final line in unreached.describe()) "studio: $line",
    for (final clip in unreachedClips)
      if (clip.track == ClipTrack.pick)
        "studio: no sound of a beat plays at ${clip.key}, so its pick row "
            "changes nothing"
      else
        "studio: no ${clip.track.keysWord} has the key ${clip.key} for the "
            "${clip.track.name} clip ${clip.id}",
    for (final kind in silentKinds)
      "studio: the sound library has no sounds of the kind $kind, so it "
          "plays nothing",
    for (final clip in unknownPins)
      "studio: the pick at ${clip.key} pins the sound ${clip.sound.hash}, "
          "which the sound library does not have, so it plays nothing",
    for (final clip in strayPins)
      "studio: the pick at ${clip.key} pins ${clip.sound.name}, which is no "
          "sound of the ${clip.kind?.name} group its beat now hits",
    for (final clip in emptyPicks)
      "studio: the cut of the pick at ${clip.key} keeps nothing of "
          "${clip.sound.name}, so it plays nothing",
  ].join("\n");

  Iterable<TimelineSlide> get _shownSlides => switch (_shown) {
    final shown? => slides.where((slide) => shown.contains(slide.index)),
    null => slides,
  };

  @override
  bool operator ==(Object other) =>
      other is StudioTimeline &&
      listEquals(other.slides, slides) &&
      listEquals(other.clips, clips) &&
      listEquals(other.silentHits, silentHits) &&
      listEquals(other.unreachedClips, unreachedClips) &&
      listEquals(other.silentKinds, silentKinds) &&
      listEquals(other.unknownPins, unknownPins) &&
      listEquals(other.strayPins, strayPins) &&
      listEquals(other.emptyPicks, emptyPicks);

  @override
  int get hashCode => Object.hash(
    Object.hashAll(slides),
    Object.hashAll(clips),
    Object.hashAll(silentHits),
    Object.hashAll(unreachedClips),
    Object.hashAll(silentKinds),
    Object.hashAll(unknownPins),
    Object.hashAll(strayPins),
    Object.hashAll(emptyPicks),
  );
}

/// A moment a beat hits the sound kind [kind] and nothing plays: the [key]
/// of its cue, when it comes on the talk's clock ([at]), and whether its
/// pick is [muted] rather than without a sound.
typedef SilentHit = ({String key, SoundKind kind, Duration at, bool muted});

typedef _SlideShape = ({
  int chapter,
  int frame,
  Duration start,
  List<ScriptStep> steps,
});

/// One slide of a [StudioTimeline].
@immutable
class TimelineSlide {
  const TimelineSlide._({
    required this.index,
    required this.id,
    required this.start,
    required this.stages,
  });

  /// Where the slide is in the deck, from 0.
  final int index;

  /// The slide's id ([Slide.id]).
  final String id;

  /// When the slide starts on the talk's clock.
  final Duration start;

  /// Its stages, in order.
  final List<TimelineStage> stages;

  /// When the slide ends: where its last stage ends.
  Duration get end => stages.isEmpty ? start : stages.last.end;

  @override
  bool operator ==(Object other) =>
      other is TimelineSlide &&
      other.index == index &&
      other.id == id &&
      other.start == start &&
      listEquals(other.stages, stages);

  @override
  int get hashCode => Object.hash(index, id, start, Object.hashAll(stages));
}

/// One stage of a [StudioTimeline].
@immutable
class TimelineStage {
  const TimelineStage._({
    required this.slide,
    required this.index,
    required this.key,
    required this.start,
    required this.length,
    required this.hold,
    required this.rests,
    required this.holdFrom,
    required this.beats,
    required this.clips,
  });

  /// The slide it is on, from 0.
  final int slide;

  /// Where it is in its slide, from 0.
  final int index;

  /// Its key, such as `Launch/liftoff`.
  final String key;

  /// When its press comes on the talk's clock.
  final Duration start;

  /// How long it stays up, from its press to the next.
  final Duration length;

  /// The hold that gives it its [length], or null when its pacing does.
  final Duration? hold;

  /// How long its motion plays before it comes to rest.
  final Duration rests;

  /// Where its hold comes from.
  final StudioSource holdFrom;

  /// Its beats, in the order they start.
  final List<TimelineBeat> beats;

  /// The clips that play with it.
  final List<PlacedClip> clips;

  /// When the next press comes on the talk's clock.
  Duration get end => start + length;

  /// Its place in the deck.
  PresentationPosition get position => PresentationPosition(slide, index);

  Map<String, Object?> get _json => {
    "stage": index + 1,
    "key": key,
    "startMs": start.inMilliseconds,
    "lengthMs": length.inMilliseconds,
    "holdMs": hold?.inMilliseconds,
    "holdFrom": hold == null ? null : holdFrom.name,
    "restsMs": rests.inMilliseconds,
    "clips": [for (final clip in clips) _clipJson(clip)],
    "beats": [for (final beat in beats) beat._json],
  };

  Iterable<String> get _lines => [
    "  ${slide + 1}.${index + 1}  $key  start ${_seconds(start)}  length "
        "${_seconds(length)}"
        "${hold == null ? "" : "  hold ${_seconds(hold!)} (${holdFrom.name})"}"
        "  rests ${_seconds(rests)}",
    for (final clip in clips) _clipLine(clip),
    for (final beat in beats) ...beat._lines,
  ];

  @override
  bool operator ==(Object other) =>
      other is TimelineStage &&
      other.slide == slide &&
      other.index == index &&
      other.key == key &&
      other.start == start &&
      other.length == length &&
      other.hold == hold &&
      other.rests == rests &&
      other.holdFrom == holdFrom &&
      listEquals(other.beats, beats) &&
      listEquals(other.clips, clips);

  @override
  int get hashCode => Object.hash(
    slide,
    index,
    key,
    start,
    length,
    hold,
    rests,
    holdFrom,
    Object.hashAll(beats),
    Object.hashAll(clips),
  );
}

/// One beat of a [StudioTimeline].
@immutable
class TimelineBeat {
  const TimelineBeat._({
    required this.key,
    required this.start,
    required this.length,
    required this.lengthFrom,
    required this.wait,
    required this.waitFrom,
    required this.marks,
    required this.clips,
    required this.sounds,
  });

  /// Its key, with its rounds, such as `Launch/fall/bounce#2/drop`.
  final String key;

  /// The sound kinds it hits, by the key of the cue each plays at, whose
  /// picks are among its [clips].
  final Map<String, SoundKind> sounds;

  /// When it starts on the talk's clock.
  final Duration start;

  /// How long it lasts.
  final Duration length;

  /// Where its length comes from.
  final StudioSource lengthFrom;

  /// How long it waits before its [start].
  final Duration wait;

  /// Where its wait comes from.
  final StudioSource waitFrom;

  /// Its marks, in order.
  final List<TimelineMark> marks;

  /// The clips that play with it, at its start, a mark or its end, in the
  /// order they start.
  final List<PlacedClip> clips;

  /// When it ends on the talk's clock.
  Duration get end => start + length;

  Map<String, Object?> get _json => {
    "key": key,
    "startMs": start.inMilliseconds,
    "lengthMs": length.inMilliseconds,
    "lengthFrom": lengthFrom.name,
    "waitMs": wait.inMilliseconds,
    "waitFrom": waitFrom.name,
    if (sounds.isNotEmpty)
      "sounds": {
        for (final MapEntry(key: cue, value: kind) in sounds.entries)
          cue: kind.name,
      },
    "marks": [
      for (final mark in marks)
        {
          "key": mark.key,
          "atMs": mark.at.inMilliseconds,
          "atFrom": mark.atFrom.name,
        },
    ],
    "clips": [for (final clip in clips) _clipJson(clip)],
  };

  Iterable<String> get _lines => [
    "       beat $key  start ${_seconds(start)}  length ${_seconds(length)} "
        "(${lengthFrom.name})"
        "${wait == Duration.zero ? "" : "  wait ${_seconds(wait)} (${waitFrom.name})"}"
        "${sounds.isEmpty ? "" : "  sounds ${[for (final MapEntry(key: cue, value: kind) in sounds.entries) "${kind.name} at ${cue == key ? "start" : cue.substring(key.length + 1)}"].join(", ")}"}",
    for (final mark in marks)
      "         mark ${mark.key}  at ${_seconds(mark.at)} (${mark.atFrom.name})",
    for (final clip in clips) _clipLine(clip),
  ];

  @override
  bool operator ==(Object other) =>
      other is TimelineBeat &&
      other.key == key &&
      other.start == start &&
      other.length == length &&
      other.lengthFrom == lengthFrom &&
      other.wait == wait &&
      other.waitFrom == waitFrom &&
      mapEquals(other.sounds, sounds) &&
      listEquals(other.marks, marks) &&
      listEquals(other.clips, clips);

  @override
  int get hashCode => Object.hash(
    key,
    start,
    length,
    lengthFrom,
    wait,
    waitFrom,
    Object.hashAllUnordered(sounds.entries.map((e) => (e.key, e.value))),
    Object.hashAll(marks),
    Object.hashAll(clips),
  );
}

/// One mark of a [TimelineBeat]: its [key], when it lies within its beat
/// ([at]) and where that comes from ([atFrom]).
typedef TimelineMark = ({String key, Duration at, StudioSource atFrom});

Map<String, Object?> _clipJson(PlacedClip placed) {
  final clip = placed.clip;
  return {
    "id": clip.id,
    "key": clip.key,
    ...placed.toJson(),
    "inMs": clip.cutIn?.inMilliseconds,
    "outMs": clip.cutOut?.inMilliseconds,
    "lengthMs": placed.sound.length.inMilliseconds,
  };
}

String _clipLine(PlacedClip placed) {
  final clip = placed.clip;
  final pick = switch (placed.kind) {
    final kind? =>
      " (${kind.name}, ${clip.sound is PinnedSound ? "pinned" : "picked"}"
          "${placed.cents == 0 ? "" : ", ${placed.cents} cents"}, "
          "level ${placed.level.toStringAsFixed(1)}dB)",
    null => "",
  };
  return "         clip ${clip.id}  ${clip.track.name} ${placed.sound.name}$pick  "
      "start ${_seconds(placed.start)}  "
      "${placed.kind == null ? "" : "lands ${_seconds(placed.lands)}  "}plays "
      "${_seconds(placed.end - placed.start)}"
      "${placed.fadeAt == null ? "" : "  fades out at ${_seconds(placed.fadeAt!)}"}"
      "  offset ${clip.offset.inMilliseconds}ms  gain ${clip.gain}dB"
      "${placed.fadeIn == Duration.zero ? "" : "  fade in ${_seconds(placed.fadeIn)}"}"
      "${placed.fadeOut == Duration.zero ? "" : "  fade out ${_seconds(placed.fadeOut)}"}";
}

String _seconds(Duration time) =>
    "${(time.inMilliseconds / 1000).toStringAsFixed(2)}s";
