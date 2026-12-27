import "package:collection/collection.dart";
import "package:meta/meta.dart";
import "package:presentor_timing/src/placed_clip.dart";
import "package:presentor_timing/src/script_key.dart";
import "package:presentor_timing/src/sound_balance.dart";
import "package:presentor_timing/src/sound_kind.dart";
import "package:presentor_timing/src/sound_library.dart";
import "package:presentor_timing/src/studio_setting.dart";
import "package:presentor_timing/src/studio_sound.dart";
import "package:presentor_timing/src/studio_table.dart";

/// The track a [StudioClip] plays on, and every rule that differs by
/// track, in one place: which keys it may play with, whether it is one
/// per key and holds its stage, whether its sound is trimmed to where it
/// sounds, and whether it plays on across stages. A [pick] plays a sound
/// of the folder's library; every other track plays a sound of its talk.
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

  /// A voice recording placed freely across stage boundaries. Unlike a
  /// stage take it never changes the length of a stage.
  narration(
    kinds: {StudioKind.stage, StudioKind.beat, StudioKind.mark},
    onePerKey: false,
    holdsStage: false,
    trimmed: false,
    playsOn: false,
  ),

  /// A sound effect, tied to a stage, a beat or a mark (a beat's end
  /// too, [ScriptKey.end]); sounds may overlap, each plays for every cue
  /// its key covers, every round of a loop, and only where its sound is
  /// not silent ([StudioSound.start]).
  sound(
    kinds: {StudioKind.stage, StudioKind.beat, StudioKind.mark},
    onePerKey: false,
    holdsStage: false,
    trimmed: true,
    playsOn: false,
  ),

  /// The pick of a sound kind a beat hits ([SoundKind]): one clip per
  /// key, keyed by the cue of its hit, the beat's, a mark's or its end's
  /// ([SoundHit.keyIn]). The beat's code declares it, its sound left to
  /// the library, which picks one of the kind's group per cue
  /// ([AutoSound]); a clip here is the presenter's change to it: a pin to
  /// one sound of the library ([PinnedSound]), a nudge, a gain, a cut or a
  /// mute.
  pick(
    kinds: {StudioKind.beat, StudioKind.mark},
    onePerKey: true,
    holdsStage: false,
    trimmed: true,
    playsOn: false,
  ),

  /// A piece of music, tied to a stage, a beat or a mark: it starts once,
  /// the first time its key starts, and plays on across stages until it
  /// ends, or fades out where it is told to stop ([StudioClip.until]) or
  /// the next piece takes over ([StudioClip.handover]).
  music(
    kinds: {StudioKind.stage, StudioKind.beat, StudioKind.mark},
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
  /// its [StudioClip.handover] then ([placeClips]).
  final bool playsOn;

  /// Whether a clip on this track plays at a level of its own
  /// ([SoundBalance]); the voice tracks play as recorded.
  bool get levelled => this != voice && this != narration;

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

  /// The sound a clip on this track plays when its sound column holds
  /// [hash], the one parser of that column: on the pick the library's,
  /// pinned by [hash] ([PinnedSound]) or left to the library where it is
  /// null ([AutoSound]); on any other track the sound of [talk], the
  /// talk's sounds, by [hash]. [clip] names the clip in a refusal.
  ///
  /// Throws a [FormatException] when a clip off the pick names no sound
  /// of [talk].
  ClipSound soundOf(
    String? hash,
    Map<String, StudioSound> talk, {
    String clip = "",
  }) {
    if (this == pick) {
      return hash == null ? const AutoSound() : PinnedSound(hash);
    }
    final named = clip.isEmpty ? "A $name clip" : "The $name clip $clip";
    if (hash == null) {
      throw FormatException(
        "$named plays no sound; only a pick leaves its sound to the library",
      );
    }
    return TalkSound(
      talk[hash] ??
          (throw FormatException(
            "$named plays the sound $hash, which the talk does not hold",
          )),
    );
  }

  /// The sound [text] names for a clip on this track, as people write it:
  /// a sound of [talk], the talk's sounds, by its hash or name
  /// ([StudioSounds.named]).
  ///
  /// Throws a [FormatException] on the pick, whose sound only a pin sets
  /// ([StudioLayerPins.pinning]), and for a sound [talk] does not have.
  ClipSound soundNamed(String text, Map<String, StudioSound> talk) {
    if (this == pick) {
      throw const FormatException(
        "A pick's sound is set only by a pin: pin it with presentor studio "
        "pin <talk> <key> <sound>, or leave it to the library with "
        "presentor studio unpin <talk> <key>",
      );
    }
    return TalkSound(talk.named(text));
  }

  /// What a clip on this track plays with, as people read it, such as
  /// `stage or beat`.
  String get keysWord => [for (final kind in kinds) kind.name].join(" or ");
}

/// How long a clip lasts beside the beat it plays with ([StudioClip.fit]).
enum ClipFit {
  /// As long as what it plays of its sound, also past its beat.
  whole,

  /// Until its beat ends at the latest, cut off there with a short fade.
  cut,

  /// Exactly until its beat ends, or for a length of its own
  /// ([StudioClip.length]): played slower or faster at its own pitch.
  stretch;

  /// The fit called [name].
  ///
  /// Throws a [FormatException] naming the fits otherwise.
  static ClipFit parse(String name) =>
      values.where((fit) => fit.name == name).firstOrNull ??
      (throw FormatException(
        '"$name" is no fit; the fits are '
        "${values.map((fit) => fit.name).join(", ")}",
      ));
}

const _equality = MapEquality<Object, Object?>();

/// A [sound] that plays when the deck reaches a key: a stage, a beat or a
/// mark, every round of a loop for a key without its rounds
/// ([ScriptKey.covers]).
///
/// The clip starts [offset] after its key starts, which may be before it,
/// at [gain], and plays its sound from [fromIn] to [toIn]: where it cuts
/// the sound ([cutIn], [cutOut]), or else where its [track] plays a sound
/// ([ClipTrack.trimmed]). A row of the studio file's clips table
/// ([ClipField]), by its [id].
@immutable
class StudioClip {
  /// Creates the clip [id] on [track] of [sound], tied to [key].
  ///
  /// A clip on a track with one clip per key ([ClipTrack.onePerKey]), the
  /// voice and the pick, has its [key] as its id, and [id] is left out.
  /// Any other needs an [id] of one word without `/`, so it is never the
  /// id of a voice.
  ///
  /// Throws a [FormatException] when [key] is no key its track plays with
  /// ([ClipTrack.kinds]: only a sound, a pick or music may take a mark),
  /// [sound] is not of its track (a pick's is pinned or auto, any other's
  /// a talk's sound), the id is wrong, [gain] is no finite number, a fade is
  /// negative, [cutOut] lies past the end of the sound, or the clip keeps nothing of its
  /// sound.
  StudioClip({
    required ClipTrack track,
    required String key,
    required ClipSound sound,
    String? id,
    Duration offset = Duration.zero,
    double gain = 0,
    Duration? cutIn,
    Duration? cutOut,
    Duration fadeIn = Duration.zero,
    Duration fadeOut = Duration.zero,
    ClipFit? fit,
    Duration? length,
    bool loop = false,
    String? until,
    Duration? handover,
    bool muted = false,
  }) : this.of({
         ClipField.id: id,
         ClipField.key: key,
         ClipField.track: track.name,
         ClipField.offset: offset,
         ClipField.gain: gain,
         ClipField.cutIn: cutIn,
         ClipField.cutOut: cutOut,
         ClipField.fadeIn: fadeIn,
         ClipField.fadeOut: fadeOut,
         ClipField.fit: fit?.name,
         ClipField.length: length,
         ClipField.loop: loop,
         ClipField.until: until,
         ClipField.handover: handover,
         ClipField.muted: muted,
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
    final picks = track == ClipTrack.pick;
    if (picks == (sound is TalkSound)) {
      throw FormatException(
        picks
            ? "The pick ${values[ClipField.id] ?? key} plays a sound of the "
                  "library, pinned or auto, not one of its talk"
            : "The ${track.name} clip ${values[ClipField.id] ?? key} needs a "
                  "sound of its talk; only a pick plays the library's",
      );
    }
    final audioAnchor =
        !track.onePerKey && (key == fixed || (parentId?.isNotEmpty ?? false));
    if (!audioAnchor &&
        (!ScriptKey.isKey(key) ||
            (ScriptKey.isMark(key) &&
                !track.kinds.contains(StudioKind.mark)))) {
      throw FormatException(
        '"$key" is no key a ${track.name} clip can be tied to: a '
        "${track.keysWord}, such as Launch/liftoff/climb"
        "${track.kinds.contains(StudioKind.mark) ? " or Launch/liftoff/climb@arrive" : ""}",
      );
    }
    if (this.values[ClipField.sound] != sound.hash) {
      throw FormatException(
        "The clip ${values[ClipField.id]} plays "
        "${this.values[ClipField.sound]}, not the sound "
        "${sound.hash ?? StudioTable.auto}",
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
    if (fadeIn.isNegative || fadeOut.isNegative) {
      throw FormatException("The clip $id fades for less than no time");
    }
    if (values[ClipField.fit] case final String fit) ClipFit.parse(fit);
    if (length case final length? when length <= Duration.zero) {
      throw FormatException("The clip $id is stretched to no time at all");
    }
    if (!track.playsOn && (loop || until != null)) {
      throw FormatException(
        "The clip $id is no music: only music loops or plays until a key",
      );
    }
    if (until case final until? when !ScriptKey.isKey(until)) {
      throw FormatException(
        '"$until" is no key to stop at, such as Launch/liftoff',
      );
    }
    if (sound case TalkSound(:final sound)) {
      if (cutProblemIn(sound) case final problem?) {
        throw FormatException(problem);
      }
      return;
    }
    if (cutIn case final cutIn? when cutOut != null && cutIn >= cutOut!) {
      throw FormatException(
        "The clip $id keeps nothing of its sound: it plays from "
        "${cutIn.inMilliseconds}ms to ${cutOut!.inMilliseconds}ms",
      );
    }
  }

  /// The clip a row of the clips table holds, by column, with its sound
  /// from [sounds], the talk's by hash; a pick's sound is the library's,
  /// named by its hash ([PinnedSound]) or `auto` ([AutoSound]).
  ///
  /// Throws a [FormatException] when the row is no clip, such as one whose
  /// talk sound is not there or whose cut lies past its sound's end.
  factory StudioClip.ofRow(
    Map<String, Object?> row,
    Map<String, StudioSound> sounds,
  ) {
    final values = StudioTable.clips.valuesOf(row);
    return StudioClip.of(
      values,
      ClipTrack.parse("${values[ClipField.track]}").soundOf(
        values[ClipField.sound] as String?,
        sounds,
        clip: "${values[ClipField.id] ?? values[ClipField.key]}",
      ),
    );
  }

  static final _badId = RegExp(r"[\s/]");

  /// Every value of the clip, by its field, as a deck plays it.
  final Map<ClipField, Object?> values;

  /// The track it plays on.
  final ClipTrack track;

  /// The sound it plays: its talk's, or for a pick the library's, pinned
  /// or picked per cue.
  final ClipSound sound;

  /// The id of the clip in its talk, such as `tick`, or for a voice or a
  /// pick its key.
  String get id => switch (values[ClipField.id]) {
    final String id when !track.onePerKey => id,
    _ => key,
  };

  /// The key of the stage, beat or mark it plays with, such as
  /// `Launch/liftoff`.
  String get key => values[ClipField.key]! as String;

  /// An absolute offset on the talk clock. Script keys never start with a slash.
  static const fixed = "/time";

  /// A position relative to the start of the named audio clip.
  static String attachedTo(String id) => "/clip/$id";

  /// The parent clip, if this sound follows audio.
  String? get parentId => key.startsWith("/clip/") ? key.substring(6) : null;

  /// Resolves an attachment to its root. Invalid links in merged files stay silent.
  StudioClip? rootIn(Map<String, StudioClip> clips) {
    var current = this;
    final path = {id};
    while (current.parentId != null) {
      final parent = current.parentId!;
      final next = clips[parent];
      if (!path.add(parent) || next == null || next.track == ClipTrack.pick) {
        return null;
      }
      current = next;
    }
    return current;
  }

  /// Refuses new broken links before a write.
  void checkAttachment(Map<String, StudioClip> clips) {
    if (rootIn(clips) == null) {
      throw FormatException(
        "Cannot attach $id to $parentId. Choose an existing audio clip outside this chain.",
      );
    }
  }

  /// When it starts from the start of its key; negative to start before
  /// it, such as to land an impact on its frame.
  Duration get offset => values[ClipField.offset]! as Duration;

  /// Its gain in decibels, over the level it plays at by itself
  /// ([SoundBalance]): 0 leaves a sound or music at that level, and plays a
  /// voice as recorded.
  double get gain => values[ClipField.gain]! as double;

  /// Where in its sound it starts, in place of where its track starts a
  /// sound; null to leave that to the track.
  Duration? get cutIn => values[ClipField.cutIn] as Duration?;

  /// Where in its sound it stops, in place of where its track stops a
  /// sound; null to leave that to the track.
  Duration? get cutOut => values[ClipField.cutOut] as Duration?;

  /// How long it takes from silence to its own volume, from its start on.
  Duration get fadeIn => values[ClipField.fadeIn]! as Duration;

  /// How long it takes from its own volume to silence, up to its end.
  Duration get fadeOut => values[ClipField.fadeOut]! as Duration;

  /// How it fits its beat, or null to leave that to the kind it is a pick of
  /// ([SoundKind.ending]): the presenter's choice wins over the kind, and so
  /// does a [cutOut], which says where it stops.
  ClipFit? get fit => switch (values[ClipField.fit]) {
    final String fit => ClipFit.parse(fit),
    _ => null,
  };

  /// How long it lasts when it is stretched ([ClipFit.stretch]), or null to
  /// last until its beat ends.
  Duration? get length => values[ClipField.length] as Duration?;

  /// Whether a piece of music starts over each time it reached its end,
  /// until something stops it. Off by default.
  bool get loop => values[ClipField.loop]! as bool;

  /// The key whose start stops a piece of music, or null to let it play
  /// until it ends or the next piece starts.
  String? get until => values[ClipField.until] as String?;

  /// Where its [until] stops it, for a piece that plays with [key] and
  /// started at [start]: the first of [starts], which gives when each key of
  /// the play starts, in the order the play comes to them, that [until]
  /// names, in any round of a loop it names without one. One that starts at
  /// the same moment stops it when the play comes to it after [key]. Null
  /// when nothing stops it.
  MapEntry<String, Duration>? stopAfter(
    Duration start,
    Map<String, Duration> starts, {
    required String key,
  }) {
    final until = this.until;
    if (until == null) return null;
    MapEntry<String, Duration>? first;
    var isPast = false;
    for (final cue in starts.entries) {
      final comesAfter = cue.value > start || isPast && cue.value == start;
      if (cue.key == key) isPast = true;
      if (!comesAfter || !ScriptKey.covers(until, cue.key)) continue;
      if (first == null || cue.value < first.value) first = cue;
    }
    return first;
  }

  /// How long a piece of music takes to fade out where the next piece takes
  /// over or its [until] stops it.
  Duration get handover => values[ClipField.handover]! as Duration;

  /// Whether it is muted: it is kept, and plays nothing.
  bool get muted => values[ClipField.muted]! as bool;

  /// Where in [played] it starts playing: [cutIn], or where [played]
  /// starts sounding on a trimmed track, or its start; never past its end.
  Duration fromIn(StudioSound played) {
    final from = cutIn ?? (track.trimmed ? played.start : Duration.zero);
    return from > played.length ? played.length : from;
  }

  /// Where in [played] it stops playing: [cutOut], or where [played] stops
  /// sounding on a trimmed track, or its end; never past its end.
  Duration toIn(StudioSound played) {
    final to = cutOut ?? (track.trimmed ? played.end : played.length);
    return to > played.length ? played.length : to;
  }

  /// What is wrong with its cut of [played], or null when it keeps some of
  /// it: a cut out past its end, or a cut that keeps nothing of it. A
  /// clip's own sound is checked as it is made; a pick's is the library's,
  /// checked where the library is known ([StudioLayerPins.checkPickCut],
  /// [StudioLayerPins.pinning]).
  String? cutProblemIn(StudioSound played) {
    if (cutOut case final out? when out > played.length) {
      return "The clip $id cuts its sound ${played.name} at "
          "${out.inMilliseconds}ms, past its end at "
          "${played.length.inMilliseconds}ms";
    }
    final (from, to) = (fromIn(played), toIn(played));
    if (!from.isNegative && from < to) return null;
    return "The clip $id keeps nothing of its sound ${played.name}: it plays "
        "from ${(cutIn ?? from).inMilliseconds}ms to ${to.inMilliseconds}ms";
  }

  /// How long before its moment it starts to land on it as a pick of a kind
  /// that lands [landing], playing [played]: from where it starts playing to
  /// where [played] hits ([StudioSound.hit]). Nothing for a kind that lands
  /// by its start, a sound whose hit is not known and a cut that leaves the
  /// hit out.
  Duration leadIn(StudioSound played, SoundLanding landing) {
    final hit = played.hit;
    if (landing == SoundLanding.start || hit == null || hit >= toIn(played)) {
      return Duration.zero;
    }
    final lead = hit - fromIn(played);
    return lead.isNegative ? Duration.zero : lead;
  }

  /// When it ends from the start of its key, playing [played].
  Duration endIn(StudioSound played) => offset + toIn(played) - fromIn(played);

  /// The row of the clips table that holds it, by column.
  Map<String, Object?> toRow() =>
      StudioTable.clips.rowOf({...values, ClipField.id: id});

  /// This clip with [changes] in place of its own values, and [sound] in
  /// place of its sound. A clip that comes to a track with one clip per key
  /// takes its key as its id; one that leaves such a track takes the id
  /// [changes] give, or else one made of its key's last name
  /// ([clipIdFor]).
  ///
  /// Throws a [FormatException] when the clip it makes is no clip.
  StudioClip withValues(Map<ClipField, Object?> changes, {ClipSound? sound}) {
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
      next[ClipField.id] = clipIdFor(switch (played) {
        TalkSound(:final sound) => sound.name,
        _ => key.split("/").last,
      });
    }
    return StudioClip.of(next, played);
  }

  /// Whether it changes nothing of what its track would play without it:
  /// a pick with no pin, nudge, gain, cut, fade, fit or mute.
  bool get isPlain =>
      sound is AutoSound &&
      offset == Duration.zero &&
      gain == 0 &&
      cutIn == null &&
      cutOut == null &&
      fadeIn == Duration.zero &&
      fadeOut == Duration.zero &&
      fit == null &&
      length == null &&
      !muted;

  /// This clip with [field] read from [text], as people write it ([show]);
  /// a sound is one of [sounds], the talk's, by its hash or name
  /// ([ClipTrack.soundNamed]): a pick's sound only a pin sets.
  ///
  /// Throws a [FormatException] saying how to write it when [text] does not
  /// read as a value of [field], or the clip it makes is no clip.
  StudioClip withText(
    ClipField field,
    String text, {
    required Map<String, StudioSound> sounds,
  }) => switch (field) {
    ClipField.sound => withValues(
      const {},
      sound: track.soundNamed(text, sounds),
    ),
    _ => withValues({field: StudioTable.clips.parse(field, text)}),
  };

  /// The value of [field] as people write it: what [withText] reads.
  String show(ClipField field) => StudioTable.clips.show(field, toRow())!;

  /// This clip with the values given in place of its own ([withValues]).
  StudioClip copyWith({
    String? id,
    ClipTrack? track,
    String? key,
    ClipSound? sound,
    Duration? offset,
    double? gain,
    Duration? Function()? cutIn,
    Duration? Function()? cutOut,
    Duration? fadeIn,
    Duration? fadeOut,
    ClipFit? Function()? fit,
    Duration? Function()? length,
    bool? loop,
    String? Function()? until,
    Duration? handover,
    bool? muted,
  }) => withValues({
    ClipField.id: ?id,
    ClipField.track: ?track?.name,
    ClipField.key: ?key,
    ClipField.offset: ?offset,
    ClipField.gain: ?gain,
    if (cutIn != null) ClipField.cutIn: cutIn(),
    if (cutOut != null) ClipField.cutOut: cutOut(),
    ClipField.fadeIn: ?fadeIn,
    ClipField.fadeOut: ?fadeOut,
    if (fit != null) ClipField.fit: fit()?.name,
    if (length != null) ClipField.length: length(),
    ClipField.loop: ?loop,
    if (until != null) ClipField.until: until(),
    ClipField.handover: ?handover,
    ClipField.muted: ?muted,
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
      "StudioClip($id ${track.name} ${switch (sound) {
        TalkSound(:final sound) => sound.name,
        PinnedSound(:final hash) => "pinned ${hash.substring(0, 12)}",
        AutoSound() => "auto",
      }} on $key, offset ${offset.inMilliseconds}ms, ${gain}dB"
      "${muted ? ", muted" : ""})";
}

/// Where [clips] play for [cues], the stages, beats and marks a play
/// started and when, with the clips the play's code declares, [kinds]: the
/// sound kind each hit plays, by the key of its cue ([SoundHit.keyIn]).
/// In the order they start: the one placement of clips, for the timeline
/// and a film.
///
/// A clip plays only with a cue of a kind its track plays with
/// ([ClipTrack.kinds]), so a voice plays only with its stage, and for
/// every cue its key covers ([ScriptKey.covers]), so a key without its
/// rounds plays every round of its loop. A clip that plays on
/// ([ClipTrack.playsOn]), music, plays only for the first cue its key
/// covers, and plays on until it ends, the next clip of its track starts or
/// the key it stops at starts ([PlacedClip.until]). Of two that start at one
/// moment, such as those of two stages that take no time, the one the play
/// comes to last is heard. One that loops
/// ([StudioClip.loop]) goes on until then, or until the play ends after
/// [length]. A muted clip plays nothing.
///
/// A clip that plays with a beat, or with a mark of one, knows when that
/// beat ends ([PlacedClip.beatEnd]) from the cue of its end, and is cut or
/// stretched to it as it is to fit ([PlacedClip.fit]).
///
/// Each of [kinds] plays a pick ([ClipTrack.pick]) with its cue, which the
/// pick row of its key changes, the one whose key is the cue's own over
/// one that covers every round; a pick row no code declares plays nothing.
/// Its sound is the row's pin, from [library], or else one of the kind's
/// group ([SoundLibrary.pick]): seeded by the cue's key, so the studio and
/// a film agree, and never the sound the kind last played (a muted pick
/// plays none). A kind played again within [SoundLibrary.closeRepeat]
/// shifts its pitch by up to [SoundLibrary.mostCents]. A kind with no
/// sounds, and a pin the library does not hold, play nothing.
/// [includeMuted] keeps muted talk clips editable without letting them take
/// over from audible music.
///
/// A pick lands on its cue as its kind says ([SoundKind.landing]): a hit
/// starts before the cue, so its loudest moment falls on it, also when that
/// is before the talk starts. A clip of any other track starts where its
/// row puts it.
///
/// Every clip plays at the level its sound needs against the voice of
/// [clips] ([SoundBalance]), a pick with its kind's importance on top, so
/// [clips] are all those of the talk.
List<PlacedClip> placeClips(
  Iterable<StudioCue> cues,
  Iterable<StudioClip> clips, {
  Map<String, SoundKind> kinds = const {},
  SoundLibrary library = SoundLibrary.none,
  bool includeMuted = false,
  Duration? length,
}) {
  final balance = SoundBalance.of(clips);
  double levelOf(StudioClip clip, StudioSound sound) => balance.levelOf(
    sound,
    clip.track,
    plays: clip.toIn(sound) - clip.fromIn(sound),
  );
  final children = <String, List<StudioClip>>{};
  for (final clip in clips) {
    if (clip.parentId case final parent?) (children[parent] ??= []).add(clip);
  }
  final playing = [
    for (final clip in clips)
      if (clip.sound case TalkSound(
        :final sound,
      ) when clip.parentId == null && clip.key != StudioClip.fixed)
        (clip: clip, sound: sound),
  ];
  final ordered = [...cues];
  mergeSort(ordered, compare: (a, b) => a.at.compareTo(b.at));
  final starts = {for (final cue in ordered) cue.key: cue.at};
  final ends = {
    for (final cue in ordered)
      if (cue.kind == StudioKind.mark) cue.key: cue.at,
  };
  Duration? endOf(StudioCue cue) {
    if (cue.kind == StudioKind.stage) return null;
    final beat = cue.kind == StudioKind.beat
        ? cue.key
        : cue.key.substring(0, cue.key.lastIndexOf("@"));
    final end = ends[ScriptKey.end(beat)];
    return end != null && end > cue.at ? end : null;
  }

  final last = <String, ({String hash, Duration at})>{};
  final all = <PlacedClip>[];
  final roots = <PlacedClip>[
    for (final clip in clips)
      if (clip.key == StudioClip.fixed)
        if (clip.sound case TalkSound(:final sound))
          PlacedClip(
            clip,
            sound,
            clip.key,
            Duration.zero,
            level: levelOf(clip, sound),
            playEnd: length,
          ),
  ];
  for (final cue in ordered) {
    for (final (:clip, :sound) in playing) {
      if (!clip.track.kinds.contains(cue.kind)) continue;
      if (!ScriptKey.covers(clip.key, cue.key)) continue;
      roots.add(
        PlacedClip(
          clip,
          sound,
          cue.key,
          cue.at,
          level: levelOf(clip, sound),
          beatEnd: endOf(cue),
          playEnd: length,
        ),
      );
    }
    final kind = kinds[cue.key];
    if (kind == null) continue;
    final row = clips.pickRowOf(cue.key);
    if (row?.muted ?? false) continue;
    final before = last[kind.name];
    final sound = switch (row?.sound) {
      PinnedSound(:final hash) => library.sounds[hash],
      _ => library.pick(
        kind.name,
        cue.key,
        after: before?.hash,
        room: switch (endOf(cue)) {
          final end? when kind.ending == SoundEnding.beat => end - cue.at,
          _ => null,
        },
      ),
    };
    if (sound == null) continue;
    last[kind.name] = (hash: sound.hash, at: cue.at);
    final clip =
        row ??
        StudioClip(
          track: ClipTrack.pick,
          key: cue.key,
          sound: const AutoSound(),
        );
    all.add(
      PlacedClip(
        clip,
        sound,
        cue.key,
        cue.at,
        kind: kind,
        level: balance.levelOf(
          sound,
          ClipTrack.pick,
          plays: clip.toIn(sound) - clip.fromIn(sound),
          importance: kind.importance,
        ),
        cents: before != null && cue.at - before.at <= SoundLibrary.closeRepeat
            ? SoundLibrary.centsFor(cue.key)
            : 0,
        beatEnd: endOf(cue),
      ),
    );
  }
  final once = <String>{};
  for (var index = 0; index < roots.length; index++) {
    final parent = roots[index];
    if (parent.clip.track.playsOn && !once.add(parent.clip.id)) continue;
    if (includeMuted || !parent.clip.muted) all.add(parent);
    for (final child in children[parent.clip.id] ?? const <StudioClip>[]) {
      final sound = (child.sound as TalkSound).sound;
      roots.add(
        PlacedClip(
          child,
          sound,
          parent.key,
          parent.start,
          rootAt: parent.rootAt,
          level: levelOf(child, sound),
          playEnd: length,
        ),
      );
    }
  }
  final order = {for (final (index, key) in starts.keys.indexed) key: index};
  int orderOf(PlacedClip placed) => order[placed.key] ?? -1;
  mergeSort(
    all,
    compare: (a, b) => switch (a.start.compareTo(b.start)) {
      0 => orderOf(a).compareTo(orderOf(b)),
      final sooner => sooner,
    },
  );
  Duration? stopOf(PlacedClip placed, int index) {
    final next = all
        .skip(index + 1)
        .where(
          (next) =>
              !next.clip.muted &&
              next.clip.track == placed.clip.track &&
              (next.start > placed.start || orderOf(next) > orderOf(placed)),
        )
        .firstOrNull
        ?.start;
    final stop = placed.clip
        .stopAfter(placed.start, starts, key: placed.key)
        ?.value;
    if (stop == null || next == null) return stop ?? next;
    return stop < next ? stop : next;
  }

  return balance.shared([
    for (final (index, clip) in all.indexed)
      if (!clip.clip.track.playsOn)
        clip
      else
        switch (stopOf(clip, index)) {
          final stop? => clip.handedOver(stop),
          null => clip,
        },
  ]);
}

/// Finding the row of the pick track that changes a cue's pick.
extension PickRows on Iterable<StudioClip> {
  /// The row of the pick track that changes the pick of the cue of [key]:
  /// the row of [key] itself, or else one whose key covers it
  /// ([ScriptKey.covers]), such as the row of a key without its rounds for
  /// every round of a loop. The one lookup of [placeClips] and a pin
  /// ([StudioLayerPins.pinning]); null when no row changes it.
  StudioClip? pickRowOf(String key) =>
      where(
        (clip) => clip.track == ClipTrack.pick && clip.key == key,
      ).firstOrNull ??
      coveringPickRowOf(key);

  /// The row of the pick track whose key covers [key] without being it:
  /// what changes the pick of the cue of [key] once a row of [key] itself
  /// is gone.
  StudioClip? coveringPickRowOf(String key) => where(
    (clip) =>
        clip.track == ClipTrack.pick &&
        clip.key != key &&
        ScriptKey.covers(clip.key, key),
  ).firstOrNull;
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
