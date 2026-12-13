import "package:presentor/presentor.dart";

/// Every stage, beat and mark of a play of a deck with its times, and
/// where each value comes from: the studio, or the code (with the deck's
/// own overrides). What `presentor studio show` prints.
///
/// Times are in milliseconds. A stage starts at the press that starts it,
/// counted from the start of the talk, and lasts its [ScriptStep.length]:
/// its hold, or without one what the play's pacing gives it. A beat starts
/// on the talk's clock too; a mark lies at its time within its beat.
class StudioTimeline {
  StudioTimeline._(this.json, this.text, this.unreached);

  /// The timeline of [play], a play of the deck with the [studio] timings
  /// merged over its own overrides, of the [slides] given (by index from
  /// 0), or of every slide.
  factory StudioTimeline.of(
    Playthrough play, {
    required Overrides studio,
    Iterable<int>? slides,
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
        final holdFrom = step.hold == null
            ? null
            : _from(studio.holdOf(step.key ?? ""));
        lines.add(
          "  ${chapter + 1}.${index + 1}  ${step.key}  start "
          "${_seconds(stageStart)}  length ${_seconds(step.length)}"
          "${step.hold == null ? "" : "  hold ${_seconds(step.hold!)} ($holdFrom)"}"
          "  rests ${_seconds(step.duration)}",
        );
        final beats = <Map<String, Object?>>[];
        for (final beat in step.beats) {
          final lengthFrom = _from(studio.beatOf(beat.key));
          lines.add(
            "       beat ${beat.key}  start ${_seconds(stageStart + beat.start)}"
            "  length ${_seconds(beat.length)} ($lengthFrom)",
          );
          final marks = <Map<String, Object?>>[];
          for (final MapEntry(key: mark, value: at) in beat.marks.entries) {
            final from = _from(studio.markOf(mark));
            lines.add("         mark $mark  at ${_seconds(at)} ($from)");
            marks.add({"key": mark, "atMs": at.inMilliseconds, "from": from});
          }
          beats.add({
            "key": beat.key,
            "startMs": (stageStart + beat.start).inMilliseconds,
            "lengthMs": beat.length.inMilliseconds,
            "lengthFrom": lengthFrom,
            "marks": marks,
          });
        }
        stages.add({
          "stage": index + 1,
          "key": step.key,
          "startMs": stageStart.inMilliseconds,
          "lengthMs": step.length.inMilliseconds,
          "holdMs": step.hold?.inMilliseconds,
          "holdFrom": holdFrom,
          "restsMs": step.duration.inMilliseconds,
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
    return StudioTimeline._(
      {
        "slides": json,
        "unreached": {
          "holds": unreached.holds,
          "beats": unreached.beats,
          "marks": unreached.marks,
        },
      },
      [
        ...lines,
        for (final line in unreached.describe()) "studio: $line",
      ].join("\n"),
      unreached,
    );
  }

  /// The timeline as JSON: `slides`, each with its `stages`, each with its
  /// `beats`, each with its `marks`, and the studio timings no play
  /// reaches under `unreached`.
  final Map<String, Object?> json;

  /// The timeline as text, one line per slide, stage, beat and mark.
  final String text;

  /// The studio timings that no stage, beat or mark of the play has.
  final UnreachedKeys unreached;

  static String _from(Duration? studio) => studio == null ? "code" : "studio";

  static String _seconds(Duration time) =>
      "${(time.inMilliseconds / 1000).toStringAsFixed(2)}s";
}
