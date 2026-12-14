import "dart:io";

import "package:presentor/presentor.dart";

/// The clips of [clips] a film plays for [cues], the stages and beats the
/// deck played and when, in the film ([placeClips]): a cue at or past
/// [length], the film's end, or before its start plays nothing. Every
/// track is mixed: voices and sounds with their cues, and music from the
/// first cue of its key on, until it ends or the next music takes over.
List<PlacedClip> filmClips(
  Iterable<StudioCue> cues,
  List<StudioClip> clips, {
  required Duration length,
}) => placeClips([
  for (final cue in cues)
    if (!cue.at.isNegative && cue.at < length) cue,
], clips);

/// A part of a sound the film could not play, since it starts before the
/// film or ends after it.
typedef FilmCut = ({PlacedClip sound, Duration cut, String where});

/// Mixes [sounds] into the film at [film], whose video is [length] long,
/// with the audio files of [folder], the talk's folder, and writes the
/// film with its audio in its place. Each sound plays from its trim, at
/// its gain, placed on the sample of its start, until its end
/// ([PlacedClip.end]): a piece of music a later one took over fades out
/// over [ClipTrack.handover] from where the later one starts. The audio lasts as long as
/// the video: silence fills it, and a sound that starts before the film or
/// ends after it is cut there, which the cuts returned say. The video
/// stream is copied as it is.
///
/// Throws a [StateError] with what ffmpeg said when it fails, and a
/// [FileSystemException] for an audio file that is not there.
Future<List<FilmCut>> mixFilm(
  File film,
  List<PlacedClip> sounds, {
  required String folder,
  required Duration length,
}) async {
  const rate = 48000;
  final cuts = <FilmCut>[];
  final files = <String>[];
  final uses = <String, List<String>>{};
  final placed = <String>[];
  for (final (index, sound) in sounds.indexed) {
    final path = "$folder/${sound.clip.sound.file}";
    if (!File(path).existsSync()) {
      throw FileSystemException(
        "No audio file for clip ${sound.clip.id}",
        path,
      );
    }
    if (!uses.containsKey(path)) files.add(path);
    final label = "u$index";
    (uses[path] ??= []).add(label);
    var trimIn = sound.clip.from;
    var start = sound.start;
    if (start.isNegative) {
      cuts.add((sound: sound, cut: -start, where: "start"));
      trimIn -= start;
      start = Duration.zero;
    }
    var trimOut = sound.clip.from + (sound.end - sound.start);
    final over = start + (trimOut - trimIn) - length;
    if (over > Duration.zero) {
      cuts.add((sound: sound, cut: over, where: "end"));
      trimOut -= over;
    }
    if (trimOut <= trimIn) continue;
    final delay = (start.inMicroseconds * rate / 1000000).round();
    final fade = switch (sound.fadeAt) {
      final at? =>
        "afade=t=out:st=${_seconds(at < start ? Duration.zero : at - start)}:"
            "d=${_seconds(ClipTrack.handover)},",
      null => "",
    };
    placed.add(
      "[$label]atrim=start=${_seconds(trimIn)}:end=${_seconds(trimOut)},"
      "asetpts=PTS-STARTPTS,aresample=$rate,"
      "aformat=sample_fmts=fltp:channel_layouts=stereo,"
      "volume=${sound.clip.gain}dB,$fade"
      "adelay=delays=${delay}S:all=1[p$index]",
    );
  }
  final split = [
    for (final (input, path) in files.indexed)
      switch (uses[path]!) {
        [final only] => "[${input + 1}:a]anull[$only]",
        final labels =>
          "[${input + 1}:a]asplit=${labels.length}"
              "${labels.map((label) => "[$label]").join()}",
      },
  ];
  final mixed = [
    for (final line in placed) RegExp(r"\[(p[0-9]+)\]$").firstMatch(line)![1]!,
  ];
  final unused = [
    for (final labels in uses.values)
      for (final label in labels)
        if (!placed.any((line) => line.startsWith("[$label]"))) label,
  ];
  final graph = [
    ...split,
    ...placed,
    for (final label in unused) "[$label]anullsink",
    "anullsrc=r=$rate:cl=stereo,atrim=end=${_seconds(length)}[silence]",
    "[silence]${mixed.map((label) => "[$label]").join()}"
        "amix=inputs=${mixed.length + 1}:normalize=0:duration=first,"
        "atrim=end=${_seconds(length)}[a]",
  ];
  final lossless = film.path.toLowerCase().endsWith(".mkv");
  final extension = film.path.substring(film.path.lastIndexOf("."));
  final mixedFile = File("${film.path}.mix$extension");
  final result = await Process.run("ffmpeg", [
    ...["-y", "-loglevel", "error", "-i", film.path],
    for (final path in files) ...["-i", path],
    ...["-filter_complex", graph.join(";")],
    ...["-map", "0:v", "-map", "[a]", "-c:v", "copy"],
    if (lossless) ...["-c:a", "flac"] else ...["-c:a", "aac", "-b:a", "192k"],
    if (!lossless) ...["-movflags", "+faststart"],
    mixedFile.path,
  ]);
  if (result.exitCode != 0) {
    if (mixedFile.existsSync()) mixedFile.deleteSync();
    throw StateError("ffmpeg could not mix the film: ${result.stderr}");
  }
  mixedFile.renameSync(film.path);
  return cuts;
}

String _seconds(Duration time) => "${time.inMicroseconds / 1000000}";
