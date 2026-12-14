import "dart:io";

import "package:crypto/crypto.dart";
import "package:path/path.dart" as p;
import "package:presentor_cli/src/studio/studio_keys.dart";
import "package:presentor_timing/presentor_timing.dart";

/// What ffprobe and ffmpeg measure of an audio file, and the sha256 that
/// names it.
extension AudioProbe on File {
  /// The sha256 of its bytes, in lowercase hex: the id of its sound
  /// ([StudioSound.hash]), and the id Git LFS keeps it by.
  String get sha256Hex => sha256.convert(readAsBytesSync()).toString();

  /// The sound of this audio file, measured: its [sha256Hex], its length,
  /// and where it sounds ([sounding]), called [name] and stored as a file of
  /// its own extension.
  ///
  /// Throws a [FormatException] when ffprobe cannot read it.
  StudioSound measured({required String name}) {
    final length = audioLength;
    final sounding = this.sounding(length);
    final format = p.extension(path).replaceFirst(".", "").toLowerCase();
    return StudioSound(
      hash: sha256Hex,
      name: name,
      format: format.isEmpty ? "audio" : format,
      length: length,
      start: sounding?.start ?? Duration.zero,
      end: sounding?.end,
    );
  }

  /// How long the audio is, from ffprobe.
  ///
  /// Throws a [FormatException] when ffprobe cannot read it as audio.
  Duration get audioLength {
    final result = Process.runSync("ffprobe", [
      ...["-v", "error", "-show_entries", "format=duration"],
      ...["-of", "csv=p=0", path],
    ]);
    final seconds = double.tryParse("${result.stdout}".trim());
    if (result.exitCode != 0 || seconds == null) {
      throw FormatException(
        "ffprobe cannot read $path as audio: ${"${result.stderr}".trim()}",
      );
    }
    return (seconds * 1000000).round().microseconds;
  }

  /// Where the audio is not silent (below -50 dB), from ffmpeg's
  /// silencedetect: its start and end, or null when it is silent all
  /// through.
  ({Duration start, Duration end})? sounding(Duration length) {
    final result = Process.runSync("ffmpeg", [
      ...["-hide_banner", "-nostats", "-i", path],
      ...["-af", "silencedetect=noise=-50dB:d=0.01", "-f", "null", "-"],
    ]);
    Duration at(String text) =>
        (double.parse(text) * 1000000).round().microseconds;
    final starts = [
      for (final match in RegExp(
        "silence_start: (-?[0-9.]+)",
      ).allMatches("${result.stderr}"))
        at(match[1]!),
    ];
    final ends = [
      for (final match in RegExp(
        "silence_end: ([0-9.]+)",
      ).allMatches("${result.stderr}"))
        at(match[1]!),
    ];
    var start = Duration.zero;
    var end = length;
    if (starts.isNotEmpty && starts.first <= 1.ms) {
      if (ends.isEmpty) return null;
      start = ends.first;
    }
    final trailing = starts.lastOrNull;
    if (trailing != null &&
        trailing > start &&
        (ends.length < starts.length || ends.last >= length - 1.ms)) {
      end = trailing;
    }
    return end > start ? (start: start, end: end) : null;
  }
}

/// What `presentor studio clip add` reads after the talk: the key, the
/// audio file, the track, and its `<field>=<value>` options, among them
/// `id=` for a clip that is not a voice.
typedef ClipAddition = ({
  String key,
  String file,
  String? id,
  ClipTrack track,
  Map<ClipField, String> fields,
});

/// The fields `clip add` takes as options: the key and the sound come
/// first, as words of their own.
const _addFields = <ClipField>{
  ClipField.offset,
  ClipField.gain,
  ClipField.cutIn,
  ClipField.cutOut,
};

/// Reads the words of `presentor studio clip add` after the talk.
///
/// Throws a [FormatException] saying what is wrong: no key or file, or an
/// option no one knows.
ClipAddition parseClipAdd(List<String> words) {
  if (words.length < 2) {
    throw const FormatException(
      "Name the key and the audio file, such as clip add <talk> "
      "Launch/liftoff liftoff.wav",
    );
  }
  final [key, file, ...options] = words;
  String? id;
  var track = ClipTrack.added;
  final fields = <ClipField, String>{};
  for (final option in options) {
    final (name, value) = _option(option);
    if (name == "id") {
      id = value;
      continue;
    }
    final field = _field(name);
    if (field == ClipField.track) {
      track = ClipTrack.parse(value);
      continue;
    }
    if (!_addFields.contains(field)) {
      throw FormatException(
        "The key and the audio file come first in clip add, not as "
        "${field.word}=",
      );
    }
    fields[field] = value;
  }
  return (key: key, file: file, id: id, track: track, fields: fields);
}

/// Reads the words of `presentor studio clip set` after the talk: a clip
/// id, then one or more `<field>=<value>` for it, then the next id, such
/// as `liftoff gain=-6dB tick offset=-40ms`.
///
/// Throws a [FormatException] saying what is wrong.
List<(String, Map<ClipField, String>)> parseClipSet(List<String> words) {
  final clips = <(String, Map<ClipField, String>)>[];
  for (final word in words) {
    if (!word.contains("=")) {
      clips.add((word, {}));
      continue;
    }
    if (clips.isEmpty) {
      throw FormatException(
        '"$word" comes before any clip; name the clip first, such as '
        "<id> $word",
      );
    }
    final (name, value) = _option(word);
    clips.last.$2[_field(name)] = value;
  }
  if (clips.isEmpty) {
    throw const FormatException("Name at least one clip and what to set");
  }
  for (final (id, fields) in clips) {
    if (fields.isEmpty) throw FormatException(_fieldsOf(id));
  }
  return clips;
}

(String, String) _option(String word) {
  final at = word.indexOf("=");
  if (at <= 0) throw FormatException(_fieldsOf(word));
  return (word.substring(0, at), word.substring(at + 1));
}

ClipField _field(String name) => switch (StudioTable.clips.named(name)) {
  final field? when !field.isKey => field,
  _ => throw FormatException('No clip value is called "$name"; ${_fields()}'),
};

String _fields() =>
    "a clip takes ${[for (final field in ClipField.values)
      if (!field.isKey) "${field.word}="].join(", ")}";

String _fieldsOf(String id) => 'Name what to set of "$id"; ${_fields()}';

/// Throws a [FormatException] saying why when no play reaches the key of
/// [clip] for its track ([ClipTrack.reaches]), naming the nearest keys or
/// the kind of key its track takes.
void checkClipKey(StudioKeys keys, StudioClip clip) {
  if (clip.track.reaches(clip.key, keys.reaches)) return;
  if (keys.kindOf(clip.key) case final kind?) {
    throw FormatException(
      '"${clip.key}" is a ${kind.name}; a ${clip.track.name} clip is tied to '
      "a ${clip.track.keysWord}",
    );
  }
  final near = keys.nearest(clip.key);
  throw FormatException(
    'No stage or beat of the talk has the key "${clip.key}". '
    "${near.isEmpty ? "presentor studio show lists every key." : "Nearest: ${near.join(", ")}"}",
  );
}

/// The clip [addition] makes of [sound], under [id] for a clip that is not
/// one per key: its options applied.
///
/// Throws a [FormatException] for an option that does not read, or a clip
/// that is no clip.
StudioClip clipOf(
  ClipAddition addition, {
  required StudioSound sound,
  String? id,
}) {
  var clip = StudioClip(
    id: id,
    track: addition.track,
    key: addition.key,
    sound: sound,
  );
  for (final MapEntry(key: field, value: text) in addition.fields.entries) {
    clip = clip.withText(field, text, sounds: {sound.hash: sound});
  }
  return clip;
}

/// The `sound=` [words] name, as `presentor studio clip put` takes them,
/// or null.
String? soundOfPut(List<String> words) => [
  for (final word in words)
    if (word.startsWith("${ClipField.sound.word}="))
      word.substring(ClipField.sound.word.length + 1),
].lastOrNull;

/// The clip `presentor studio clip put` writes: [id] with every value
/// [words] give, as `<field>=<value>`, of a sound of [sounds]. Track, key
/// and sound must be given; the rest is as `clip add` leaves it.
///
/// Throws a [FormatException] saying what is wrong.
StudioClip parseClipPut(
  String id,
  List<String> words,
  Map<String, StudioSound> sounds,
) {
  final fields = <ClipField, String>{
    for (final word in words)
      if (_option(word) case (final name, final value)) _field(name): value,
  };
  String needed(ClipField field) =>
      fields.remove(field) ??
      (throw FormatException(
        "clip put writes a whole clip: give it ${field.word}=",
      ));
  final track = ClipTrack.parse(needed(ClipField.track));
  var clip = StudioClip(
    id: id,
    track: track,
    key: needed(ClipField.key),
    sound: sounds.named(needed(ClipField.sound)),
  );
  for (final MapEntry(key: field, value: text) in fields.entries) {
    clip = clip.withText(field, text, sounds: sounds);
  }
  return clip;
}

/// An id for a clip of the audio at [file] that none of [taken] has: its
/// name without the extension, in letters, digits, `_` and `-`.
String clipIdFor(String file, Iterable<String> taken) {
  final base = p
      .basenameWithoutExtension(file)
      .replaceAll(RegExp("[^A-Za-z0-9_-]+"), "_");
  final name = base.isEmpty ? "clip" : base;
  final used = taken.toSet();
  if (!used.contains(name)) return name;
  for (var count = 2; ; count++) {
    if (!used.contains("${name}_$count")) return "${name}_$count";
  }
}

/// Brings back the audio of the sound [hash] into the talk at [talk], its
/// folder, from the git history of its repository, when the file is gone,
/// such as after a merge that took the side that removed it. Since a
/// sound's file is named by its hash, any commit that holds a file of that
/// name holds that audio: the commit that is being merged, rebased or
/// picked, or any branch. Returns the file, or null when no commit holds
/// it.
File? restoreAudio(String talk, String hash) {
  final folder = Directory(talk);
  if (folder.existsSync()) {
    for (final file in Directory(
      p.join(talk, StudioSound.folder),
    ).listSyncOrEmpty()) {
      if (p.basenameWithoutExtension(file.path) == hash) return File(file.path);
    }
  }
  ProcessResult git(List<String> arguments) =>
      Process.runSync("git", arguments, workingDirectory: talk);
  final heads = [
    "HEAD",
    for (final head in [
      "MERGE_HEAD",
      "REBASE_HEAD",
      "CHERRY_PICK_HEAD",
      "REVERT_HEAD",
      "ORIG_HEAD",
    ])
      if (git(["rev-parse", "-q", "--verify", head]).exitCode == 0) head,
  ];
  final listed = git([
    "log",
    "--format=commit %H",
    "--name-only",
    "--all",
    ...heads,
    "--",
    ":(glob)${StudioSound.folder}/$hash.*",
  ]);
  if (listed.exitCode != 0) return null;
  String? commit;
  for (final line in "${listed.stdout}".split("\n")) {
    if (line.startsWith("commit ")) {
      commit = line.substring("commit ".length);
      continue;
    }
    if (line.trim().isEmpty || commit == null) continue;
    if (git(["cat-file", "-e", "$commit:$line"]).exitCode != 0) continue;
    final taken = git(["checkout", commit, "--", ":/$line"]);
    if (taken.exitCode != 0) continue;
    final root = "${git(["rev-parse", "--show-toplevel"]).stdout}".trim();
    return File(p.join(root, line));
  }
  return null;
}

extension on Directory {
  List<FileSystemEntity> listSyncOrEmpty() =>
      existsSync() ? listSync() : const [];
}
