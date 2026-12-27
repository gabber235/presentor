import "dart:async";

import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_audio_lane.dart";

export "package:presentor_launcher/src/studio/studio_audio_lane.dart";

/// The theme a Studio video export renders the talk in.
enum StudioExportTheme {
  /// The talk's light theme (`--theme light`).
  light("light", "Light"),

  /// The talk's dark theme (`--theme dark`).
  dark("dark", "Dark");

  const StudioExportTheme(this.cliValue, this.label);

  /// The value passed to `presentor deck film --theme`.
  final String cliValue;

  /// The label shown in the export dialog.
  final String label;
}

/// The container format a Studio video export writes.
enum StudioExportFormat {
  /// H.264 MP4, ready to watch and share.
  mp4(".mp4", "MP4", "H.264 video"),

  /// Lossless FFV1 MKV, for re-encoding.
  mkv(".mkv", "MKV", "Lossless master");

  const StudioExportFormat(this.extension, this.label, this.summary);

  /// The file extension, including its leading dot.
  final String extension;

  /// The short format label.
  final String label;

  /// A brief note describing what the format is for.
  final String summary;

  /// The format implied by [path], or null when [path] uses another extension.
  static StudioExportFormat? fromPath(String path) {
    final lower = path.trim().toLowerCase();
    for (final format in values) {
      if (lower.endsWith(format.extension)) return format;
    }
    return null;
  }
}

/// Valid frame rates for `presentor deck film`: divisors of 60 fps.
const studioExportFrameRates = <int>[60, 30, 20, 15, 12, 10];

/// Primary frame rate choices shown before opening advanced options.
const studioExportPrimaryFrameRates = <int>[60, 30];

/// Everything `presentor deck film` needs to export one talk from the Studio.
@immutable
class StudioExportRequest {
  /// Creates an export request for [talkId] in [workspacePath] writing to
  /// [outputPath].
  const StudioExportRequest({
    required this.talkId,
    required this.workspacePath,
    required this.outputPath,
    this.fps = 60,
    this.theme = StudioExportTheme.light,
    this.audioLanes = StudioAudioLane.all,
    this.range,
    this.take,
    this.frames,
    this.privateFilm = false,
    this.overwriteConfirmed = false,
  });

  /// The talk package id passed to `presentor deck film`.
  final String talkId;

  /// The talks folder root used as the CLI working directory.
  final String workspacePath;

  /// The target video file path (`.mp4` or `.mkv`).
  final String outputPath;

  /// Frames per second; must be one of [studioExportFrameRates].
  final int fps;

  /// Which talk theme to draw in.
  final StudioExportTheme theme;

  /// Audio lanes to mix into the film; empty exports silent video.
  final Set<StudioAudioLane> audioLanes;

  /// Optional time range to encode instead of a full talk loop.
  final ({Duration start, Duration end})? range;

  /// Local take folder and saved edit revision, or null for autoplay.
  final ({String folder, int revision})? take;

  /// A folder to also write each frame into as a picture, or null for none.
  final String? frames;

  /// Whether this one film may include protected pictures and private audio.
  final bool privateFilm;

  /// Whether the presenter explicitly consented to replacing an existing file.
  final bool overwriteConfirmed;

  /// The arguments passed to `presentor` for this request.
  List<String> get cliArguments => [
    "deck",
    "film",
    talkId,
    if (take case final recording?) ...[
      if (privateFilm) "--reveal",
      "--take",
      recording.folder,
      "--take-revision",
      "${recording.revision}",
    ],
    "--theme",
    theme.cliValue,
    "--fps",
    "$fps",
    if (audioLanes.length != StudioAudioLane.all.length) ...[
      "--audio",
      if (audioLanes.isEmpty)
        "none"
      else
        [
          for (final lane in StudioAudioLane.values)
            if (audioLanes.contains(lane)) lane.cliValue,
        ].join(","),
    ],
    if (range case final r?) ...[
      "--range",
      "${r.start.inMicroseconds / 1000}ms..${r.end.inMicroseconds / 1000}ms",
    ],
    if (frames case final folder?) ...["--frames", folder],
    "--output",
    outputPath,
    "--json",
  ];

  /// Returns a copy with any provided fields replaced.
  StudioExportRequest copyWith({
    String? talkId,
    String? workspacePath,
    String? outputPath,
    int? fps,
    StudioExportTheme? theme,
    Set<StudioAudioLane>? audioLanes,
    ({Duration start, Duration end})? Function()? range,
    bool? overwriteConfirmed,
  }) => StudioExportRequest(
    talkId: talkId ?? this.talkId,
    workspacePath: workspacePath ?? this.workspacePath,
    outputPath: outputPath ?? this.outputPath,
    fps: fps ?? this.fps,
    theme: theme ?? this.theme,
    audioLanes: audioLanes ?? this.audioLanes,
    take: take,
    frames: frames,
    privateFilm: privateFilm,
    range: range != null ? range() : this.range,
    overwriteConfirmed: overwriteConfirmed ?? this.overwriteConfirmed,
  );

  @override
  bool operator ==(Object other) =>
      other is StudioExportRequest &&
      other.talkId == talkId &&
      other.workspacePath == workspacePath &&
      other.outputPath == outputPath &&
      other.fps == fps &&
      other.theme == theme &&
      setEquals(other.audioLanes, audioLanes) &&
      other.take == take &&
      other.frames == frames &&
      other.privateFilm == privateFilm &&
      other.range == range &&
      other.overwriteConfirmed == overwriteConfirmed;

  @override
  int get hashCode => Object.hash(
    talkId,
    workspacePath,
    outputPath,
    fps,
    theme,
    Object.hashAllUnordered(audioLanes),
    range,
    take,
    frames,
    privateFilm,
    overwriteConfirmed,
  );
}

/// Validates [outputPath] and [fps] before invoking the export CLI.
///
/// Returns a user facing problem message, or null when valid.
String? validateStudioExportInput({
  required String outputPath,
  required int fps,
  bool isExistingDirectory = false,
}) {
  final trimmed = outputPath.trim();
  if (trimmed.isEmpty) return "Choose where to save the video.";
  if (isExistingDirectory) {
    return "That path is a folder. Include a file name ending in .mp4 or .mkv.";
  }
  if (StudioExportFormat.fromPath(trimmed) == null) {
    return "Use a file name ending in .mp4 or .mkv.";
  }
  if (!studioExportFrameRates.contains(fps)) {
    return "Frame rate must divide 60 (${studioExportFrameRates.join(", ")}).";
  }
  return null;
}

/// Replaces the video extension of [path] with [format]'s extension, or appends
/// it when [path] has none.
String withStudioExportFormat(String path, StudioExportFormat format) {
  final trimmed = path.trim();
  if (trimmed.isEmpty) return trimmed;
  final current = StudioExportFormat.fromPath(trimmed);
  if (current == null) return "$trimmed${format.extension}";
  return "${trimmed.substring(0, trimmed.length - current.extension.length)}"
      "${format.extension}";
}

/// Picks the first non-existing numbered sibling for [path], such as
/// `intro-2.mp4`, consulting [exists] for each candidate.
String nextAvailableExportPath(
  String path, {
  required bool Function(String candidate) exists,
}) {
  if (!exists(path)) return path;
  final dot = path.lastIndexOf(".");
  final slash = path.lastIndexOf(RegExp(r"[/\\]"));
  final hasExtension = dot > slash && dot > 0;
  final stem = hasExtension ? path.substring(0, dot) : path;
  final ext = hasExtension ? path.substring(dot) : "";
  final match = RegExp(r"^(.*)-([0-9]+)$").firstMatch(stem);
  final base = match != null ? match[1]! : stem;
  var index = match != null ? (int.tryParse(match[2]!) ?? 1) + 1 : 2;
  while (true) {
    final candidate = "$base-$index$ext";
    if (!exists(candidate)) return candidate;
    index++;
  }
}

/// Stages an export passes through while running.
enum StudioExportPhase {
  /// Flushing pending Studio edits to `studio.db`.
  saving("Saving studio changes"),

  /// Compiling the talk and playing it up to the first frame of the video.
  preparing("Preparing the talk"),

  /// Drawing the frames and encoding them.
  rendering("Drawing the video"),

  /// Encoding the last frames and mixing in voice, sounds and music.
  finishing("Finishing the video");

  const StudioExportPhase(this.label);

  /// Short status text shown above the progress bar.
  final String label;

  /// Which step of the render it is, from 1, or null before it.
  int? get step => this == saving ? null : index;

  /// How many steps the render has.
  static final steps = values.length - 1;
}

/// An event emitted while a Studio video export runs.
@immutable
sealed class StudioExportEvent {
  const StudioExportEvent();
}

/// Progress update while the export process is running.
final class StudioExportProgress extends StudioExportEvent {
  /// Creates a progress update in [phase], with optional [detail], [fraction]
  /// or [left].
  const StudioExportProgress({
    required this.phase,
    this.detail,
    this.fraction,
    this.left,
  });

  /// How far the renderer is, by what it wrote ([FilmProgress]), or still
  /// compiling the talk where it wrote nothing yet, with the time [left].
  factory StudioExportProgress.ofFilm(FilmProgress? film, {Duration? left}) {
    final phase = switch (film?.step) {
      null ||
      FilmStep.timing ||
      FilmStep.seeking => StudioExportPhase.preparing,
      FilmStep.drawing => StudioExportPhase.rendering,
      FilmStep.finishing => StudioExportPhase.finishing,
    };
    return StudioExportProgress(
      phase: phase,
      detail: switch (film?.step) {
        null => "Compiling the slides, which takes longest the first time",
        FilmStep.timing => "Working out when everything plays",
        FilmStep.seeking => "Playing up to the selection",
        FilmStep.drawing =>
          "${_grouped(film!.frame)} of ${_grouped(film.total)} frames",
        FilmStep.finishing => "Mixing in the sound",
      },
      fraction: film?.share,
      left: left,
    );
  }

  static String _grouped(int count) =>
      "$count".replaceAllMapped(RegExp(r"\B(?=(\d{3})+$)"), (_) => ",");

  /// Current export phase.
  final StudioExportPhase phase;

  /// Optional status detail, such as the frames drawn so far.
  final String? detail;

  /// Optional completion fraction in `[0, 1]`; null when indeterminate.
  final double? fraction;

  /// About how long the export still takes, or null while that is unknown.
  final Duration? left;

  @override
  bool operator ==(Object other) =>
      other is StudioExportProgress &&
      other.phase == phase &&
      other.detail == detail &&
      other.fraction == fraction &&
      other.left == left;

  @override
  int get hashCode => Object.hash(phase, detail, fraction, left);
}

/// How fast an export draws its frames, over the last [window], to say how
/// long it still takes.
class StudioExportPace {
  /// How much of the past counts: long enough to even out slow slides, short
  /// enough to follow a computer that gets busy.
  static const window = Duration(minutes: 1);

  /// How long it watches before it says anything.
  static const least = Duration(seconds: 5);

  final _seen = <({Duration at, int frame})>[];

  /// Takes that [frame] of [total] frames were drawn [at] a time since the
  /// export started, and returns how long the others take at this pace, or
  /// null while that is too early to say.
  Duration? leftAt(Duration at, int frame, int total) {
    _seen.add((at: at, frame: frame));
    while (_seen.length > 2 && at - _seen[1].at >= window) {
      _seen.removeAt(0);
    }
    final (at: since, frame: first) = _seen.first;
    final drawn = frame - first;
    if (at - since < least || drawn <= 0) return null;
    return (at - since) * ((total - frame) / drawn);
  }
}

/// A part of an audio clip that extended past the film's boundaries.
@immutable
class StudioExportAudioCut {
  /// Creates a summary of a trimmed audio clip.
  const StudioExportAudioCut({
    required this.clipId,
    required this.key,
    required this.cutMs,
    required this.where,
  });

  /// The id of the clip that was cut.
  final String clipId;

  /// The timeline key the clip was attached to.
  final String key;

  /// How many milliseconds fell outside the film.
  final int cutMs;

  /// `start`, `end`, or `all`.
  final String where;

  /// Human readable warning line for this cut.
  String describe({String? name}) {
    final label = name ?? clipId;
    if (where == "all") {
      return "$label is outside the video.";
    }
    return "$label was trimmed by ${cutMs}ms at the $where.";
  }
}

/// The export completed and wrote the video file.
final class StudioExportSucceeded extends StudioExportEvent {
  /// Creates a completed export result for [outputPath].
  const StudioExportSucceeded({
    required this.outputPath,
    required this.fps,
    required this.theme,
    this.frames,
    this.seconds,
    this.fileSizeBytes,
    this.audioClipCount,
    this.audioCuts = const [],
  });

  /// The written video file path.
  final String outputPath;

  /// Frame rate of the written video.
  final int fps;

  /// Theme rendered in the video.
  final StudioExportTheme theme;

  /// Total rendered frames reported by the CLI, if available.
  final int? frames;

  /// Film duration in seconds reported by the CLI, if available.
  final double? seconds;

  /// File size in bytes on disk, if available.
  final int? fileSizeBytes;

  /// Number of audio clips mixed into the video, if any.
  final int? audioClipCount;

  /// Any audio clips that were trimmed at the film boundaries.
  final List<StudioExportAudioCut> audioCuts;
}

/// The export failed before producing the requested video.
final class StudioExportFailed extends StudioExportEvent {
  /// Creates a failure with a concise [message] and optional diagnostics.
  const StudioExportFailed({
    required this.message,
    this.details,
    this.exitCode,
    this.commandLine,
    this.workingDirectory,
    this.requiresOverwriteConsent = false,
  });

  /// Concise, user facing explanation of what went wrong.
  final String message;

  /// Technical diagnostics revealed on demand.
  final String? details;

  /// Process exit code, when the CLI exited non-zero.
  final int? exitCode;

  /// The command that was invoked, when available.
  final String? commandLine;

  /// The working directory used, when available.
  final String? workingDirectory;

  /// True when the runner refused to overwrite an existing file without consent.
  final bool requiresOverwriteConsent;
}

/// The export was cancelled by the presenter.
final class StudioExportCancelled extends StudioExportEvent {
  /// Creates a cancellation event.
  const StudioExportCancelled();
}

/// A running export job whose progress arrives on [events] and which can be
/// stopped with [cancel].
abstract interface class StudioExportJob {
  /// Progress updates followed by one terminal event.
  Stream<StudioExportEvent> get events;

  /// Stops the running export process, if it has not ended yet.
  Future<void> cancel();
}

/// Platform boundary that runs `presentor deck film` and performs local file
/// checks for the Studio export dialog.
abstract interface class StudioExportRunner {
  /// Whether this platform can run local video exports.
  bool get supported;

  /// Reason video export is unavailable when [supported] is false.
  String? get unsupportedReason;

  /// Suggests a default output path for [talkId] in [workspacePath].
  String defaultOutputPath({
    required String talkId,
    required String workspacePath,
    StudioExportFormat format = StudioExportFormat.mp4,
  });

  /// Resolves [rawPath] (expanding leading `~` and resolving relative paths
  /// against [workspacePath]) to an absolute file path.
  String resolveOutputPath(String rawPath, {required String workspacePath});

  /// Formats [path] with a leading `~` when inside the user's home folder.
  String displayPath(String path);

  /// Whether a file already exists at [path].
  bool fileExists(String path);

  /// Whether [path] is an existing directory.
  bool isDirectory(String path);

  /// Starts exporting [request] and returns the handle to observe or cancel it.
  StudioExportJob start(StudioExportRequest request);

  /// Opens a native save dialog starting from [currentPath], or returns null
  /// if cancelled or unavailable.
  Future<String?> pickOutputPath({required String currentPath});

  /// Opens the exported video's folder in the system file manager.
  Future<void> revealInFileManager(String path);

  /// Label for the system file manager action.
  String get revealActionLabel;
}

/// Formats [bytes] into a compact size string such as `4.2 MB`.
String formatExportBytes(int bytes) {
  if (bytes < 1024) return "$bytes B";
  final kb = bytes / 1024;
  if (kb < 1024) return "${kb.toStringAsFixed(1)} KB";
  final mb = kb / 1024;
  if (mb < 1024) return "${mb.toStringAsFixed(1)} MB";
  return "${(mb / 1024).toStringAsFixed(2)} GB";
}

/// Says about how long [left] is, such as `About 12 min left`.
String formatExportLeft(Duration left) {
  if (left < 50.seconds) return "Less than a minute left";
  final minutes = (left.inSeconds / 60).round();
  if (minutes < 60) return "About $minutes min left";
  final (hours, rest) = (minutes ~/ 60, minutes % 60);
  return "About $hours h${rest == 0 ? "" : " $rest min"} left";
}

/// Formats [elapsed] as `m:ss` (or `h:mm:ss` past one hour).
String formatExportElapsed(Duration elapsed) {
  final totalSeconds = elapsed.inSeconds < 0 ? 0 : elapsed.inSeconds;
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  final secText = seconds.toString().padLeft(2, "0");
  if (hours > 0) {
    return "$hours:${minutes.toString().padLeft(2, "0")}:$secText";
  }
  return "$minutes:$secText";
}
