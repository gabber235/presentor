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
/// audio file, and its `<field>=<value>` options, among them `id=`.
typedef ClipAddition = ({
  String key,
  String file,
  String? id,
  ClipTrack track,
  Map<ClipField, String> fields,
});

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
  var track = ClipTrack.voice;
  final fields = <ClipField, String>{};
  for (final option in options) {
    final (name, value) = _option(option);
    if (name == "id") {
      id = value;
      continue;
    }
    final field = _field(name);
    if (field == ClipField.track) {
      track =
          ClipTrack.named(value) ??
          (throw FormatException(
            '"$value" is no track; the tracks are '
            "${ClipTrack.values.map((track) => track.name).join(", ")}",
          ));
      continue;
    }
    if (field == ClipField.key) {
      throw const FormatException(
        "The key comes first in clip add, not as key=",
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

/// Throws a [FormatException] saying why when [clip] cannot play: no play
/// reaches its key ([StudioKeys]), naming the nearest keys, or a voice clip
/// is not tied to a stage.
void checkClipKey(StudioKeys keys, StudioClip clip) {
  if (reachesClip(keys, clip)) return;
  if (clip.track == ClipTrack.voice && keys.kindOf(clip.key) != null) {
    throw FormatException(
      '"${clip.key}" is a ${keys.kindOf(clip.key)!.name}; a voice clip is '
      "tied to a stage, which it holds until it ends",
    );
  }
  final near = keys.nearest(clip.key);
  throw FormatException(
    'No stage or beat of the talk has the key "${clip.key}". '
    "${near.isEmpty ? "presentor studio show lists every key." : "Nearest: ${near.join(", ")}"}",
  );
}

/// Whether a play reaches the key of [clip]: a stage for a voice clip, a
/// stage or a beat for any other.
bool reachesClip(StudioKeys keys, StudioClip clip) =>
    keys.reaches(StudioKind.stage, clip.key) ||
    clip.track != ClipTrack.voice && keys.reaches(StudioKind.beat, clip.key);

/// The clip [addition] makes of the audio that is [length] long, under
/// [id] and stored at [file] in the talk: its options applied, and a sound
/// without a trim of its own trimmed where it is silent at its edges
/// ([sounding]).
///
/// Throws a [FormatException] for an option that does not read.
StudioClip clipOf(
  ClipAddition addition, {
  required String id,
  required String file,
  required Duration length,
  ({Duration start, Duration end})? sounding,
}) {
  final (:key, :track, :fields, file: _, id: _) = addition;
  final trimmed =
      track == ClipTrack.sound &&
      sounding != null &&
      !fields.containsKey(ClipField.trimIn) &&
      !fields.containsKey(ClipField.trimOut);
  var clip = StudioClip(
    id: id,
    track: track,
    file: file,
    key: key,
    length: length,
    trimIn: trimmed ? sounding.start : Duration.zero,
    trimOut: trimmed && sounding.end < length ? sounding.end : null,
  );
  for (final MapEntry(key: field, value: text) in fields.entries) {
    clip = field.apply(clip, text);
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
