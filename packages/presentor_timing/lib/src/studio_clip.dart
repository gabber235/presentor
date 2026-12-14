import "package:collection/collection.dart";
import "package:meta/meta.dart";
import "package:presentor_timing/src/overrides.dart";
import "package:presentor_timing/src/script_key.dart";
import "package:presentor_timing/src/studio_setting.dart";
import "package:presentor_timing/src/studio_table.dart";

/// The track a [StudioClip] plays on, and every rule that differs by
/// track, in one place: which keys it may play with, whether it is one
/// per key and holds its stage, whether its sound is trimmed to where it
/// sounds, and whether it plays on across stages.
enum ClipTrack {
  /// The voice: one clip per stage, keyed by the stage, which holds its
  /// stage until it ends ([StudioLayer]) and plays its sound whole.
  voice(
    kinds: {StudioKind.stage},
    onePerKey: true,
    holdsStage: true,
    trimmed: false,
    playsOn: false,
  ),

  /// A sound effect, tied to a stage or a beat; sounds may overlap, each
  /// plays for every cue its key covers, every round of a loop, and only
  /// where its sound is not silent ([StudioSound.start]).
  sound(
    kinds: {StudioKind.stage, StudioKind.beat},
    onePerKey: false,
    holdsStage: false,
    trimmed: true,
    playsOn: false,
  ),

  /// A piece of music, tied to a stage or a beat: it starts once, the first
  /// time its key starts, and plays on across stages until it ends or the
  /// next piece takes over ([handover]).
  music(
    kinds: {StudioKind.stage, StudioKind.beat},
    onePerKey: false,
    holdsStage: false,
    trimmed: false,
    playsOn: true,
  );

  const ClipTrack({
    required this.kinds,
    required this.onePerKey,
    required this.holdsStage,
    required this.trimmed,
    required this.playsOn,
  });

  /// The track a clip plays on when none is named.
  static const added = voice;

  /// How long a clip that plays on fades out once the next clip of its
  /// track starts ([playsOn]).
  static const handover = Duration(milliseconds: 300);

  /// The kinds of key a clip on this track may play with.
  final Set<StudioKind> kinds;

  /// Whether a key has at most one clip on this track: the clip's id is
  /// then its key ([StudioClip.id]), so a second one replaces the first
  /// and two branches that each add one conflict.
  final bool onePerKey;

  /// Whether a clip on this track holds its stage until it ends, when the
  /// stage has no hold of its own ([StudioLayer]).
  final bool holdsStage;

  /// Whether a clip on this track plays its sound only where it sounds
  /// ([StudioSound.start] to [StudioSound.end]) rather than whole, unless
  /// the clip cuts it itself.
  final bool trimmed;

  /// Whether a clip on this track starts once, at the first cue its key
  /// covers, never again for a later round, and plays on across stages
  /// until it ends or the next clip on its track starts, fading out over
  /// [handover] then ([placeClips]).
  final bool playsOn;

  /// The track called [name], or null for a name no track has.
  static ClipTrack? named(String name) =>
      values.where((track) => track.name == name).firstOrNull;

  /// The track called [name].
  ///
  /// Throws a [FormatException] naming the tracks otherwise.
  static ClipTrack parse(String name) =>
      named(name) ??
      (throw FormatException(
        '"$name" is no track; the tracks are '
        "${values.map((track) => track.name).join(", ")}",
      ));

  /// Whether a play reaches [key] for a clip on this track: [reached] says
  /// whether a play reaches a key of a kind, and only the [kinds] of this
  /// track count.
  bool reaches(
    String key,
    bool Function(StudioKind kind, String key) reached,
  ) => kinds.any((kind) => reached(kind, key));

  /// What a clip on this track plays with, as people read it, such as
  /// `stage or beat`.
  String get keysWord => [for (final kind in kinds) kind.name].join(" or ");
}

const _equality = MapEquality<Object, Object?>();

/// An audio file of a talk and what was measured of it: its [length], and
/// where it [start]s and [end]s sounding (where it is not silent). A row
/// of the studio file's sounds table ([SoundField]), by its [hash].
///
/// A sound is its audio: it is keyed by the sha256 of its bytes, which Git
/// LFS uses as its id too, and its file is named by it ([file]). So the
/// same audio is the same sound on every branch and in every talk, a merge
/// never conflicts on a sound, and another recording is another sound.
/// Clips place a sound ([StudioClip]); one sound can play in many clips.
@immutable
class StudioSound {
  /// Creates the sound of the audio whose sha256 is [hash], called [name],
  /// stored as a [format] file, which is [length] long and sounds from
  /// [start] to [end] (its end without one).
  ///
  /// Throws a [FormatException] when [hash] is no sha256, [length] is not
  /// more than nothing, or it sounds outside its length or not at all.
  StudioSound({
    required String hash,
    required String name,
    required String format,
    required Duration length,
    Duration start = Duration.zero,
    Duration? end,
  }) : this.of({
         SoundField.hash: hash,
         SoundField.name: name,
         SoundField.format: format,
         SoundField.length: length,
         SoundField.start: start,
         SoundField.end: end ?? length,
       });

  /// Creates the sound of [values], as a deck plays them; a value it lacks
  /// is its field's fallback.
  ///
  /// Throws a [FormatException] as the default constructor does.
  StudioSound.of(Map<SoundField, Object?> values)
    : values = Map.unmodifiable({
        for (final field in SoundField.values)
          field: values[field] ?? field.fallback,
      }) {
    if (!_sha256.hasMatch(hash)) {
      throw FormatException('"$hash" is no sha256 of a sound\'s audio');
    }
    if (name.isEmpty || !_format.hasMatch(format)) {
      throw FormatException(
        "The sound $hash needs a name and a format, not \"$name\" and "
        "\"$format\"",
      );
    }
    if (length <= Duration.zero) {
      throw FormatException("The sound $name is empty: it lasts $length");
    }
    if (start.isNegative || end > length || start >= end) {
      throw FormatException(
        "The sound $name sounds from ${start.inMilliseconds}ms to "
        "${end.inMilliseconds}ms, outside its ${length.inMilliseconds}ms",
      );
    }
  }

  /// The sound a row of the sounds table holds, by column.
  ///
  /// Throws a [FormatException] when the row is no sound.
  factory StudioSound.ofRow(Map<String, Object?> row) =>
      StudioSound.of(StudioTable.sounds.valuesOf(row));

  /// The folder of a talk that holds its audio, which Git LFS stores.
  static const folder = "audio";

  static final _sha256 = RegExp(r"^[0-9a-f]{64}$");
  static final _format = RegExp(r"^[a-z0-9]+$");

  /// Every value of the sound, by its field, as a deck plays it.
  final Map<SoundField, Object?> values;

  /// The sha256 of the audio, in lowercase hex: the sound's id.
  String get hash => values[SoundField.hash]! as String;

  /// What people call it, such as `liftoff`.
  String get name => values[SoundField.name]! as String;

  /// The extension of its file, such as `wav`.
  String get format => values[SoundField.format]! as String;

  /// How long the audio is, as measured.
  Duration get length => values[SoundField.length]! as Duration;

  /// Where the audio starts sounding: its silence at the start ends.
  Duration get start => values[SoundField.start]! as Duration;

  /// Where the audio stops sounding: its silence at the end starts, or its
  /// [length].
  Duration get end => values[SoundField.end]! as Duration;

  /// The path of the audio, relative to the talk's folder, named by its
  /// hash, such as `audio/9f86d08...0a08.wav`.
  String get file => "$folder/$hash.$format";

  /// The row of the sounds table that holds it, by column.
  Map<String, Object?> toRow() => StudioTable.sounds.rowOf(values);

  @override
  bool operator ==(Object other) =>
      other is StudioSound && _equality.equals(other.values, values);

  @override
  int get hashCode => _equality.hash(values);

  @override
  String toString() =>
      "StudioSound($name ${hash.substring(0, 12)}, "
      "${length.inMilliseconds}ms, sounds ${start.inMilliseconds}ms to "
      "${end.inMilliseconds}ms)";
}

/// Finding a sound of a talk's sounds, by hash.
extension StudioSounds on Map<String, StudioSound> {
  /// The sound [text] names: its hash, or the name only one sound has.
  ///
  /// Throws a [FormatException] naming the sounds otherwise.
  StudioSound named(String text) {
    if (this[text] case final sound?) return sound;
    final called = [
      for (final sound in values)
        if (sound.name == text) sound,
    ];
    if (called case [final only]) return only;
    throw FormatException(
      called.isEmpty
          ? 'The talk has no sound "$text"; its sounds are '
                "${isEmpty ? "none" : [for (final sound in values) "${sound.name} (${sound.hash})"].join(", ")}"
          : '${called.length} sounds are called "$text"; name one by its '
                "hash: ${called.map((sound) => sound.hash).join(", ")}",
    );
  }
}

/// A [sound] that plays when the deck reaches a key: a stage or a beat,
/// every round of a loop for a key without its rounds ([ScriptKey.covers]).
///
/// The clip starts [offset] after its key starts, which may be before it,
/// at [gain], and plays its sound from [from] to [to]: where it cuts the
/// sound ([cutIn], [cutOut]), or else where its [track] plays a sound
/// ([ClipTrack.trimmed]). A row of the studio file's clips table
/// ([ClipField]), by its [id].
@immutable
class StudioClip {
  /// Creates the clip [id] on [track] of [sound], tied to [key].
  ///
  /// A clip on a track with one clip per key ([ClipTrack.onePerKey]), the
  /// voice, has its [key] as its id, and [id] is left out. Any other needs
  /// an [id] of one word without `/`, so it is never the id of a voice.
  ///
  /// Throws a [FormatException] when [key] is no key of a stage or a beat
  /// ([ScriptKey.isKey], not a mark), the id is wrong, [gain] is no finite
  /// number, [cutOut] lies past the end of the sound, or the clip keeps
  /// nothing of its sound.
  StudioClip({
    required ClipTrack track,
    required String key,
    required StudioSound sound,
    String? id,
    Duration offset = Duration.zero,
    double gain = 0,
    Duration? cutIn,
    Duration? cutOut,
  }) : this.of({
         ClipField.id: id,
         ClipField.key: key,
         ClipField.track: track.name,
         ClipField.offset: offset,
         ClipField.gain: gain,
         ClipField.cutIn: cutIn,
         ClipField.cutOut: cutOut,
       }, sound);

  /// Creates the clip of [values], as a deck plays them, that plays
  /// [sound]; a value it lacks is its field's fallback, and the id of a
  /// clip of a track with one clip per key is its key.
  ///
  /// Throws a [FormatException] as the default constructor does, and when
  /// [values] name another sound than [sound].
  StudioClip.of(Map<ClipField, Object?> values, this.sound)
    : track = ClipTrack.parse("${values[ClipField.track]}"),
      values = Map.unmodifiable({
        for (final field in ClipField.values)
          field: values[field] ?? field.fallback,
        ClipField.sound: values[ClipField.sound] ?? sound.hash,
      }) {
    if (!ScriptKey.isKey(key) || ScriptKey.isMark(key)) {
      throw FormatException(
        '"$key" is no key of a stage or a beat, such as Launch/liftoff or '
        "Launch/liftoff/climb, so no clip can be tied to it",
      );
    }
    if (this.values[ClipField.sound] != sound.hash) {
      throw FormatException(
        "The clip ${values[ClipField.id]} plays "
        "${this.values[ClipField.sound]}, not the sound ${sound.hash}",
      );
    }
    final given = values[ClipField.id];
    if (track.onePerKey && given != null && given != key) {
      throw FormatException(
        "A ${track.name} clip is the one of its key, so its id is its key "
        "$key, not $given",
      );
    }
    if (!track.onePerKey &&
        (given is! String || given.isEmpty || _badId.hasMatch(given))) {
      throw FormatException(
        '"${given ?? ""}" is no clip id: give it one '
        'word without "/"',
      );
    }
    if (!gain.isFinite) {
      throw FormatException("The clip $id has no gain: $gain");
    }
    if (cutOut case final out? when out > sound.length) {
      throw FormatException(
        "The clip $id cuts its sound at ${out.inMilliseconds}ms, past its "
        "end at ${sound.length.inMilliseconds}ms",
      );
    }
    if (from.isNegative || from >= to) {
      throw FormatException(
        "The clip $id keeps nothing of its sound: it plays from "
        "${from.inMilliseconds}ms to ${to.inMilliseconds}ms",
      );
    }
  }

  /// The clip a row of the clips table holds, by column, with its sound
  /// from [sounds], by hash.
  ///
  /// Throws a [FormatException] when the row is no clip, such as one whose
  /// sound is not there or whose cut lies past its sound's end.
  factory StudioClip.ofRow(
    Map<String, Object?> row,
    Map<String, StudioSound> sounds,
  ) {
    final values = StudioTable.clips.valuesOf(row);
    final hash = values[ClipField.sound]! as String;
    final sound =
        sounds[hash] ??
        (throw FormatException(
          "The clip ${values[ClipField.id]} plays the sound $hash, which the "
          "talk does not hold",
        ));
    return StudioClip.of(values, sound);
  }

  static final _badId = RegExp(r"[\s/]");

  /// Every value of the clip, by its field, as a deck plays it.
  final Map<ClipField, Object?> values;

  /// The track it plays on.
  final ClipTrack track;

  /// The sound it plays.
  final StudioSound sound;

  /// The id of the clip in its talk, such as `tick`, or for a voice its
  /// stage's key.
  String get id => switch (values[ClipField.id]) {
    final String id when !track.onePerKey => id,
    _ => key,
  };

  /// The key of the stage or beat it plays with, such as `Launch/liftoff`.
  String get key => values[ClipField.key]! as String;

  /// When it starts from the start of its key; negative to start before
  /// it, such as to land an impact on its frame.
  Duration get offset => values[ClipField.offset]! as Duration;

  /// Its gain in decibels, 0 to play it as recorded.
  double get gain => values[ClipField.gain]! as double;

  /// Where in its sound it starts, in place of where its track starts a
  /// sound; null to leave that to the track.
  Duration? get cutIn => values[ClipField.cutIn] as Duration?;

  /// Where in its sound it stops, in place of where its track stops a
  /// sound; null to leave that to the track.
  Duration? get cutOut => values[ClipField.cutOut] as Duration?;

  /// Where in its sound it starts playing: [cutIn], or where its sound
  /// starts sounding on a trimmed track, or its start.
  Duration get from => cutIn ?? (track.trimmed ? sound.start : Duration.zero);

  /// Where in its sound it stops playing: [cutOut], or where its sound
  /// stops sounding on a trimmed track, or its end.
  Duration get to => cutOut ?? (track.trimmed ? sound.end : sound.length);

  /// How long it plays: from [from] to [to].
  Duration get played => to - from;

  /// When it ends from the start of its key.
  Duration get end => offset + played;

  /// The row of the clips table that holds it, by column.
  Map<String, Object?> toRow() =>
      StudioTable.clips.rowOf({...values, ClipField.id: id});

  /// This clip with [changes] in place of its own values, and [sound] in
  /// place of its sound. A clip that comes to a track with one clip per key
  /// takes its key as its id; one that leaves such a track takes the id
  /// [changes] give, or else one made of the name of its sound
  /// ([clipIdFor]).
  ///
  /// Throws a [FormatException] when the clip it makes is no clip.
  StudioClip withValues(Map<ClipField, Object?> changes, {StudioSound? sound}) {
    final played = sound ?? this.sound;
    final next = {
      ...values,
      ClipField.id: id,
      ...changes,
      ClipField.sound: played.hash,
    };
    final track = ClipTrack.parse("${next[ClipField.track]}");
    if (track.onePerKey) {
      next[ClipField.id] = null;
    } else if (this.track.onePerKey && !changes.containsKey(ClipField.id)) {
      next[ClipField.id] = clipIdFor(played.name);
    }
    return StudioClip.of(next, played);
  }

  /// This clip with [field] read from [text], as people write it ([show]);
  /// a sound is one of [sounds], by its hash or name.
  ///
  /// Throws a [FormatException] saying how to write it when [text] does not
  /// read as a value of [field], or the clip it makes is no clip.
  StudioClip withText(
    ClipField field,
    String text, {
    required Map<String, StudioSound> sounds,
  }) => field == ClipField.sound
      ? withValues(const {}, sound: sounds.named(text))
      : withValues({field: StudioTable.clips.parse(field, text)});

  /// The value of [field] as people write it: what [withText] reads.
  String show(ClipField field) => StudioTable.clips.show(field, toRow())!;

  /// This clip with the values given in place of its own ([withValues]).
  StudioClip copyWith({
    String? id,
    ClipTrack? track,
    String? key,
    StudioSound? sound,
    Duration? offset,
    double? gain,
    Duration? Function()? cutIn,
    Duration? Function()? cutOut,
  }) => withValues({
    ClipField.id: ?id,
    ClipField.track: ?track?.name,
    ClipField.key: ?key,
    ClipField.offset: ?offset,
    ClipField.gain: ?gain,
    if (cutIn != null) ClipField.cutIn: cutIn(),
    if (cutOut != null) ClipField.cutOut: cutOut(),
  }, sound: sound);

  @override
  bool operator ==(Object other) =>
      other is StudioClip &&
      other.sound == sound &&
      _equality.equals(other.toRow(), toRow());

  @override
  int get hashCode => Object.hash(sound, _equality.hash(toRow()));

  @override
  String toString() =>
      "StudioClip($id ${track.name} ${sound.name} on $key, offset "
      "${offset.inMilliseconds}ms, ${from.inMilliseconds}ms to "
      "${to.inMilliseconds}ms, ${gain}dB)";
}

/// Where a value a deck plays with comes from: its code, a setting of the
/// studio, or the voice clip that holds its stage.
enum StudioSource {
  /// The code, with the deck's own overrides.
  code,

  /// A setting of the studio file.
  studio,

  /// The voice clip of its stage, which holds the stage until it ends.
  voice,
}

/// What a talk's studio file gives a deck: its [settings], its [clips], the
/// holds the clips give ([voiceHolds]), and the [overrides] a deck plays
/// with, both together. Each value says where it comes from ([sourceOf]).
@immutable
class StudioLayer {
  /// The layer of [settings] and [clips]: a stage with a clip on a track
  /// that holds its stage ([ClipTrack.holdsStage]) and no hold set here
  /// holds until its clip ends ([StudioClip.end]), and never less than
  /// nothing. A hold set for the stage wins over its clip.
  StudioLayer(this.settings, this.clips) : voiceHolds = _holds(settings, clips);

  /// The layer [toJson] wrote: what a build carries into an app or a web
  /// page, which have no studio file to read.
  ///
  /// Throws a [FormatException] for a row that is no sound or clip.
  factory StudioLayer.fromJson(Map<String, Object?> json) {
    List<Map<String, Object?>> rows(String name) => [
      for (final row in json[name] as List? ?? const [])
        (row as Map).cast<String, Object?>(),
    ];
    final sounds = {
      for (final row in rows("sounds"))
        if (StudioSound.ofRow(row) case final sound) sound.hash: sound,
    };
    return StudioLayer(
      Overrides.fromJson(
        (json["settings"] as Map? ?? const {}).cast<String, Object?>(),
      ),
      [for (final row in rows("clips")) StudioClip.ofRow(row, sounds)],
    );
  }

  /// The layer of a talk without a studio file.
  static final none = StudioLayer(Overrides.none, const []);

  /// The settings of the studio file.
  final Overrides settings;

  /// The clips of the studio file.
  final List<StudioClip> clips;

  /// The holds the clips give the stages without a hold of their own.
  final Overrides voiceHolds;

  /// What a deck plays with over its own overrides: [settings] and
  /// [voiceHolds].
  late final Overrides overrides = settings.merge(voiceHolds);

  /// Whether the layer changes nothing a deck plays or a film mixes.
  bool get isEmpty => settings.isEmpty && clips.isEmpty;

  /// The sounds its clips play, by hash.
  Map<String, StudioSound> get sounds => {
    for (final clip in clips) clip.sound.hash: clip.sound,
  };

  /// The layer as JSON: its settings ([Overrides.toJson]) and the rows of
  /// its sounds and clips, by column, as the studio file stores them.
  Map<String, Object?> toJson() => {
    "settings": settings.toJson(),
    "sounds": [for (final sound in sounds.values) sound.toRow()],
    "clips": [for (final clip in clips) clip.toRow()],
  };

  /// Where the value of [setting] for [key] comes from.
  StudioSource sourceOf(StudioSetting setting, String key) {
    if (settings.valueOf<Object>(setting, key) != null) {
      return StudioSource.studio;
    }
    if (voiceHolds.valueOf<Object>(setting, key) != null) {
      return StudioSource.voice;
    }
    return StudioSource.code;
  }

  static Overrides _holds(Overrides settings, List<StudioClip> clips) =>
      Overrides({
        for (final clip in clips)
          if (clip.track.holdsStage &&
              settings.valueOf<Duration>(StudioSetting.hold, clip.key) == null)
            StudioSetting.hold.on(clip.key): clip.end.isNegative
                ? Duration.zero
                : clip.end,
      });

  @override
  bool operator ==(Object other) =>
      other is StudioLayer &&
      other.settings == settings &&
      _sameClips(other.clips, clips);

  @override
  int get hashCode => Object.hash(settings, Object.hashAll(clips));

  static bool _sameClips(List<StudioClip> a, List<StudioClip> b) {
    if (a.length != b.length) return false;
    for (var index = 0; index < a.length; index++) {
      if (a[index] != b[index]) return false;
    }
    return true;
  }
}

/// The moment a stage or a beat started in a play: its [key], with its
/// rounds, which of the two it is ([kind]), and when, [at], on the clock of
/// the play.
typedef StudioCue = ({String key, StudioKind kind, Duration at});

/// A [clip] placed in a play: it plays for the cue of [key], which started
/// [at], from [start], its offset after that, until it ends, or until a
/// later clip of its track takes over ([until]).
@immutable
class PlacedClip {
  /// Places [clip] for the cue of [key] at [at], playing on until [until]
  /// when a later clip of its track takes over then.
  PlacedClip(this.clip, this.key, this.at, {this.until})
    : start = at + clip.offset;

  /// The clip that plays.
  final StudioClip clip;

  /// The key of the stage or beat it plays with, with its rounds, such as
  /// `Launch/fall/bounce#2/drop`.
  final String key;

  /// When [key] started.
  final Duration at;

  /// When the clip starts: [at] moved by its offset.
  final Duration start;

  /// When a later clip of its track starts and takes over, for a clip that
  /// plays on ([ClipTrack.playsOn]), or null.
  final Duration? until;

  /// The round of the innermost loop in [key] ([ScriptKey.roundOf]).
  int? get round => ScriptKey.roundOf(key);

  /// When it starts to fade out, over [ClipTrack.handover], since a later
  /// clip took over before it ended; null when it plays to its end.
  Duration? get fadeAt => switch (until) {
    final until? when until < start + clip.played => until,
    _ => null,
  };

  /// When the clip ends: at the end of what it plays, or once it faded
  /// out after a later clip took over.
  Duration get end {
    final whole = start + clip.played;
    final faded = fadeAt;
    if (faded == null) return whole;
    final out = faded + ClipTrack.handover;
    return out < whole ? out : whole;
  }

  /// This placement moved by [by] on the clock of the play, such as onto
  /// a film's clock that starts later.
  PlacedClip movedBy(Duration by) =>
      PlacedClip(clip, key, at + by, until: until == null ? null : until! + by);

  /// This placement, ended by a later clip of its track that starts at
  /// [until].
  PlacedClip handedOver(Duration until) =>
      PlacedClip(clip, key, at, until: until);

  /// The placed clip as JSON, with its times in milliseconds.
  Map<String, Object?> toJson() => {
    "clip": clip.id,
    "track": clip.track.name,
    "sound": clip.sound.hash,
    "name": clip.sound.name,
    "key": key,
    "round": ?round,
    "atMs": at.inMilliseconds,
    "startMs": start.inMilliseconds,
    "fromMs": clip.from.inMilliseconds,
    "playsMs": (end - start).inMilliseconds,
    "fadeAtMs": ?fadeAt?.inMilliseconds,
    "offsetMs": clip.offset.inMilliseconds,
    "gainDb": clip.gain,
  };

  @override
  bool operator ==(Object other) =>
      other is PlacedClip &&
      other.clip == clip &&
      other.key == key &&
      other.at == at &&
      other.until == until;

  @override
  int get hashCode => Object.hash(clip, key, at, until);

  @override
  String toString() =>
      "PlacedClip(${clip.id} on $key at ${at.inMilliseconds}ms, starts "
      "${start.inMilliseconds}ms, ends ${end.inMilliseconds}ms)";
}

/// Where [clips] play for [cues], the stages and beats a play started and
/// when, in the order they start: the one placement of clips, for the
/// timeline and a film.
///
/// A clip plays only with a cue of a kind its track plays with
/// ([ClipTrack.kinds]), so a voice plays only with its stage, and for
/// every cue its key covers ([ScriptKey.covers]), so a key without its
/// rounds plays every round of its loop. A clip that plays on
/// ([ClipTrack.playsOn]), music, plays only for the first cue its key
/// covers, and plays on until it ends or the next clip of its track
/// starts ([PlacedClip.until]).
List<PlacedClip> placeClips(
  Iterable<StudioCue> cues,
  Iterable<StudioClip> clips,
) {
  final all = [
    for (final (:key, :kind, :at) in cues)
      for (final clip in clips)
        if (clip.track.kinds.contains(kind) && ScriptKey.covers(clip.key, key))
          PlacedClip(clip, key, at),
  ]..sort((a, b) => a.start.compareTo(b.start));
  final started = <String>{};
  final placed = [
    for (final clip in all)
      if (!clip.clip.track.playsOn || started.add(clip.clip.id)) clip,
  ];
  return [
    for (final (index, clip) in placed.indexed)
      if (!clip.clip.track.playsOn)
        clip
      else
        switch (placed
            .skip(index + 1)
            .where(
              (next) =>
                  next.clip.track == clip.clip.track && next.start > clip.start,
            )
            .firstOrNull) {
          final next? => clip.handedOver(next.start),
          null => clip,
        },
  ];
}

/// An id for a clip of the sound called [name] that none of [taken] has:
/// the name in letters, digits, `_` and `-`, with a number after it when
/// that is taken, such as `my_take_2` for `my take`.
String clipIdFor(String name, [Iterable<String> taken = const []]) {
  final base = name.replaceAll(RegExp("[^A-Za-z0-9_-]+"), "_");
  final id = base.isEmpty ? "clip" : base;
  final used = taken.toSet();
  if (!used.contains(id)) return id;
  for (var count = 2; ; count++) {
    if (!used.contains("${id}_$count")) return "${id}_$count";
  }
}
