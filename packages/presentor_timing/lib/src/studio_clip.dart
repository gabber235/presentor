import "package:meta/meta.dart";
import "package:presentor_timing/src/overrides.dart";
import "package:presentor_timing/src/script_key.dart";
import "package:presentor_timing/src/studio_setting.dart";

/// The track a [StudioClip] plays on.
enum ClipTrack {
  /// The voice: one clip per stage, which holds its stage until it ends
  /// ([VoiceHolds.withVoiceHolds]).
  voice,

  /// A sound effect, tied to a beat or a stage; sounds may overlap.
  sound,

  /// A piece of music; several may play.
  music;

  /// The track called [name], or null for a name no track has.
  static ClipTrack? named(String name) =>
      values.where((track) => track.name == name).firstOrNull;
}

/// A piece of audio that plays when the deck reaches a key: a stage or a
/// beat, every round of a loop for a key without its rounds
/// ([ScriptKey.covers]).
///
/// The clip starts [offset] after its key starts, which may be before it,
/// and plays its [file] from [trimIn] to [trimOut] at [gain]. A row of the
/// studio file's clips table, by its [id].
@immutable
class StudioClip {
  /// Creates the clip [id] on [track], of the audio [file] (relative to
  /// the talk's folder) that is [length] long, tied to [key].
  ///
  /// Throws a [FormatException] when [key] is no key of a stage or a beat
  /// ([ScriptKey.isKey], not a mark), [id] is empty or holds a space, or
  /// the trim keeps nothing of the clip.
  StudioClip({
    required this.id,
    required this.track,
    required this.file,
    required this.key,
    required this.length,
    this.offset = Duration.zero,
    this.trimIn = Duration.zero,
    this.trimOut,
    this.gain = 0,
  }) {
    if (id.isEmpty || id.contains(RegExp(r"\s"))) {
      throw FormatException('"$id" is no clip id: give it one word');
    }
    if (!ScriptKey.isKey(key) || ScriptKey.isMark(key)) {
      throw FormatException(
        '"$key" is no key of a stage or a beat, such as Launch/liftoff or '
        "Launch/liftoff/climb, so no clip can be tied to it",
      );
    }
    if (trimIn.isNegative || trimIn >= (trimOut ?? length)) {
      throw FormatException(
        "The clip $id keeps nothing: it plays from ${trimIn.inMilliseconds}ms "
        "to ${(trimOut ?? length).inMilliseconds}ms",
      );
    }
  }

  /// The id of the clip in its talk, such as `liftoff`.
  final String id;

  /// The track it plays on.
  final ClipTrack track;

  /// The path of its audio, relative to the talk's folder, such as
  /// `audio/liftoff.wav`.
  final String file;

  /// The key of the stage or beat it plays with, such as `Launch/liftoff`.
  final String key;

  /// How long the audio [file] is, as measured when the clip was added.
  final Duration length;

  /// When it starts from the start of its key; negative to start before
  /// it, such as to land an impact on its frame.
  final Duration offset;

  /// Where in [file] it starts playing.
  final Duration trimIn;

  /// Where in [file] it stops playing, or null to play to its end.
  final Duration? trimOut;

  /// Its gain in decibels, 0 to play it as recorded.
  final double gain;

  /// How long it plays: from [trimIn] to [trimOut].
  Duration get played => (trimOut ?? length) - trimIn;

  /// When it ends from the start of its key.
  Duration get end => offset + played;

  /// This clip with the values given in place of its own.
  StudioClip copyWith({
    ClipTrack? track,
    String? key,
    Duration? offset,
    Duration? trimIn,
    Duration? Function()? trimOut,
    double? gain,
  }) => StudioClip(
    id: id,
    track: track ?? this.track,
    file: file,
    key: key ?? this.key,
    length: length,
    offset: offset ?? this.offset,
    trimIn: trimIn ?? this.trimIn,
    trimOut: trimOut == null ? this.trimOut : trimOut(),
    gain: gain ?? this.gain,
  );

  @override
  bool operator ==(Object other) =>
      other is StudioClip &&
      other.id == id &&
      other.track == track &&
      other.file == file &&
      other.key == key &&
      other.length == length &&
      other.offset == offset &&
      other.trimIn == trimIn &&
      other.trimOut == trimOut &&
      other.gain == gain;

  @override
  int get hashCode =>
      Object.hash(id, track, file, key, length, offset, trimIn, trimOut, gain);

  @override
  String toString() =>
      "StudioClip($id ${track.name} $file on $key, offset "
      "${offset.inMilliseconds}ms, ${trimIn.inMilliseconds}ms to "
      "${(trimOut ?? length).inMilliseconds}ms, ${gain}dB)";
}

/// The holds that voice clips give their stages.
extension VoiceHolds on Overrides {
  /// These overrides with a hold for every stage that has a [ClipTrack.voice]
  /// clip in [clips] and no hold of its own here: the stage holds until its
  /// clip ends ([StudioClip.end]), and never less than nothing. A hold set
  /// for the stage wins over its clip.
  Overrides withVoiceHolds(Iterable<StudioClip> clips) {
    final holds = <StudioCell, Object>{};
    for (final clip in clips) {
      if (clip.track != ClipTrack.voice) continue;
      if (valueOf<Duration>(StudioSetting.hold, clip.key) != null) continue;
      final cell = StudioSetting.hold.on(clip.key);
      final end = clip.end.isNegative ? Duration.zero : clip.end;
      final before = holds[cell] as Duration?;
      if (before != null && before >= end) continue;
      holds[cell] = end;
    }
    return merge(Overrides(holds));
  }
}
