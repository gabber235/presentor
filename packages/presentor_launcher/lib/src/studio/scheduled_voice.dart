import "dart:async";

import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/live_sound_output.dart";

/// An audio engine that plays a loaded [Source] at a moment on a clock of its
/// own, each time as one [Handle].
abstract interface class VoiceEngine<Source extends Object, Handle> {
  /// The time on the clock of the engine.
  Duration get clock;

  /// Whether the engine was let go of, so nothing may start any more.
  bool get isClosed;

  /// The audio of [clip], once it can be heard, or null when there is none.
  Future<Source?> sourceOf(PlacedClip clip);

  /// Has [mix] sound from [start] on, or when that is over from as far into
  /// it as [elapsed], the time since [start], says.
  Handle schedule(
    Source source,
    ClipMix mix, {
    required LiveSoundPart part,
    required Duration start,
    required Duration elapsed,
  });

  /// Whether [handle] still sounds or waits for its start.
  bool isAlive(Handle handle);

  /// Ends [handle], silent after [fade].
  void end(Handle handle, {required Duration fade});
}

/// A clip a [VoiceEngine] plays while a talk is presented, and for a loop one
/// per round, each scheduled on the sample the one before it stops on.
class ScheduledVoice<Source extends Object, Handle>
    implements LiveVoice {
  /// Plays [_clip] on [_engine] after [_delay], and again and again with
  /// [loop].
  ScheduledVoice(
    this._engine,
    this._clip, {
    required LiveSoundPart part,
    required Duration delay,
    required bool loop,
  }) : _part = part,
       _delay = delay,
       _loops = loop {
    unawaited(_begin());
  }

  final VoiceEngine<Source, Handle> _engine;
  final PlacedClip _clip;
  final LiveSoundPart _part;
  final Duration _delay;
  final bool _loops;

  /// How long it has been asked for, without the time it was paused.
  final _since = Stopwatch()..start();
  final _rounds = <({Handle handle, Duration start})>[];
  Timer? _next;
  Source? _source;
  Duration? _start;
  bool _startedAtPause = false;
  bool _stopped = false;
  bool _failed = false;

  Duration get _length => _clip.end - _clip.start;

  /// How long before a round ends the next one is scheduled.
  static final _ahead = 1500.ms;

  Future<void> _begin() async {
    try {
      final source = await _engine.sourceOf(_clip);
      if (source == null) {
        _failed = true;
        return;
      }
      _source = source;
      if (_since.isRunning) _play(source);
    } on Object catch (error) {
      _fail(error);
    }
  }

  void _fail(Object error) {
    _failed = true;
    debugPrint("sound: cannot play ${_clip.sound.name}: $error");
  }

  /// Schedules [source] from where [_since] says it is.
  void _play(Source source) {
    if (_stopped || _engine.isClosed) return;
    final into = _since.elapsed - _delay;
    final start = _start = _engine.clock - into;
    final round = _loops && into > Duration.zero && _length > Duration.zero
        ? into.inMicroseconds ~/ _length.inMicroseconds
        : 0;
    _round(source, start + _length * round, round);
  }

  void _round(Source source, Duration start, int round) {
    if (_stopped || _engine.isClosed) return;
    final again = _loops
        ? _clip.withClip(
            _clip.clip.copyWith(
              fadeIn: round == 0 ? null : Duration.zero,
              fadeOut: Duration.zero,
            ),
          )
        : _clip;
    final mix = [again].mixFrom(again.start).firstOrNull;
    if (mix == null) return;
    final elapsed = _engine.clock - start;
    if (elapsed < mix.plays) {
      _rounds
        ..removeWhere((round) => !_engine.isAlive(round.handle))
        ..add((
          handle: _engine.schedule(
            source,
            mix,
            part: _part,
            start: start,
            elapsed: elapsed,
          ),
          start: start,
        ));
    }
    if (!_loops) return;
    final over = start + mix.plays;
    final wait = over - _engine.clock - _ahead;
    _next = Timer(
      wait.isNegative ? Duration.zero : wait,
      () => _round(source, over, round + 1),
    );
  }

  @override
  bool get started => _since.isRunning
      ? _start != null && _engine.clock >= _start!
      : _startedAtPause;

  @override
  bool get ended =>
      _stopped || _failed || !_loops && _since.elapsed > _delay + _length;

  /// Lets go of what the engine plays: its scheduled starts, stops and fades
  /// run on while a voice is paused there, so a resume schedules new ones.
  @override
  void pause({Duration fade = Duration.zero}) {
    if (_stopped || !_since.isRunning) return;
    _startedAtPause = started;
    _since.stop();
    _release(fade);
  }

  @override
  void resume() {
    if (_stopped || _since.isRunning) return;
    _release(Duration.zero);
    _rounds.clear();
    _since.start();
    final source = _source;
    if (source == null || ended) return;
    try {
      _play(source);
    } on Object catch (error) {
      _fail(error);
    }
  }

  @override
  void stop({Duration fade = Duration.zero}) {
    if (_stopped) return;
    _stopped = true;
    _release(fade);
  }

  void _release(Duration fade) {
    _next?.cancel();
    for (final (:handle, :start) in _rounds) {
      if (!_engine.isAlive(handle)) continue;
      _engine.end(handle, fade: _engine.clock < start ? Duration.zero : fade);
    }
  }
}
