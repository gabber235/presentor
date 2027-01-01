import "dart:math";

import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";

/// A sound a [SoundBed] plays, by name.
@immutable
class SoundTrack {
  /// Plays the sound called [name], or whose hash is [name]: one of the talk
  /// or else one of the folder's sound library. It plays [gain] decibels over
  /// the level its measured loudness gives it, from [from] to [to].
  ///
  /// With a [level] it plays at that share of its volume, from 0 to 1, for as
  /// long as its bed plays, and follows the signal as it changes.
  /// On [SoundLane.voice] it keeps the mastered recording level.
  const SoundTrack(
    this.name, {
    this.gain = 0,
    this.from = Duration.zero,
    this.to,
    this.level,
    this.pitchSpread = 0,
    this.alternatives = const [],
  }) : assert(
         pitchSpread >= 0 && pitchSpread <= 1200,
         "pitchSpread must be between 0 and 1200 cents",
       );

  /// For script cues, the maximum pitch change in cents, up to one octave.
  /// Zero keeps the recording at its own pitch. Beds are unaffected.
  final int pitchSpread;

  /// Other recordings to rotate through on successive script cues, with
  /// the same trim, level and gain. Beds always play [name].
  final List<String> alternatives;

  /// Whether this cue requests a different sound on successive hits.
  bool get varies =>
      pitchSpread > 0 || alternatives.any((take) => take != name);

  /// The name or the hash of the sound.
  final String name;

  /// How much louder it plays, in decibels.
  final double gain;

  /// Where in the sound it starts.
  final Duration from;

  /// Where in the sound it stops, or null for its end.
  final Duration? to;

  /// How much of it is heard, or null for all of it.
  final Signal<double>? level;

  /// The share of its volume [read] gives it.
  double levelIn(double Function(Signal<double> signal) read) {
    final level = this.level;
    if (level == null) return 1;
    final value = read(level);
    return value.isFinite ? value.clamp(0, 1).toDouble() : 0;
  }

  @override
  bool operator ==(Object other) =>
      other is SoundTrack &&
      other.name == name &&
      other.gain == gain &&
      other.from == from &&
      other.to == to &&
      other.level == level &&
      other.pitchSpread == pitchSpread &&
      listEquals(other.alternatives, alternatives);

  @override
  int get hashCode => Object.hash(
    name,
    gain,
    from,
    to,
    level,
    pitchSpread,
    Object.hashAll(alternatives),
  );

  @override
  String toString() => "SoundTrack($name)";
}

enum _BedKind { once, loop, playlist, shuffle, stems }

/// What a [SoundLane] plays for as long as it holds it: a fire, a list of
/// songs, the stems of one piece.
///
/// It is a value, so two that say the same are the same bed: giving a lane
/// the bed it holds already changes nothing, and coming back to a bed goes on
/// with it as [returns] says.
///
/// ```dart
/// SoundLane.ambience.set(SoundBed.loop(const SoundTrack("fire")));
/// SoundLane.music.set(
///   SoundBed.stems([
///     const SoundTrack("calm"),
///     SoundTrack("tense", level: intensity),
///   ]),
/// );
/// ```
@immutable
class SoundBed {
  /// Plays [track] once. It starts over when its lane comes back to it.
  /// With [syncTo], live playback joins the given position instead.
  SoundBed.once(
    SoundTrack track, {
    Duration? fade,
    BedReturn? returns,
    Duration Function(Signals)? syncTo,
    bool secret = false,
    double? underVoice,
  }) : this._(
         _BedKind.once,
         [track],
         syncTo: syncTo,
         secret: secret,
         underVoice: underVoice,
         fade: fade,
         returns: returns ?? BedReturn.restarts,
       );

  /// Plays [track] again and again. With an [overlap] each round fades into
  /// the next, for a recording whose end does not run into its start.
  SoundBed.loop(
    SoundTrack track, {
    Duration overlap = Duration.zero,
    Duration? fade,
    BedReturn returns = BedReturn.playsOn,
  }) : this._(
         _BedKind.loop,
         [track],
         overlap: overlap,
         fade: fade,
         returns: returns,
       );

  /// Plays [tracks] one after the other, each fading into the next over
  /// [overlap], and starts again after the last.
  SoundBed.playlist(
    List<SoundTrack> tracks, {
    Duration overlap = Duration.zero,
    Duration? fade,
    BedReturn returns = BedReturn.playsOn,
  }) : this._(
         _BedKind.playlist,
         tracks,
         overlap: overlap,
         fade: fade,
         returns: returns,
       );

  /// Plays [tracks] in an order [seed] decides: all of them before any comes
  /// again and never one twice in a row ([BedProgram.shuffle]).
  SoundBed.shuffle(
    List<SoundTrack> tracks, {
    int seed = 0,
    Duration overlap = Duration.zero,
    Duration? fade,
    BedReturn returns = BedReturn.playsOn,
  }) : this._(
         _BedKind.shuffle,
         tracks,
         seed: seed,
         overlap: overlap,
         fade: fade,
         returns: returns,
       );

  /// Plays [tracks] together from one sample on, again and again: the layers
  /// of one piece, each as loud as its [SoundTrack.level]. A layer whose file
  /// is missing leaves its level to the first that is there.
  SoundBed.stems(
    List<SoundTrack> tracks, {
    Duration overlap = Duration.zero,
    Duration? fade,
    BedReturn returns = BedReturn.playsOn,
  }) : this._(
         _BedKind.stems,
         tracks,
         overlap: overlap,
         fade: fade,
         returns: returns,
       );

  SoundBed._(
    this._kind,
    List<SoundTrack> tracks, {
    required this.returns,
    Duration? fade,
    this.overlap = Duration.zero,
    this.seed = 0,
    this.syncTo,
    this.secret = false,
    this.underVoice,
  }) : tracks = List.unmodifiable(tracks),
       fade = fade ?? 1.seconds;

  final _BedKind _kind;

  /// Whether this recording remains silent until the host reveals secrets.
  final bool secret;

  /// An authored speech balance, replacing the lane's usual ducking.
  final double? underVoice;

  /// Where to join a single recording when it becomes audible in a live
  /// show, relative to the start of the trimmed track.
  final Duration Function(Signals)? syncTo;

  /// What it plays.
  final List<SoundTrack> tracks;

  /// What decides the order of a shuffle.
  final int seed;

  /// How long one round fades into the next.
  final Duration overlap;

  /// How long it takes over from what the lane played before, and to go when
  /// the lane falls silent.
  final Duration fade;

  /// Where it goes on when its lane comes back to it.
  final BedReturn returns;

  BedProgram _program(List<BedSource> sources) => switch (_kind) {
    _BedKind.once => BedProgram.once(sources.first),
    _BedKind.loop => BedProgram.loop(sources.first, overlap: overlap),
    _BedKind.playlist => BedProgram.playlist(sources, overlap: overlap),
    _BedKind.shuffle => BedProgram.shuffle(
      sources,
      seed: seed,
      overlap: overlap,
    ),
    _BedKind.stems => BedProgram.together(sources, overlap: overlap),
  };

  @override
  bool operator ==(Object other) =>
      other is SoundBed &&
      other._kind == _kind &&
      listEquals(other.tracks, tracks) &&
      other.seed == seed &&
      other.overlap == overlap &&
      other.fade == fade &&
      other.syncTo == syncTo &&
      other.secret == secret &&
      other.underVoice == underVoice &&
      other.returns == returns;

  @override
  int get hashCode => Object.hash(
    _kind,
    Object.hashAll(tracks),
    seed,
    overlap,
    fade,
    returns,
    syncTo,
    secret,
    underVoice,
  );

  @override
  String toString() =>
      "SoundBed.${_kind.name}(${tracks.map((track) => track.name).join(", ")})";
}

/// The signal that says what one lane of a talk's sound plays, or null for
/// nothing. Lanes play at the same time, so a fire on [ambience] burns on
/// under whatever [music] plays.
///
/// It is a signal like any other: a script sets it, another signal can derive
/// it, and going back or jumping gives it the value it has there, so the sound
/// follows the talk by itself.
class SoundLane extends Signal<SoundBed?> {
  /// A lane called [name], heard while the presenter hears [part], that goes
  /// down to [underVoice] of its volume while a recorded voice speaks.
  ///
  /// The launcher plays [music], [ambience] and [voice]; an app with lanes of its own
  /// names them to what plays them.
  factory SoundLane(
    String name, {
    LiveSoundPart part = LiveSoundPart.music,
    double underVoice = 1,
  }) => SoundLane._(
    () => ConstantSignalData<SoundBed?>(null, debugLabel: name),
    name: name,
    part: part,
    underVoice: underVoice,
  );

  const SoundLane._(
    super.dataFactory, {
    required this.name,
    required this.part,
    required this.underVoice,
  }) : super.internal(debugLabel: name);

  /// The music of the talk, which makes room for a recorded voice. While it
  /// holds a bed, that plays instead of the music clips of the studio.
  static final music = SoundLane("music", underVoice: .25);

  /// The sound of the place, such as a fire or rain, which no voice or music
  /// turns down. It is heard with the effects.
  static final ambience = SoundLane("ambience", part: LiveSoundPart.effects);

  /// A recorded voice, controlled with the presenter's voice mixer.
  static final voice = SoundLane("voice", part: LiveSoundPart.voice);

  /// The lanes a talk has without naming any.
  static final all = List<SoundLane>.unmodifiable([music, ambience, voice]);

  /// What the lane is called.
  final String name;

  /// The switch of the presenter that turns it on and off.
  final LiveSoundPart part;

  /// The share of its volume it keeps while a recorded voice speaks.
  final double underVoice;
}

/// A [SoundBed] with its tracks found: what a [BedLane] plays for it.
class FoundBed {
  FoundBed._(this.bed, this.selection, this.tracks, this.missing);

  /// What was asked for.
  final SoundBed bed;

  /// What plays, or null when none of its tracks can.
  final BedSelection? selection;

  /// The track of each source of the program, in its order.
  final List<SoundTrack> tracks;

  /// The tracks that cannot play: no sound is called so, more than one is, or
  /// its file is not there.
  final List<SoundTrack> missing;

  /// The level of each source as the signals are now.
  List<double> levelsIn(double Function(Signal<double> signal) read) {
    final levels = [for (final track in tracks) track.levelIn(read)];
    if (bed._kind != _BedKind.stems || levels.isEmpty) return levels;
    for (final track in missing) {
      levels[0] = max(levels[0], track.levelIn(read));
    }
    return levels;
  }
}

/// Finds the sounds beds name in a talk and its folder's library.
class SoundBook {
  /// Finds them in [layer], with the library it holds
  /// ([StudioLayer.withLibrary]).
  SoundBook(this.layer);

  /// The talk's studio layer.
  final StudioLayer layer;

  late final _balance = SoundBalance.of(layer.clips);

  /// What [track] plays, or null when no one sound is called so. A sound of
  /// the talk goes before one of the library.
  /// The owning lane's [part] chooses its balance. Voice keeps the recording level.
  BedSource? sourceOf(
    SoundTrack track, {
    LiveSoundPart part = LiveSoundPart.music,
  }) {
    for (final (sounds, inLibrary) in [
      (layer.sounds, false),
      (layer.library.sounds, true),
    ]) {
      final called = switch (sounds[track.name]) {
        final sound? => [sound],
        null => [
          for (final sound in sounds.values)
            if (sound.name == track.name) sound,
        ],
      };
      if (called.isEmpty) continue;
      if (called.length > 1) return null;
      final sound = called.single;
      try {
        return BedSource(
          sound,
          inLibrary: inLibrary,
          gain:
              track.gain +
              (part == LiveSoundPart.voice
                  ? 0
                  : _balance.levelOf(sound, ClipTrack.music)),
          from: track.from,
          to: track.to,
        );
      } on FormatException {
        return null;
      }
    }
    return null;
  }

  /// All playable versions of a script cue in performance order. The
  /// launcher prepares these same files that a standalone app bundles.
  List<PlacedClip> effectsOf(
    SoundTrack track, {
    void Function(String)? missing,
  }) {
    final takes = <PlacedClip>[];
    for (final name in {track.name, ...track.alternatives}) {
      final source = sourceOf(
        SoundTrack(name, gain: track.gain, from: track.from, to: track.to),
      );
      if (source == null) {
        missing?.call(name);
        continue;
      }
      takes.add(source.placedAt(Duration.zero));
    }
    final spread = track.pitchSpread;
    if (takes.isEmpty || spread == 0) return takes;
    final half = spread ~/ 2;
    final pitches = {0, half, -half, spread, -spread}.toList();
    final period =
        takes.length * pitches.length ~/ takes.length.gcd(pitches.length);
    return List.generate(period, (i) {
      final take = takes[i % takes.length];
      return PlacedClip(
        take.clip,
        take.sound,
        take.key,
        take.at,
        cents: pitches[i % pitches.length],
      );
    });
  }

  /// Finds the tracks of [bed]. One that is not [playable] counts as missing,
  /// and the others play without it: an order is made of what is left, so a
  /// missing song never makes two of the same meet.
  FoundBed find(
    SoundBed bed, {
    bool Function(BedSource source) playable = _always,
    LiveSoundPart part = LiveSoundPart.music,
  }) {
    final found = <SoundTrack, BedSource>{};
    final sources = <BedSource>[];
    final tracks = <SoundTrack>[];
    final missing = <SoundTrack>[];
    for (final track in bed.tracks) {
      final source = found[track] ?? sourceOf(track, part: part);
      if (source == null || !playable(source)) {
        missing.add(track);
        continue;
      }
      found[track] = source;
      if (bed._kind == _BedKind.shuffle && sources.contains(source)) continue;
      sources.add(source);
      tracks.add(track);
    }
    return FoundBed._(
      bed,
      sources.isEmpty
          ? null
          : BedSelection(
              bed,
              bed._program(sources),
              fade: bed.fade,
              returns: bed.returns,
            ),
      tracks,
      missing,
    );
  }

  static bool _always(BedSource source) => true;
}

/// The lanes of one performance as they were played: what each was given and
/// when, on whatever clock its caller counts by. The launcher plays from it
/// live and a film mixes from it, so both make the same of a talk
/// ([BedMixing.mixFrom] of [lanes]).
class SoundDesk {
  /// A desk for the lanes [signals].
  SoundDesk(Iterable<SoundLane> signals)
    : _lanes = {for (final signal in signals) signal: BedLane(signal.name)};

  final Map<SoundLane, BedLane> _lanes;
  final _found = Map<BedSelection, FoundBed>.identity();

  /// When a lane of the talk's music held a bed, in order.
  final _holds = <({Duration start, Duration? end})>[];
  final _holding = <SoundLane>{};

  /// How long a [SoundTrack.level] takes to get where its signal goes.
  static final follows = 300.ms;

  /// How long a lane takes to make room for a voice.
  static final ducks = 120.ms;

  /// How long a lane takes to come back after a voice.
  static final recovers = 400.ms;

  /// The least a level changes before it is followed, so a signal that moves
  /// every frame does not leave a change for every frame.
  static const _least = .01;

  /// What was played on every lane.
  Iterable<BedLane> get lanes => _lanes.values;

  /// What was played on [signal].
  BedLane laneOf(SoundLane signal) => _lanes[signal]!;

  /// Plays [bed] on [signal] from [at] on, or nothing, with its levels as
  /// [read] gives them.
  void show(
    SoundLane signal,
    FoundBed? bed, {
    required Duration at,
    required double Function(Signal<double> signal) read,
    Duration? position,
  }) {
    _hold(signal, holds: bed != null, at: at);
    final selection = bed?.selection;
    final lane = laneOf(signal);
    if (selection == null) return lane.select(null, at: at);
    lane.select(
      selection,
      at: at,
      levels: bed!.levelsIn(read),
      position: position,
    );
    if (lane.current?.selection == selection) _found[selection] = bed;
    _level(lane, at, read);
  }

  void _hold(SoundLane signal, {required bool holds, required Duration at}) {
    if (signal.part != LiveSoundPart.music) return;
    final held = _holding.isNotEmpty;
    holds ? _holding.add(signal) : _holding.remove(signal);
    if (held == _holding.isNotEmpty) return;
    if (!held) {
      final goesOn = _holds.lastOrNull?.end == at;
      final start = goesOn ? _holds.removeLast().start : at;
      return _holds.add((start: start, end: null));
    }
    final (:start, end: _) = _holds.removeLast();
    if (at > start) _holds.add((start: start, end: at));
  }

  /// The [clips] as they play beside the lanes. While a lane of the talk's
  /// music holds a bed no music clip plays: one that sounds fades out over
  /// its [StudioClip.handover] as the bed comes, and once the lane is empty
  /// again the piece that belongs there starts over.
  List<PlacedClip> beside(Iterable<PlacedClip> clips) => [
    for (final placed in clips)
      if (placed.clip.track == ClipTrack.music) ..._between(placed) else placed,
  ];

  Iterable<PlacedClip> _between(PlacedClip placed) sync* {
    var free = placed.start;
    for (final (:start, :end) in _holds) {
      if (start > free) yield* _piece(placed, free, until: start);
      if (end == null) return;
      if (end > free) free = end;
    }
    yield* _piece(placed, free);
  }

  static Iterable<PlacedClip> _piece(
    PlacedClip placed,
    Duration from, {
    Duration? until,
  }) sync* {
    final starts = from == placed.start;
    final stops = placed.until;
    if (!starts) {
      if (stops != null && from >= stops) return;
      if (placed.playEnd case final end? when from >= end) return;
    }
    final piece = starts ? placed : placed.startedOverAt(from);
    final isCut = until != null && (stops == null || until < stops);
    yield isCut ? piece.handedOver(until) : piece;
  }

  /// Has every track follow its level as [read] gives it now.
  void level({
    required Duration at,
    required double Function(Signal<double> signal) read,
  }) {
    for (final lane in lanes) {
      _level(lane, at, read);
    }
  }

  void _level(
    BedLane lane,
    Duration at,
    double Function(Signal<double> signal) read,
  ) {
    final run = lane.current;
    final bed = _found[run?.selection];
    if (run == null || bed == null) return;
    for (final (index, level) in bed.levelsIn(read).indexed) {
      final small = (run.levels[index].target - level).abs() < _least;
      if (small && level != 0 && level != 1) continue;
      lane.level(index, level, at: at, over: follows);
    }
  }

  /// Makes room for a voice that starts [at], or takes it back once it is
  /// done.
  void speak({required bool speaking, required Duration at}) {
    final selectedAt = speaking ? at + ducks : at;
    for (final MapEntry(key: signal, value: lane) in _lanes.entries) {
      final selected = lane.runs
          .where(
            (run) =>
                run.start <= selectedAt &&
                (run.silentFrom == null || run.silentFrom! > selectedAt),
          )
          .lastOrNull;
      final bed = _found[selected?.selection]?.bed;
      lane.duck(
        speaking ? bed?.underVoice ?? signal.underVoice : 1,
        at: at,
        over: speaking ? ducks : recovers,
      );
    }
  }

  /// Makes room for every voice among [clips], with the first word of each
  /// already heard in the clear, for whoever knows when it comes. Call it once
  /// with all of them.
  void makeRoomFor(Iterable<PlacedClip> clips) {
    final edges = [
      for (final placed in clips)
        if (!placed.clip.track.levelled && !placed.clip.muted) ...[
          (at: placed.start - ducks, speaks: 1),
          (at: placed.end, speaks: -1),
        ],
    ]..sort((a, b) => a.at.compareTo(b.at));
    var speaking = 0;
    for (final (:at, :speaks) in edges) {
      speaking += speaks;
      speak(speaking: speaking > 0, at: at);
    }
  }
}
