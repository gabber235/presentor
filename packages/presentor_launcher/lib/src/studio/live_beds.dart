import "dart:async";

import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";

/// Plays the files of the beds of a talk ([SoundBed]) while it is presented,
/// on a clock of its own.
abstract interface class LiveBedOutput {
  /// The time on the clock of the output, which only runs forward.
  Duration get now;

  /// Whether the audio of [clip] is there to be loaded.
  bool has(PlacedClip clip);

  /// Loads the audio of [clip] and says whether it can be played.
  Future<bool> load(PlacedClip clip);

  /// Plays [mix], whose audio is loaded, from [at] on: from where in its
  /// sound the mix starts, at the level it starts at, until it ends. Its fades
  /// are left to [LiveBedVoice.fadeTo], since more may change on the way. Two
  /// that start at one [at] start on one sample.
  LiveBedVoice playBed(
    ClipMix mix, {
    required LiveSoundPart part,
    required Duration at,
  });
}

/// One file a [LiveBedOutput] plays.
abstract interface class LiveBedVoice {
  /// Brings it to [level], a share of its volume, over [over].
  void fadeTo(double level, {required Duration over});

  /// Stops it, over [fade] when it sounds already.
  void stop({Duration fade});
}

/// Has the lanes of a talk ([SoundLane]) play what their signals say.
///
/// It only ever compares what should sound with what does: a [SoundDesk]
/// works out the level and the place of every file at every moment, and this
/// starts, fades and stops the files to match. It owns every voice it starts.
///
/// Its clock keeps running through review. Changes of destination are
/// ordinary changes of lane, including when a fade is still in progress.
class LiveBeds {
  /// Plays [lanes] over [output]. It asks [voices] for the recorded voices
  /// that play or are to, which the lanes make room for, and calls [onHeld]
  /// when the music of a lane starts or stops standing in for other music.
  LiveBeds({
    required this.output,
    required this.voices,
    required this.onHeld,
    this.voiceAudible,
    Iterable<SoundLane>? lanes,
  }) : lanes = List.unmodifiable(lanes ?? SoundLane.all) {
    _desk = SoundDesk(this.lanes);
  }

  /// What plays the files.
  final LiveBedOutput output;

  /// The voices that speak now, by whether each has started.
  final Iterable<bool> Function() voices;

  /// Told when [holdsMusic] changes.
  final VoidCallback onHeld;

  /// Whether the voice bus can be heard at its current mixer volume.
  final bool Function()? voiceAudible;

  /// The lanes it plays.
  final List<SoundLane> lanes;

  late final SoundDesk _desk;

  /// How long a lane takes to be turned on or off by the presenter.
  static final switches = 250.ms;

  /// How far ahead a file is started, so all that start together do.
  static final _lead = 60.ms;

  /// How far ahead the next files are asked for.
  static final _ahead = 1500.ms;

  /// How often levels are followed while one changes.
  static final _step = 20.ms;

  /// How often it looks what is next while no level changes.
  static final _rest = 200.ms;

  Signals? _signals;
  SoundBook _book = SoundBook(StudioLayer.none);
  final _following = <SignalSubscription<Object?>>[];
  Set<Signal<double>> _levels = const {};
  final _wanted = <SoundLane, SoundBed>{};
  final _shown = <SoundLane, SoundBed>{};
  final _loaded = <String>{};
  final _loading = <String, Future<bool>>{};
  final _failed = <String>{};
  final _reported = <String>{};
  final _playing = <BedPart, _Playing>{};

  Timer? _timer;
  bool _asked = false;
  bool _held = false;
  bool _disposed = false;
  bool _secretsHidden = true;
  bool Function(LiveSoundPart part) _hears = (_) => true;

  /// Stops private audio immediately when secrets are hidden.
  void secretsHidden(bool hidden) {
    if (_secretsHidden == hidden) return;
    _secretsHidden = hidden;
    _gate();
  }

  /// Whether a lane of the talk's music holds a bed.
  bool get holdsMusic => _held;

  Duration get _now => output.now;

  /// What was played so far on the clock of [output].
  SoundDesk get desk => _desk;

  /// Follows the lanes in [signals], whose beds name sounds of [book]. Called
  /// again, it goes on with what plays, and tries again what [book] lacked.
  void follow(Signals signals, SoundBook book) {
    if (_disposed) return;
    if (signals != _signals) _unfollow();
    _signals = signals;
    _book = book;
    _failed.clear();
    _reported.clear();
    _shown.clear();
    _reconcile();
  }

  /// Lets the lanes fall silent and stops following.
  void leave() {
    _signals = null;
    _unfollow();
    _reconcile();
  }

  /// Loads what [beds] start with, so they start at once.
  void prepare(Iterable<SoundBed> beds) {
    for (final bed in beds) {
      final found = _find(bed);
      for (final source in _opening(found)) {
        unawaited(_load(source));
      }
    }
  }

  /// Has the lanes whose part [plays] says so be heard.
  void hear(bool Function(LiveSoundPart part) plays) {
    if (_disposed) return;
    _hears = plays;
    _gate();
  }

  void _gate() {
    for (final signal in lanes) {
      final lane = _desk.laneOf(signal);
      final private = _wanted[signal]?.secret ?? false;
      lane.hear(
        heard: _hears(signal.part) && !(private && _secretsHidden),
        at: _now,
        over: private || lane.runs.isEmpty ? Duration.zero : switches,
      );
    }
    look();
  }

  /// Looks at once what should sound, such as when a voice is to start.
  void look() {
    if (_disposed) return;
    _timer?.cancel();
    final now = _now;
    final speaking = voices();
    final bedVoice = lanes.any(
      (lane) =>
          lane.part == LiveSoundPart.voice &&
          (voiceAudible?.call() ?? true) &&
          _hears(lane.part) &&
          !((_wanted[lane]?.secret ?? false) && _secretsHidden) &&
          !_desk.laneOf(lane).isShutAt(now) &&
          _desk.laneOf(lane).partsIn(now, now + _step).isNotEmpty,
    );
    _desk.speak(
      speaking: speaking.any((started) => started) || bedVoice,
      at: now,
    );
    _startParts(now);
    _playing.removeWhere((part, playing) => _isOver(part, playing, now));
    var moves = speaking.isNotEmpty;
    for (final MapEntry(key: part, value: playing) in _playing.entries) {
      if (part.changesIn(now, now + _rest)) moves = true;
      if (now + _step >= playing.from) playing.level(part.levelAt(now + _step));
    }
    if (_wanted.isEmpty && _playing.isEmpty) return;
    _timer = Timer(moves ? _step : _rest, look);
  }

  bool _isOver(BedPart part, _Playing playing, Duration now) {
    if (_hidden(part)) {
      playing.voice.stop();
      return true;
    }
    final lane = part.run.lane;
    final opening = playing.from > now && !lane.isShutAt(playing.from);
    if (part.end > now && (!lane.isShutAt(now) || opening)) return false;
    playing.voice.stop();
    return true;
  }

  bool _hidden(BedPart part) {
    final bed = part.run.selection.bed;
    return _secretsHidden && bed is SoundBed && bed.secret;
  }

  void _startParts(Duration now) {
    final from = now + _lead;
    for (final signal in lanes) {
      if ((_wanted[signal]?.secret ?? false) && _secretsHidden) continue;
      final lane = _desk.laneOf(signal);
      if (lane.isShutAt(now) && lane.isShutAt(from)) continue;
      final parts = lane.partsIn(from, now + _ahead).toList();
      for (final part in parts) {
        if (_hidden(part)) continue;
        if (_playing.containsKey(part)) continue;
        final together = parts.where(
          (other) => other.run == part.run && other.round == part.round,
        );
        if (!_areReady(together.map((part) => part.source))) continue;
        final mix = part.mixFrom(from);
        if (mix.plays <= Duration.zero) continue;
        final at = from + mix.delay;
        try {
          _playing[part] = _Playing(
            output.playBed(mix, part: signal.part, at: at),
            from: at,
            level: mix.startsAt,
          );
        } on Object catch (error) {
          _loaded.remove(part.source.sound.hash);
          _failed.add(part.source.sound.hash);
          debugPrint("sound: cannot play ${part.source.sound.name}: $error");
        }
      }
    }
  }

  /// Whether every one of [sources] that can be played is loaded; loads those
  /// that are not.
  bool _areReady(Iterable<BedSource> sources) {
    var ready = true;
    for (final source in sources) {
      final hash = source.sound.hash;
      if (_loaded.contains(hash)) continue;
      ready = false;
      if (!_failed.contains(hash)) {
        unawaited(_load(source).then((_) => look()));
      }
    }
    return ready;
  }

  Future<bool> _load(BedSource source) async {
    final hash = source.sound.hash;
    if (_loaded.contains(hash)) return true;
    return _loading[hash] ??= _loadOnce(source).whenComplete(() {
      _loading.remove(hash);
    });
  }

  Future<bool> _loadOnce(BedSource source) async {
    final hash = source.sound.hash;
    var loads = false;
    try {
      loads = await output.load(source.placedAt(Duration.zero));
    } on Object catch (error) {
      debugPrint("sound: cannot load ${source.sound.name}: $error");
    }
    (loads ? _loaded : _failed).add(hash);
    return loads;
  }

  /// Reads the lanes once whatever changes them now is done: going back plays
  /// a slide again up to where it lands, and only that counts.
  void _changed() {
    if (_asked) return;
    _asked = true;
    scheduleMicrotask(() {
      _asked = false;
      if (_signals != null) _reconcile();
    });
  }

  void _reconcile() {
    if (_disposed) return;
    final signals = _signals;
    for (final lane in lanes) {
      final bed = signals?.read(lane);
      if (bed == null) {
        _wanted.remove(lane);
      } else {
        _wanted[lane] = bed;
      }
      if (_shown[lane] == bed && bed != null) continue;
      _show(lane, bed);
    }
    _listen();
    _gate();
    if (signals != null) _desk.level(at: _now, read: signals.read);
    final held = _wanted.keys.any((lane) => lane.part == LiveSoundPart.music);
    if (held != _held) {
      _held = held;
      onHeld();
    }
    look();
  }

  /// Gives [lane] the bed it wants once that can start: until its files are
  /// loaded, what played before it plays on.
  void _show(SoundLane lane, SoundBed? bed) {
    if (bed == null) {
      _shown.remove(lane);
      _desk.show(lane, null, at: _now + _lead, read: _read);
      return;
    }
    _shown[lane] = bed;
    final found = _find(bed, part: lane.part);
    _report(found);
    final opening = _opening(found);
    if (opening.every((source) => _loaded.contains(source.sound.hash))) {
      final position = bed.syncTo?.call(_signals!);
      _desk.show(
        lane,
        found,
        at: _now + _lead,
        read: _read,
        position: position == null ? null : position + _lead,
      );
      return;
    }
    unawaited(
      Future.wait(opening.map(_load)).then((_) {
        if (_disposed || _wanted[lane] != bed || _shown[lane] != bed) return;
        _show(lane, bed);
        look();
      }),
    );
  }

  double _read(Signal<double> signal) => _signals?.read(signal) ?? 0;

  FoundBed _find(SoundBed bed, {LiveSoundPart part = LiveSoundPart.music}) =>
      _book.find(
        bed,
        part: part,
        playable: (source) =>
            !_failed.contains(source.sound.hash) &&
            output.has(source.placedAt(Duration.zero)),
      );

  static Iterable<BedSource> _opening(FoundBed bed) {
    final program = bed.selection?.program;
    if (program == null) return const [];
    return [for (final layer in program.layersOf(0)) program.sources[layer]];
  }

  void _report(FoundBed found) {
    for (final track in found.missing) {
      if (!_reported.add(track.name)) continue;
      debugPrint(
        'sound: "${track.name}" of ${found.bed} cannot play: the talk and its '
        "library need one sound called so, with its file",
      );
    }
  }

  /// Listens to the lanes and to the levels of the beds they hold.
  void _listen() {
    final signals = _signals;
    if (signals == null) return;
    final levels = {
      for (final bed in _wanted.values)
        for (final track in bed.tracks) ?track.level,
    };
    if (_following.isNotEmpty && setEquals(levels, _levels)) return;
    _unfollow();
    _levels = levels;
    for (final lane in lanes) {
      _following.add(signals.listen(lane, (_, _) => _changed()));
    }
    for (final level in levels) {
      signals.read(level);
      _following.add(signals.listen(level, (_, _) => _changed()));
    }
  }

  void _unfollow() {
    for (final subscription in _following) {
      subscription.cancel();
    }
    _following.clear();
  }

  /// Stops every file at once and lets go of the signals.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _signals = null;
    _timer?.cancel();
    _unfollow();
    for (final playing in _playing.values) {
      playing.voice.stop();
    }
    _playing.clear();
  }
}

/// A file that plays, from when, and the level it was last brought to.
class _Playing {
  _Playing(this.voice, {required this.from, required double level})
    : _level = level;

  final LiveBedVoice voice;
  final Duration from;
  double _level;

  void level(double level) {
    if (level == _level) return;
    _level = level;
    voice.fadeTo(level, over: LiveBeds._step);
  }
}
