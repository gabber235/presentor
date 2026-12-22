import "package:presentor_cli/src/studio/studio_keys.dart";
import "package:presentor_timing/presentor_timing.dart";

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
  ClipField.fadeIn,
  ClipField.fadeOut,
  ClipField.fit,
  ClipField.length,
  ClipField.loop,
  ClipField.until,
  ClipField.handover,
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
/// the kind of key its track takes, or none reaches the key it plays until.
void checkClipKey(StudioKeys keys, StudioClip clip) {
  if (clip.until case final until?
      when !clip.track.reaches(until, keys.reaches)) {
    throw _unknownKey(keys, until);
  }
  if (clip.key == StudioClip.fixed || clip.parentId != null) return;
  if (clip.track.reaches(clip.key, keys.reaches)) return;
  if (keys.kindOf(clip.key) case final kind?) {
    throw FormatException(
      '"${clip.key}" is a ${kind.name}; a ${clip.track.name} clip is tied to '
      "a ${clip.track.keysWord}",
    );
  }
  throw _unknownKey(keys, clip.key);
}

FormatException _unknownKey(StudioKeys keys, String key) {
  final near = keys.nearest(key);
  return FormatException(
    'No stage or beat of the talk has the key "$key". '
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
    sound: TalkSound(sound),
  );
  for (final MapEntry(key: field, value: text) in addition.fields.entries) {
    clip = clip.withText(field, text, sounds: {sound.hash: sound});
  }
  return clip;
}

/// The clip `presentor studio clip put` writes: [id] with every value
/// [words] give, as `<field>=<value>`, of a sound of [sounds]. Track and
/// key must be given, and the sound of a clip off the pick; a pick's sound
/// only a pin sets ([ClipTrack.soundNamed]), so a pick keeps the sound of
/// the row of [clips] that plays for its key ([PickRows.pickRowOf]), such
/// as a pin that covers every round, or is left to the library. The rest
/// is as `clip add` leaves it.
///
/// Throws a [FormatException] saying what is wrong.
StudioClip parseClipPut(
  String id,
  List<String> words,
  Map<String, StudioSound> sounds, {
  Iterable<StudioClip> clips = const [],
}) {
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
  final key = needed(ClipField.key);
  final before = track == ClipTrack.pick
      ? clips.pickRowOf(key)
      : clips.where((clip) => clip.id == id).firstOrNull;
  var clip = StudioClip(
    id: id,
    track: track,
    key: key,
    sound: switch (fields.remove(ClipField.sound)) {
      final named? => track.soundNamed(named, sounds),
      null => switch (before?.sound) {
        final kept? when before!.track == track && kept is! TalkSound => kept,
        _ => track.soundOf(null, sounds, clip: id),
      },
    },
  );
  for (final MapEntry(key: field, value: text) in fields.entries) {
    clip = clip.withText(field, text, sounds: sounds);
  }
  return clip;
}
