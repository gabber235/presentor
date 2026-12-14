import "dart:io";

import "package:presentor/presentor.dart";

/// One clip a film plays: a [clip] placed at the moment its [key], a stage
/// or a beat (in a loop's [round]), started in the film, [at], moved by
/// the clip's offset to [start].
class FilmSound {
  /// Places [clip] for the cue of [key] at [at] in the film.
  FilmSound(this.clip, this.key, this.at)
    : round = _round(key),
      start = at + clip.offset;

  /// The clip that plays.
  final StudioClip clip;

  /// The key of the stage or beat it plays with, with its rounds, such as
  /// `Launch/fall/bounce#2/drop`.
  final String key;

  /// The round of the innermost loop in [key], counted from 1, or null.
  final int? round;

  /// When [key] started in the film.
  final Duration at;

  /// When the clip starts in the film: [at] moved by its offset.
  final Duration start;

  /// When the clip ends in the film.
  Duration get end => start + clip.played;

  static final _rounds = RegExp("#([0-9]+)");

  static int? _round(String key) =>
      switch (_rounds.allMatches(key).lastOrNull) {
        final match? => int.parse(match[1]!),
        null => null,
      };

  /// The sound as JSON, with its times in milliseconds.
  Map<String, Object?> toJson() => {
    "clip": clip.id,
    "track": clip.track.name,
    "file": clip.file,
    "key": key,
    "round": ?round,
    "atMs": at.inMilliseconds,
    "startMs": start.inMilliseconds,
    "playsMs": clip.played.inMilliseconds,
    "gainDb": clip.gain,
  };
}

/// The tracks a film mixes in; music waits for the mix slice.
const filmTracks = {ClipTrack.voice, ClipTrack.sound};

/// The sounds of [clips] that a film plays for [cues], the keys the deck
/// played and when, in the film, in the order they start: a clip plays
/// for every cue its key covers ([ScriptKey.covers]), so a key without its
/// rounds plays every round of its loop. Only clips on [filmTracks] play;
/// a cue at or past [length], the film's end, plays nothing.
List<FilmSound> filmSounds(
  List<(String, Duration)> cues,
  List<StudioClip> clips, {
  required Duration length,
}) {
  final sounds = [
    for (final (key, at) in cues)
      if (!at.isNegative && at < length)
        for (final clip in clips)
          if (filmTracks.contains(clip.track) &&
              ScriptKey.covers(clip.key, key))
            FilmSound(clip, key, at),
  ];
  return sounds..sort((a, b) => a.start.compareTo(b.start));
}

/// A part of a sound the film could not play, since it starts before the
/// film or ends after it.
typedef FilmCut = ({FilmSound sound, Duration cut, String where});

/// Mixes [sounds] into the film at [film], whose video is [length] long,
/// with the audio files of [folder], the talk's folder, and writes the
/// film with its audio in its place. Each sound plays from its trim, at
/// its gain, placed on the sample of its start. The audio lasts as long as
/// the video: silence fills it, and a sound that starts before the film or
/// ends after it is cut there, which the cuts returned say. The video
/// stream is copied as it is.
///
/// Throws a [StateError] with what ffmpeg said when it fails, and a
/// [FileSystemException] for an audio file that is not there.
Future<List<FilmCut>> mixFilm(
  File film,
  List<FilmSound> sounds, {
  required String folder,
  required Duration length,
}) async {
  const rate = 48000;
  final cuts = <FilmCut>[];
  final files = <String>[];
  final uses = <String, List<String>>{};
  final placed = <String>[];
  for (final (index, sound) in sounds.indexed) {
    final path = "$folder/${sound.clip.file}";
    if (!File(path).existsSync()) {
      throw FileSystemException(
        "No audio file for clip ${sound.clip.id}",
        path,
      );
    }
    if (!uses.containsKey(path)) files.add(path);
    final label = "u$index";
    (uses[path] ??= []).add(label);
    var trimIn = sound.clip.trimIn;
    var start = sound.start;
    if (start.isNegative) {
      cuts.add((sound: sound, cut: -start, where: "start"));
      trimIn -= start;
      start = Duration.zero;
    }
    var trimOut = sound.clip.trimIn + sound.clip.played;
    final over = start + (trimOut - trimIn) - length;
    if (over > Duration.zero) {
      cuts.add((sound: sound, cut: over, where: "end"));
      trimOut -= over;
    }
    if (trimOut <= trimIn) continue;
    final delay = (start.inMicroseconds * rate / 1000000).round();
    placed.add(
      "[$label]atrim=start=${_seconds(trimIn)}:end=${_seconds(trimOut)},"
      "asetpts=PTS-STARTPTS,aresample=$rate,"
      "aformat=sample_fmts=fltp:channel_layouts=stereo,"
      "volume=${sound.clip.gain}dB,adelay=delays=${delay}S:all=1[p$index]",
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
