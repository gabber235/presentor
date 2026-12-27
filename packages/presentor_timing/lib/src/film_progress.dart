import "package:meta/meta.dart";

/// What making a film is busy with, in order.
enum FilmStep {
  /// Playing the talk ahead for the times of its stages and sounds.
  timing,

  /// Playing up to the start of the part to film, without drawing it.
  seeking,

  /// Drawing the frames and encoding them.
  drawing,

  /// Encoding the last frames and mixing the sound in.
  finishing,
}

/// How far a film being made is: its [step], with the [frame] of [total] it
/// is at where that step counts frames. `presentor deck film` writes it to
/// [file] in its output folder as it goes, which the launcher's studio
/// shows while it exports.
@immutable
class FilmProgress {
  /// Makes the progress of [step], at [frame] of [total].
  const FilmProgress(this.step, {this.frame = 0, this.total = 0});

  /// The progress [json] holds, or null when it is none, such as a file
  /// that is still being written.
  static FilmProgress? of(Object? json) {
    if (json case {
      "step": final String name,
      "frame": final int frame,
      "total": final int total,
    } when frame >= 0 && frame <= total) {
      final step = FilmStep.values.asNameMap()[name];
      return step == null
          ? null
          : FilmProgress(step, frame: frame, total: total);
    }
    return null;
  }

  /// The name of the file it is written to.
  static const file = "progress.json";

  /// The name of the folder next to [file] where the processes that make the
  /// film share their work, which is gone once the film is made.
  static const shared = "shared";

  /// What it is busy with.
  final FilmStep step;

  /// How many frames of the step are done.
  final int frame;

  /// How many frames the step has, or 0 for one that counts none.
  final int total;

  /// The share of the step that is done, or null for one that counts none.
  double? get share => total == 0 ? null : frame / total;

  /// It as JSON, as [of] reads it.
  Map<String, Object?> toJson() => {
    "step": step.name,
    "frame": frame,
    "total": total,
  };

  @override
  bool operator ==(Object other) =>
      other is FilmProgress &&
      other.step == step &&
      other.frame == frame &&
      other.total == total;

  @override
  int get hashCode => Object.hash(step, frame, total);

  @override
  String toString() => "FilmProgress(${step.name}, $frame of $total)";
}
