import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/studio/studio_keys.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";

/// The folder of a talk that holds its audio, which Git LFS stores.
const audioFolder = "audio";

/// What ffprobe and ffmpeg measure of an audio file.
extension AudioProbe on File {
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
const _addFields = {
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

ClipField _field(String name) =>
    ClipField.named(name) ??
    (throw FormatException('No clip value is called "$name"; ${_fields()}'));

String _fields() =>
    "a clip takes ${ClipField.values.map((field) => "${field.word}=").join(", ")}";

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

/// The sound of the audio file [source], measured, stored as [file] in the
/// talk: its length, and where it sounds ([AudioProbe.sounding]).
///
/// Throws a [FormatException] when ffprobe cannot read it.
StudioSound measureSound(File source, String file) {
  final length = source.audioLength;
  final sounding = source.sounding(length);
  return StudioSound(
    file: file,
    length: length,
    start: sounding?.start ?? Duration.zero,
    end: sounding?.end,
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
    clip = field.apply(clip, text, sounds: {sound.file: sound});
  }
  return clip;
}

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
    sound: soundNamed(needed(ClipField.sound), sounds),
  );
  for (final MapEntry(key: field, value: text) in fields.entries) {
    clip = field.apply(clip, text, sounds: sounds);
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

/// Where the audio [source] goes in the audio folder of the talk at
/// [talk]: under its own name, or a numbered one when another file has
/// that name. The path is relative to the talk.
String audioTargetFor(String talk, String source) {
  final name = p.basename(source);
  final folder = p.join(talk, audioFolder);
  String relative(String file) => p.join(audioFolder, file);
  final target = File(p.join(folder, name));
  if (!target.existsSync() ||
      p.equals(target.absolute.path, File(source).absolute.path) ||
      _same(target, File(source))) {
    return relative(name);
  }
  final stem = p.basenameWithoutExtension(name);
  final extension = p.extension(name);
  for (var count = 2; ; count++) {
    final other = "${stem}_$count$extension";
    final file = File(p.join(folder, other));
    if (!file.existsSync() || _same(file, File(source))) return relative(other);
  }
}

bool _same(File a, File b) {
  if (a.lengthSync() != b.lengthSync()) return false;
  final left = a.readAsBytesSync();
  final right = b.readAsBytesSync();
  for (var index = 0; index < left.length; index++) {
    if (left[index] != right[index]) return false;
  }
  return true;
}

/// Takes our or their side of the audio file at [path] in a git merge that
/// left it in conflict: that side's file, or no file when that side has
/// none, staged. Returns what it did, or null when git holds no conflict on
/// it.
String? takeSide(String path, {required bool ours}) {
  var folder = p.dirname(p.absolute(path));
  while (!Directory(folder).existsSync()) {
    folder = p.dirname(folder);
  }
  ProcessResult git(List<String> arguments) =>
      Process.runSync("git", arguments, workingDirectory: folder);
  final listed = git(["ls-files", "-u", "--", path]);
  final stages = {
    for (final line in "${listed.stdout}".split("\n"))
      if (line.split(RegExp(r"\s+")) case [_, _, final stage, ...])
        int.tryParse(stage),
  };
  if (listed.exitCode != 0 || stages.isEmpty) return null;
  final name = ours ? "ours" : "theirs";
  if (!stages.contains(ours ? 2 : 3)) {
    git(["rm", "-q", "--", path]);
    return "Took $name of ${p.basename(path)}: it has no such file.";
  }
  final taken = git(["checkout", "--$name", "--", path]);
  if (taken.exitCode != 0) {
    throw FormatException("git could not take $name of $path: ${taken.stderr}");
  }
  git(["add", "--", path]);
  return "Took $name of ${p.basename(path)} from the merge.";
}
