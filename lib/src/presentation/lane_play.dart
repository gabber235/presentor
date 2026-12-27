import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";

/// What the lanes of a talk hold from a moment on, until the next one.
@immutable
class LaneMoment {
  /// From [at] on the lanes hold [beds], whose tracks have [levels].
  const LaneMoment(this.at, {this.beds = const {}, this.levels = const {}});

  /// When it starts.
  final Duration at;

  /// The bed of every lane that holds one.
  final Map<SoundLane, SoundBed> beds;

  /// The value of every [SoundTrack.level] of [beds].
  final Map<Signal<double>, double> levels;

  /// The value of [level], or silence for one no bed here follows.
  double levelOf(Signal<double> level) => levels[level] ?? 0;

  /// It, [by] later.
  LaneMoment movedBy(Duration by) =>
      LaneMoment(at + by, beds: beds, levels: levels);

  @override
  bool operator ==(Object other) =>
      other is LaneMoment &&
      other.at == at &&
      mapEquals(other.beds, beds) &&
      mapEquals(other.levels, levels);

  @override
  int get hashCode => Object.hash(
    at,
    Object.hashAllUnordered(beds.entries.map((e) => (e.key, e.value))),
    Object.hashAllUnordered(levels.entries.map((e) => (e.key, e.value))),
  );
}

/// Notes every [LaneMoment] of the chapters played on some signals. It hears
/// of changes rather than looking every frame, so a talk without beds costs
/// nothing.
class LaneRecorder {
  /// Notes what the lanes hold in [signals].
  LaneRecorder(this._signals) {
    for (final lane in SoundLane.all) {
      _signals.listen(lane, (_, bed) => _hold(lane, bed));
    }
  }

  final Signals _signals;
  final _beds = <SoundLane, SoundBed>{};
  final _levels = <Signal<double>, SignalSubscription<double>>{};
  List<LaneMoment> _moments = [];
  Duration Function()? _now;

  /// Starts a chapter that begins in [world], on the clock [now].
  void begin(Map<Signal, SignalData> world, Duration Function() now) {
    _now = now;
    _moments = [];
    _beds.clear();
    for (final lane in SoundLane.all) {
      if (world[lane]?.value case final SoundBed bed) _beds[lane] = bed;
    }
    _note();
  }

  /// Ends the chapter and gives its moments, the first of them its start.
  List<LaneMoment> end() {
    _now = null;
    return List.unmodifiable(_moments);
  }

  void _hold(SoundLane lane, SoundBed? bed) {
    if (_now == null) return;
    if (bed == null) {
      _beds.remove(lane);
    } else {
      _beds[lane] = bed;
    }
    _note();
  }

  void _note() {
    final now = _now;
    if (now == null) return;
    _followLevels();
    final at = now();
    if (_moments.lastOrNull?.at == at) _moments.removeLast();
    _moments.add(
      LaneMoment(
        at,
        beds: Map.unmodifiable(_beds),
        levels: Map.unmodifiable({
          for (final level in _levels.keys) level: _signals.read(level),
        }),
      ),
    );
  }

  void _followLevels() {
    final wanted = {
      for (final bed in _beds.values)
        for (final track in bed.tracks) ?track.level,
    };
    _levels.removeWhere((level, subscription) {
      if (wanted.contains(level)) return false;
      subscription.cancel();
      return true;
    });
    for (final level in wanted) {
      _levels[level] ??= _signals.listen(level, (_, _) => _note());
    }
  }
}

/// The beds of a whole talk as one play of it sets them, so any stretch can
/// be heard without playing up to it: the studio plays from it and a film
/// mixes from it.
class TalkBeds {
  /// Plays [moments] ([Playthrough.laneMoments]) with the sounds of [book]
  /// that are [playable], and makes room for the [voices] that are heard.
  TalkBeds(
    Iterable<LaneMoment> moments,
    SoundBook book, {
    required bool Function(BedSource source) playable,
    Iterable<PlacedClip> voices = const [],
    bool includeSecrets = false,
  }) {
    final found = <(SoundBed, LiveSoundPart), FoundBed>{};
    for (final moment in moments) {
      for (final lane in SoundLane.all) {
        final chosen = moment.beds[lane];
        final bed = (chosen?.secret ?? false) && !includeSecrets
            ? null
            : chosen;
        _desk.show(
          lane,
          bed == null
              ? null
              : found[(bed, lane.part)] ??= book.find(
                  bed,
                  playable: playable,
                  part: lane.part,
                ),
          at: moment.at,
          read: moment.levelOf,
        );
      }
    }
    missing = {for (final bed in found.values) ...bed.missing};
    final voiceLane = _desk.laneOf(SoundLane.voice);
    final voiceEnd = voiceLane.runs.fold(Duration.zero, (end, run) {
      final length = run.selection.program.sources.fold(
        Duration.zero,
        (length, source) => source.length > length ? source.length : length,
      );
      final until = run.origin + length;
      return until > end ? until : end;
    });
    _desk.makeRoomFor([
      ...voices,
      for (final part in voiceLane.partsIn(Duration.zero, voiceEnd))
        if (part.mixFrom(part.start).placed case final clip)
          clip.withClip(
            clip.clip.copyWith(
              track: ClipTrack.voice,
              sound: TalkSound(clip.sound),
              cutOut: () => clip.from + part.end - clip.start,
            ),
          ),
    ]);
  }

  final _desk = SoundDesk(SoundLane.all);

  /// The tracks that are asked for and cannot play.
  late final Set<SoundTrack> missing;

  /// The [clips] as they play beside the beds ([SoundDesk.beside]).
  List<PlacedClip> beside(Iterable<PlacedClip> clips) => _desk.beside(clips);

  /// What is heard from [from] until [until] of the lanes whose part is one
  /// of [parts].
  List<ClipMix> mixFrom(
    Duration from, {
    required Duration until,
    required Set<LiveSoundPart> parts,
  }) => [
    for (final lane in SoundLane.all)
      if (parts.contains(lane.part)) _desk.laneOf(lane),
  ].mixFrom(from, until: until);
}
