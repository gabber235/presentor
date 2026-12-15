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
/// and play nothing; pins of a sound the library lacks are [unknownPins];
/// the kinds declared with two importances are [kindClashes].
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
    this.unreached,
    this.unreachedClips,
    this.silentKinds,
    this.unknownPins,
    this.kindClashes,
    this._shown,
  );

  /// The timeline of [deck] as a film films it, the launcher's studio shows
  /// it and `presentor studio show` prints it: played with its studio layer
  /// ([Deck.studio]) and [knobs] over its own overrides, and each stage
  /// without a hold paced as the deck's [Autoplay] paces it, or the
  /// default [Autoplay] for a deck without one. [json] and [text] show the
  /// [slides] given (by index from 0), or every slide.
  factory StudioTimeline.filmed(
    Deck deck, {
    Overrides knobs = Overrides.none,
    Iterable<int>? slides,
  }) => StudioTimeline.of(
    Playthrough(
      deck.slides,
      overrides: deck.playedOverrides.merge(knobs),
      pacing: (deck.autoplay ?? const Autoplay()).pacing,
    ),
    studio: deck.studio ?? StudioLayer.none,
    slides: slides,
  );

  /// The timeline of [play], a play of the deck with its studio layer
  /// merged over its own overrides ([Deck.playedOverrides]). [studio] is
  /// what the studio file gives: its settings, and its clips, which are
  /// placed on the stage or beat they play with. [json] and [text] show
  /// the [slides] given (by index from 0), or every slide.
  factory StudioTimeline.of(
    Playthrough play, {
    required StudioLayer studio,
    Iterable<int>? slides,
  }) {
    final cues = <StudioCue>[];
    final kinds = <String, SoundKind>{};
    final importances = <String, Set<SoundImportance>>{};
    final shapes = <_SlideShape>[];
    for (var chapter = 0; chapter < play.slides.length; chapter++) {
      final steps = play.steps(chapter);
      final slideFrame = play.startFrameOf(chapter);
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
        }
        for (final beat in step.beats) {
          final beatStart = stageStart + beat.start;
          cues.add((key: beat.key, kind: StudioKind.beat, at: beatStart));
          for (final MapEntry(key: mark, value: at) in beat.marks.entries) {
            cues.add((key: mark, kind: StudioKind.mark, at: beatStart + at));
          }
          cues.add((
            key: ScriptKey.end(beat.key),
            kind: StudioKind.mark,
            at: beatStart + beat.length,
          ));
          kinds.addAll(beat.sounds);
          for (final kind in beat.sounds.values) {
            (importances[kind.name] ??= {}).add(kind.importance);
          }
        }
      }
    }
    final placed = placeClips(
      cues,
      studio.clips,
      kinds: kinds,
      library: studio.library,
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
                      marks: [
                        for (final MapEntry(key: mark, value: at)
                            in beat.marks.entries)
                          (
                            key: mark,
                            at: at,
                            atFrom: from(StudioSetting.at, mark),
                          ),
                      ],
                      clips: [
                        for (final key in [
                          beat.key,
                          ...beat.marks.keys,
                          ScriptKey.end(beat.key),
                        ])
                          ...?byKey[key],
                      ]..sort((a, b) => a.start.compareTo(b.start)),
                    ),
                ],
              ),
          ],
        ),
    ];
    final keys = {
      StudioKind.stage: {
        for (final slide in timelineSlides)
          for (final stage in slide.stages)
            if (stage.key.isNotEmpty) stage.key,
      },
      StudioKind.beat: {
        for (final slide in timelineSlides)
          for (final stage in slide.stages)
            for (final beat in stage.beats) beat.key,
      },
      StudioKind.mark: {
        for (final slide in timelineSlides)
          for (final stage in slide.stages)
            for (final beat in stage.beats) ...[
              for (final mark in beat.marks) mark.key,
              ScriptKey.end(beat.key),
            ],
      },
    };
    bool reached(StudioKind kind, String key) =>
        (keys[kind] ?? const {}).any((found) => ScriptKey.covers(key, found));
    bool hit(StudioKind kind, String key) =>
        kinds.keys.any((found) => ScriptKey.covers(key, found));
    return StudioTimeline._(
      play,
      List.unmodifiable(timelineSlides),
      List.unmodifiable(placed),
      Map.unmodifiable(kinds),
      studio.settings.unreachedIn(play),
      List.unmodifiable([
        for (final clip in studio.clips)
          if (!clip.track.reaches(
            clip.key,
            clip.track == ClipTrack.pick ? hit : reached,
          ))
            clip,
      ]),
      List.unmodifiable(studio.library.silentKindsOf(kinds.values)),
      List.unmodifiable([
        for (final clip in studio.clips)
          if (clip.sound case PinnedSound(
            :final hash,
          ) when !studio.library.sounds.containsKey(hash))
            clip,
      ]),
      List.unmodifiable(
        [
          for (final MapEntry(key: name, value: levels) in importances.entries)
            if (levels.length > 1) name,
        ]..sort(),
      ),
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

  /// The names of the sound kinds that beats declare with more than one
  /// importance, sorted: a kind is its name ([SoundKind.==]), so each
  /// pick plays at the importance its own beat gives.
  final List<String> kindClashes;

  final Set<int>? _shown;

  /// How long the play lasts: where its last slide ends.
  Duration get length => slides.isEmpty ? Duration.zero : slides.last.end;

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
    "unreached": unreached.toJson(),
    "unreachedClips": [
      for (final clip in unreachedClips)
        {"id": clip.id, "key": clip.key, "track": clip.track.name},
    ],
    "silentKinds": silentKinds,
    "unknownPins": [
      for (final clip in unknownPins)
        {"key": clip.key, "sound": clip.sound.hash},
    ],
    "kindClashes": kindClashes,
  };

  /// The timeline as text, one line per slide, stage, beat, mark and clip.
  String get text => [
    for (final slide in _shownSlides) ...[
      "${slide.index + 1}  ${slide.id}  at ${_seconds(slide.start)}",
      for (final stage in slide.stages) ...stage._lines,
    ],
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
    for (final kind in kindClashes)
      "studio: beats give the sound kind $kind more than one importance",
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
      listEquals(other.unreachedClips, unreachedClips) &&
      listEquals(other.silentKinds, silentKinds) &&
      listEquals(other.unknownPins, unknownPins) &&
      listEquals(other.kindClashes, kindClashes);

  @override
  int get hashCode => Object.hash(
    Object.hashAll(slides),
    Object.hashAll(clips),
    Object.hashAll(unreachedClips),
    Object.hashAll(silentKinds),
    Object.hashAll(unknownPins),
    Object.hashAll(kindClashes),
  );
}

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
      mapEquals(other.sounds, sounds) &&
      listEquals(other.marks, marks) &&
      listEquals(other.clips, clips);

  @override
  int get hashCode => Object.hash(
    key,
    start,
    length,
    lengthFrom,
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
      "start ${_seconds(placed.start)}  plays "
      "${_seconds(placed.end - placed.start)}"
      "${placed.fadeAt == null ? "" : "  fades out at ${_seconds(placed.fadeAt!)}"}"
      "  offset ${clip.offset.inMilliseconds}ms  gain ${clip.gain}dB";
}

String _seconds(Duration time) =>
    "${(time.inMilliseconds / 1000).toStringAsFixed(2)}s";
