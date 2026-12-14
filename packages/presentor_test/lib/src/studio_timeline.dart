import "package:presentor/presentor.dart";

/// Every stage, beat and mark of a play of a deck with its times, and
/// where each value comes from: the studio, or the code (with the deck's
/// own overrides). What `presentor studio show` prints.
///
/// Each stage, beat and mark says, per setting of its kind
/// ([StudioSetting.kind]), whether the studio sets it: `<setting>From`,
/// such as `holdFrom`, is `studio` or `code`, and for the hold of a stage
/// that its voice clip gives ([VoiceHolds.withVoiceHolds]), `voice`. Each
/// stage and beat lists the clips that play with it (`clips`), each with
/// where it starts on the talk's clock; the clips on a key no play reaches
/// are listed under `unreachedClips`.
///
/// Times are in milliseconds. A stage starts at the press that starts it,
/// counted from the start of the talk, and lasts its [ScriptStep.length]:
/// its hold, or without one what the play's pacing gives it. A beat starts
/// on the talk's clock too; a mark lies at its time within its beat.
class StudioTimeline {
  StudioTimeline._(this.json, this.text, this.unreached);

  /// The timeline of [play], a play of the deck with its studio layer
  /// merged over its own overrides ([Deck.playedOverrides]), of the
  /// [slides] given (by index from 0), or of every slide. [studio] holds
  /// the settings of the studio file and [clips] its clips, which are
  /// listed with the stage or beat they play with.
  factory StudioTimeline.of(
    Playthrough play, {
    required Overrides studio,
    Iterable<int>? slides,
    List<StudioClip> clips = const [],
  }) {
    final shown = slides?.toSet();
    final lines = <String>[];
    final json = <Map<String, Object?>>[];
    var slideStart = Duration.zero;
    for (var chapter = 0; chapter < play.slides.length; chapter++) {
      final steps = play.steps(chapter);
      final start = slideStart;
      slideStart += steps.isEmpty ? Duration.zero : steps.last.end;
      if (shown != null && !shown.contains(chapter)) continue;
      final slide = play.slides[chapter];
      lines.add("${chapter + 1}  ${slide.id}  at ${_seconds(start)}");
      final stages = <Map<String, Object?>>[];
      for (final (index, step) in steps.indexed) {
        final stageStart = start + step.start;
        final stageKey = step.key ?? "";
        final stageFrom = _from(studio, StudioKind.stage, stageKey);
        final voiced =
            stageFrom["holdFrom"] == "code" &&
            clips.any(
              (clip) => clip.track == ClipTrack.voice && clip.key == stageKey,
            );
        if (voiced) stageFrom["holdFrom"] = "voice";
        final holdFrom = step.hold == null ? null : stageFrom["holdFrom"];
        lines.add(
          "  ${chapter + 1}.${index + 1}  ${step.key}  start "
          "${_seconds(stageStart)}  length ${_seconds(step.length)}"
          "${step.hold == null ? "" : "  hold ${_seconds(step.hold!)} ($holdFrom)"}"
          "  rests ${_seconds(step.duration)}",
        );
        final stageClips = _clipsOf(clips, stageKey, stageStart, lines);
        final beats = <Map<String, Object?>>[];
        for (final beat in step.beats) {
          final beatFrom = _from(studio, StudioKind.beat, beat.key);
          final lengthFrom = beatFrom["lengthFrom"];
          lines.add(
            "       beat ${beat.key}  start ${_seconds(stageStart + beat.start)}"
            "  length ${_seconds(beat.length)} ($lengthFrom)",
          );
          final marks = <Map<String, Object?>>[];
          for (final MapEntry(key: mark, value: at) in beat.marks.entries) {
            final markFrom = _from(studio, StudioKind.mark, mark);
            lines.add(
              "         mark $mark  at ${_seconds(at)} (${markFrom["atFrom"]})",
            );
            marks.add({"key": mark, "atMs": at.inMilliseconds, ...markFrom});
          }
          final beatClips = _clipsOf(
            clips,
            beat.key,
            stageStart + beat.start,
            lines,
          );
          beats.add({
            "key": beat.key,
            "startMs": (stageStart + beat.start).inMilliseconds,
            "lengthMs": beat.length.inMilliseconds,
            ...beatFrom,
            "marks": marks,
            "clips": beatClips,
          });
        }
        stages.add({
          "stage": index + 1,
          "key": step.key,
          "startMs": stageStart.inMilliseconds,
          "lengthMs": step.length.inMilliseconds,
          "holdMs": step.hold?.inMilliseconds,
          ...stageFrom,
          "holdFrom": holdFrom,
          "restsMs": step.duration.inMilliseconds,
          "clips": stageClips,
          "beats": beats,
        });
      }
      json.add({
        "slide": chapter + 1,
        "id": slide.id,
        "startMs": start.inMilliseconds,
        "stages": stages,
      });
    }
    final unreached = studio.unreachedIn(play);
    final stageKeys = _stageKeys(play);
    final beatKeys = _beatKeys(play);
    bool reaches(StudioClip clip) =>
        stageKeys.contains(clip.key) ||
        clip.track != ClipTrack.voice &&
            beatKeys.any((key) => ScriptKey.covers(clip.key, key));
    final lost = [
      for (final clip in clips)
        if (!reaches(clip)) clip,
    ];
    return StudioTimeline._(
      {
        "slides": json,
        "unreached": unreached.toJson(),
        "unreachedClips": [
          for (final clip in lost)
            {"id": clip.id, "key": clip.key, "track": clip.track.name},
        ],
      },
      [
        ...lines,
        for (final line in unreached.describe()) "studio: $line",
        for (final clip in lost)
          "studio: no ${clip.track == ClipTrack.voice ? "stage" : "stage or beat"} "
              "has the key ${clip.key} for the ${clip.track.name} clip ${clip.id}",
      ].join("\n"),
      unreached,
    );
  }

  static Set<String> _stageKeys(Playthrough play) => {
    for (var chapter = 0; chapter < play.slides.length; chapter++)
      for (final step in play.steps(chapter)) ?step.key,
  };

  static Set<String> _beatKeys(Playthrough play) => {
    for (var chapter = 0; chapter < play.slides.length; chapter++)
      for (final step in play.steps(chapter))
        for (final beat in step.beats) beat.key,
  };

  /// The clips of [clips] that play with [key], which starts at [start] on
  /// the talk's clock, as JSON, with a line each added to [lines].
  static List<Map<String, Object?>> _clipsOf(
    List<StudioClip> clips,
    String key,
    Duration start,
    List<String> lines,
  ) => [
    for (final clip in clips)
      if (ScriptKey.covers(clip.key, key))
        _clip(clip, start + clip.offset, lines),
  ];

  static Map<String, Object?> _clip(
    StudioClip clip,
    Duration start,
    List<String> lines,
  ) {
    lines.add(
      "         clip ${clip.id}  ${clip.track.name} ${clip.file}  start "
      "${_seconds(start)}  plays ${_seconds(clip.played)}  offset "
      "${clip.offset.inMilliseconds}ms  gain ${clip.gain}dB",
    );
    return {
      "id": clip.id,
      "track": clip.track.name,
      "file": clip.file,
      "key": clip.key,
      "startMs": start.inMilliseconds,
      "offsetMs": clip.offset.inMilliseconds,
      "trimInMs": clip.trimIn.inMilliseconds,
      "trimOutMs": clip.trimOut?.inMilliseconds,
      "playsMs": clip.played.inMilliseconds,
      "lengthMs": clip.length.inMilliseconds,
      "gainDb": clip.gain,
    };
  }

  /// The timeline as JSON: `slides`, each with its `stages`, each with its
  /// `beats`, each with its `marks`, and the studio settings no play
  /// reaches under `unreached`, by setting, such as `hold`.
  final Map<String, Object?> json;

  /// The timeline as text, one line per slide, stage, beat and mark.
  final String text;

  /// The studio settings that no stage, beat or mark of the play has.
  final UnreachedKeys unreached;

  /// Per setting of [kind], whether [studio] sets it for [key].
  static Map<String, String> _from(
    Overrides studio,
    StudioKind kind,
    String key,
  ) => {
    for (final setting in StudioSetting.values)
      if (setting.kind == kind)
        "${setting.name}From": studio.valueOf(setting, key) == null
            ? "code"
            : "studio",
  };

  static String _seconds(Duration time) =>
      "${(time.inMilliseconds / 1000).toStringAsFixed(2)}s";
}
