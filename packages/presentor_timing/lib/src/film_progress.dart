import "package:meta/meta.dart";
import "package:path/path.dart" as p;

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
/// is at where that step counts frames. `presentor film` writes it to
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

  /// The name of the file in [shared] that an app that draws without a window as
  /// [worker] makes before anything else.
  static String startOf(int worker) => "$worker.started";

  /// The name of the file in [shared] in which an app that draws without a window
  /// as [worker] says that it is done: [succeeded], or else what went wrong.
  static String endOf(int worker) => "$worker.ended";

  /// What an app that did all it was asked writes in [endOf].
  static const succeeded = "succeeded";

  /// The environment variable that names the folder of an app that draws without
  /// a window. The app ends when that folder is gone, as nobody can reach it then.
  static const home = "PRESENTOR_APP_HOME";

  /// The name of the file in [shared] that is there once the talk is loaded.
  static const began = "began";

  /// The name of the file in [shared] that is there once the first picture is
  /// made.
  static const showed = "showed";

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

/// How far a run that looks at the stages of a talk is, as its workers write it
/// down for the command line.
class CheckProgress {
  /// A run that is [doing] something now and has [total] to do.
  const CheckProgress(this.doing, {required this.total});

  /// Reads what [toJson] wrote.
  factory CheckProgress.fromJson(Map<String, Object?> json) =>
      CheckProgress(json["doing"]! as String, total: json["total"]! as int);

  /// The file it is in, in the folder the workers share
  /// ([FilmProgress.shared]).
  static const file = "doing.json";

  /// How the file of a worker with how much it did ends.
  static const done = ".progress";

  /// What the last worker began, such as `drawing 7/3`.
  final String doing;

  /// How much there is to do, in what the workers count.
  final int total;

  /// The progress as JSON.
  Map<String, Object?> toJson() => {"doing": doing, "total": total};
}

/// A film that the launcher's studio asks `presentor film` for: the [name]
/// and the folder ([folderIn]) by which both find it, where the command writes
/// its [FilmProgress].
@immutable
class FilmJob {
  /// Job [serial] of the process [process], made at [stamp].
  const FilmJob(int process, int stamp, int serial)
    : name = ".presentor-export-$process-$stamp-$serial";

  const FilmJob._(this.name);

  /// The job called [name], or null for a text that names none.
  static FilmJob? called(String name) =>
      _names.hasMatch(name) ? FilmJob._(name) : null;

  static final _names = RegExp(r"^\.presentor-export-[0-9]+-[0-9]+-[0-9]+$");

  /// The environment variable that holds the name.
  static const variable = "PRESENTOR_STUDIO_JOB";

  /// The name of its folder, and of its film until that is done.
  final String name;

  /// The path of its folder in the talks folder at [root].
  String folderIn(String root) => p.join(root, "build", "studio_exports", name);
}
