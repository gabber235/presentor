import "dart:async";
import "dart:convert";
import "dart:io";
import "dart:typed_data";
import "dart:ui";

/// The stretches a film is drawn and encoded in, each on its own, so several
/// processes share the work and [joinFilm] puts them together without
/// encoding again.
///
/// Their length follows from the film alone, never from how many processes
/// share it, so the same film is the same file on every machine. A stretch
/// lasts two to four seconds: each starts on a key frame, and x264 sets one
/// about every four seconds by itself.
class FilmStretches {
  /// The stretches of the frames from [skip] until [stop] of a film at [fps]
  /// frames a second.
  FilmStretches({required this.skip, required this.stop, required int fps})
    : length = ((stop - skip) ~/ 24).clamp(2 * fps, 4 * fps);

  /// The first frame of the film.
  final int skip;

  /// The frame after its last.
  final int stop;

  /// How many frames a stretch has; the last may have fewer.
  final int length;

  /// How many stretches there are.
  int get count => ((stop - skip) / length).ceil();

  /// The stretch that holds [frame].
  int of(int frame) => (frame - skip) ~/ length;

  /// Whether [frame] is the last of its stretch.
  bool endsAt(int frame) =>
      frame + 1 == stop || (frame + 1 - skip) % length == 0;

  /// The name of [stretch].
  String name(int stretch) => "stretch_${"$stretch".padLeft(5, "0")}";
}

/// Whether the film at [path] keeps every frame exactly as drawn: an `.mkv`
/// is FFV1, lossless, for a film that is encoded again, such as an animated
/// image; anything else is a small mp4 to watch.
bool isLosslessFilm(String path) => path.toLowerCase().endsWith(".mkv");

/// Encodes raw RGBA frames piped to ffmpeg into one stretch of a film.
class FilmEncoder {
  FilmEncoder._(this._ffmpeg) {
    _errors = _ffmpeg.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .join();
  }

  /// Starts encoding frames of [size] into [output].
  static Future<FilmEncoder> start(
    File output, {
    required Size size,
    required int fps,
  }) async => FilmEncoder._(
    await Process.start("ffmpeg", [
      ...["-y", "-loglevel", "error"],
      ...["-f", "rawvideo", "-pix_fmt", "rgba"],
      ...["-s", "${size.width.round()}x${size.height.round()}"],
      ...["-framerate", "$fps", "-i", "-"],
      if (isLosslessFilm(output.path)) ...[
        ...["-c:v", "ffv1", "-level", "3", "-pix_fmt", "bgr0"],
      ] else ...[
        ...["-vf", "pad=ceil(iw/2)*2:ceil(ih/2)*2"],
        ...["-c:v", "libx264", "-preset", "slow", "-tune", "animation"],
        ...["-crf", "18", "-pix_fmt", "yuv420p"],
      ],
      ...["-threads", "$_threads"],
      output.path,
    ]),
  );

  /// How many threads encode a stretch: enough to keep up with the one that
  /// draws it, and few enough for several stretches at once. A fixed number,
  /// since x264 encodes a little differently on another.
  static const _threads = 4;

  final Process _ffmpeg;
  late final Future<String> _errors;

  /// How many frames were added.
  int get frames => _frames;
  int _frames = 0;

  /// Encodes [rgba] as the next frame.
  ///
  /// Throws a [StateError] with what ffmpeg said when it stopped.
  Future<void> add(Uint8List rgba) async {
    try {
      _ffmpeg.stdin.add(rgba);
      await _ffmpeg.stdin.flush();
    } on IOException {
      throw StateError(
        "ffmpeg exited with ${await _ffmpeg.exitCode}: ${await _errors}",
      );
    }
    _frames++;
  }

  /// Encodes what is left and finishes the file.
  ///
  /// Throws a [StateError] with what ffmpeg said when it failed.
  Future<void> finish() async {
    await _ffmpeg.stdin.close();
    final code = await _ffmpeg.exitCode;
    if (code == 0) return;
    throw StateError("ffmpeg exited with $code: ${await _errors}");
  }

  /// Stops without a film.
  Future<void> abandon() async {
    _ffmpeg.kill();
    await _ffmpeg.exitCode;
  }
}

/// Joins [stretches], encoded alike by [FilmEncoder], into [output] without
/// encoding them again.
///
/// Throws a [StateError] with what ffmpeg said when it fails.
Future<void> joinFilm(List<File> stretches, File output) async {
  final list = File("${stretches.first.path}.list")
    ..writeAsStringSync(
      [
        "ffconcat version 1.0",
        for (final stretch in stretches)
          "file '${stretch.uri.pathSegments.last}'",
      ].join("\n"),
    );
  final result = await Process.run("ffmpeg", [
    ...["-y", "-nostdin", "-loglevel", "error", "-f", "concat"],
    ...["-i", list.path, "-map", "0:v", "-c", "copy"],
    if (!isLosslessFilm(output.path)) ...["-movflags", "+faststart"],
    output.path,
  ]);
  if (result.exitCode == 0) return;
  throw StateError("ffmpeg could not join the film: ${result.stderr}");
}
