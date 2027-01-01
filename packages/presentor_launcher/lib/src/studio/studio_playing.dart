part of "studio_controller.dart";

/// What is heard and when: the playhead, the range, the tracks that are
/// heard and what the code of the talk plays.
extension StudioPlaying on StudioController {
  /// A temporary solo overrides the monitor mix until released.
  StudioAudioLane? get soloLane => _soloLane;

  /// Whether this lane plays in the current Studio session.
  bool monitors(StudioAudioLane lane) =>
      _soloLane == null ? !_mutedLanes.contains(lane) : _soloLane == lane;

  /// The lanes currently heard, independent of the saved clip mutes.
  Set<StudioAudioLane> get monitorMix =>
      StudioAudioLane.values.where(monitors).toSet();

  /// Changes only what the presenter hears while editing.
  void toggleMonitor(StudioAudioLane lane, {bool solo = false}) {
    if (solo || lane == _soloLane) {
      _soloLane = _soloLane == lane ? null : lane;
    } else {
      if (_soloLane != null) {
        _mutedLanes
          ..clear()
          ..addAll(StudioAudioLane.values.where((item) => item != _soloLane));
        _soloLane = null;
      }
      if (!_mutedLanes.remove(lane)) _mutedLanes.add(lane);
    }
    _refreshMonitor();
  }

  /// Restores every lane without changing any clip.
  void resetMonitor() {
    _mutedLanes.clear();
    _soloLane = null;
    _refreshMonitor();
  }

  void _refreshMonitor() {
    if (playing && waveform == null) unawaited(_startAudio());
    _notify();
  }

  Iterable<PlacedClip> get _monitored => _timeline.clips.where(
    (p) =>
        monitors(StudioAudioLane.of(p.clip.track)) &&
        !(trying && p.picks(_choosing)),
  );

  /// The beds of the last play that was played to its end, placed again when
  /// the talk or what is heard of its voice changes, or while a file lacks.
  TalkBeds get _beds {
    final voices = monitors(StudioAudioLane.voice);
    if (_placedBeds
        case (:final timeline, :final play, voices: final heard, :final beds)
        when identical(timeline, _timeline) &&
            identical(play, _play) &&
            heard == voices &&
            beds.missing.isEmpty) {
      return beds;
    }
    final beds = TalkBeds(
      _play.laneMoments,
      SoundBook(_layer),
      playable: _canPlay,
      voices: voices ? _timeline.clips : const [],
    );
    _placedBeds = (
      timeline: _timeline,
      play: _play,
      voices: voices,
      beds: beds,
    );
    return beds;
  }

  bool _canPlay(BedSource source) => switch (session.audio) {
    final LiveSoundOutput output => output.has(source.placedAt(Duration.zero)),
    _ => true,
  };

  /// The sounds the code of the talk plays, by lane and in the order they
  /// come, such as its music and its ambience.
  List<CodeSound> get codeSounds {
    if (_placedCode case (
      :final timeline,
      :final play,
      :final sounds,
    ) when identical(timeline, _timeline) && identical(play, _play)) {
      return sounds;
    }
    final book = SoundBook(_layer);
    final sounds = _play.laneMoments.soundsUntil(
      _timeline.length,
      find: (bed, lane) => book.find(bed, playable: _canPlay, part: lane.part),
    );
    _placedCode = (timeline: _timeline, play: _play, sounds: sounds);
    return sounds;
  }

  /// The selected sound of the talk's code, or null.
  CodeSound? get selectedCodeSound => switch (_selected) {
    SelectedCodeSound(:final lane, :final index) =>
      codeSounds
          .where((sound) => sound.lane == lane && sound.index == index)
          .firstOrNull,
    _ => null,
  };

  /// Opens the file of [line], or copies where it is when no app opens it.
  Future<void> openCode(CodeLine line) async {
    if (await session.code?.open(line) ?? false) return;
    await Clipboard.setData(ClipboardData(text: "$line"));
    _say("No app here opens that file. Copied $line");
    _notify();
  }

  Set<LiveSoundPart> get _monitoredParts => {
    for (final lane in StudioAudioLane.values)
      if (monitors(lane)) lane.part,
  };

  /// What is heard of the talk from [from] until [until] or its end: its
  /// clips, its beds and [tried], a sound that is tried with them.
  List<ClipMix> _mixFrom(Duration from, {Duration? until, PlacedClip? tried}) {
    final beds = _beds;
    return [
      ...[...beds.beside(_monitored), ?tried].mixFrom(from, until: until),
      ...beds.mixFrom(
        from,
        until: until ?? _timeline.length,
        parts: _monitoredParts,
      ),
    ];
  }

  List<ClipMix> _scrubAt(Duration at) {
    final beds = _beds;
    return [
      ...beds.beside(_monitored).scrubAt(at),
      for (final mix in beds.mixFrom(
        at,
        until: at + ClipMix.scrubLength,
        parts: _monitoredParts,
      ))
        if (mix.delay == Duration.zero) mix,
    ];
  }

  void _sayUnfound() {
    final names = {for (final track in _beds.missing) track.name};
    _unfound.retainAll(names);
    final fresh = names.where(_unfound.add).toList();
    if (fresh.isEmpty) return;
    _say(
      "Cannot play ${fresh.join(", ")}. The talk or its sound library needs "
      "one sound called so, with its file.",
    );
  }

  /// Whether playback wraps at the selected end.
  bool get looping => _looping;

  /// Marks the part of the talk between [a] and [b], in either order. The
  /// playhead stays where it is. With [glances] the slide shows [b], the side
  /// a drag moves, until [endGlance].
  void selectRange(Duration a, Duration b, {bool glances = false}) {
    if (trying) endTry();
    if (_playing) togglePlay();
    final start = _bounded(a < b ? a : b);
    final end = _bounded(a < b ? b : a);
    _looping = false;
    _range = end - start >= 1.frames ? (start: start, end: end) : null;
    _rangeIsNew = _range != null;
    if (glances) _glance = _bounded(b);
    _notify();
  }

  /// Has the slide show the playhead again.
  void endGlance() {
    if (_glance == null) return;
    _glance = null;
    _notify();
  }

  /// Sets a boundary at the playhead without interrupting playback.
  void markRange({required bool start}) {
    if (waveform != null || recording) return;
    final at = _bounded(playhead);
    final frame = 1.frames;
    final old = _range;
    final left = start
        ? at
        : old != null && at - old.start >= frame
        ? old.start
        : Duration.zero;
    final right = !start
        ? at
        : old != null && old.end - at >= frame
        ? old.end
        : timeline.length;
    if (right - left < frame) return;
    _range = (start: left, end: right);
    turnToRange();
    final loop = _looping;
    _looping = false;
    if (loop && playing) unawaited(_startAudio());
    _notify();
  }

  /// Lets go of the selected sounds when none of them plays in the marked
  /// range: the presenter is with the range now.
  void turnToRange() {
    final sounds = placements;
    final range = _range;
    if (sounds.isEmpty || range == null || sounds.any(range.holds)) return;
    select(null);
  }

  /// Releases the range without interrupting playback.
  void clearRange() {
    _range = null;
    _looping = false;
    if (_playing) unawaited(_startAudio());
    _notify();
  }

  /// Starts a loop at its left edge or lets the current pass play on.
  void toggleLoop() {
    final range = _range;
    if (range == null) return;
    _looping = !_looping;
    if (_looping) {
      _playhead = range.start;
      _playing = true;
    }
    if (_playing) unawaited(_startAudio());
    _notify();
  }

  /// Pauses and moves by whole frames on the animation clock.
  void stepFrame(int count) {
    if (_playing) togglePlay();
    seek((_playhead.inFrames + count).frames, sound: false);
  }

  /// Jumps to the adjacent stage, keeping one clock across slides.
  void jumpStage({required bool forward}) {
    final stages = timeline.stages;
    final currentStart = shown?.stage.start ?? _playhead;
    final target = forward
        ? stages.where((s) => s.start > _playhead).firstOrNull?.start ??
              timeline.length
        : stages.where((s) => s.start < currentStart).lastOrNull?.start ??
              Duration.zero;
    seek(target, sound: false);
  }

  /// Previews [placed], or else the selected clip, at the playhead or, outside
  /// it, at its start.
  void listen([PlacedClip? placed]) {
    final p = placed ?? placement;
    if (p == null || recording) return;
    if (listeningTo(p.clip)) {
      stopPreview();
      return;
    }
    if (_playing) togglePlay();
    final at = playhead >= p.start && playhead < p.end ? playhead : p.start;
    unawaited(
      _sound(
        [_solo(p)].mixFrom(at, until: p.end),
        preview: p.sound,
        previewId: p.clip.id,
      ),
    );
  }

  /// Stops a solo preview without starting timeline playback.
  void stopPreview() {
    if (trying) return endTry();
    if (!listening) return;
    unawaited(_stopAudio());
    _notify();
  }

  /// Moves the playhead to [time], the slide with it, and plays the sound
  /// under it for a moment when [sound] is set and the studio is not
  /// playing.
  void seek(Duration time, {bool sound = true}) {
    if (trying) endTry();
    if (waveform case final p?) {
      _playhead = time < p.start
          ? p.start
          : time > p.end
          ? p.end
          : time;
      if (_playing) unawaited(_startAudio());
      _notify();
      return;
    }
    _playhead = _bounded(time);
    _rangeIsNew = false;
    if (_range case final r? when _playhead < r.start || _playhead >= r.end) {
      _looping = false;
    }
    if (_playing) {
      unawaited(_startAudio());
    } else if (sound) {
      unawaited(_sound(_scrubAt(_playhead)));
    }
    _notify();
  }

  /// Plays from the playhead, or stops playing.
  void togglePlay() {
    if (trying) return endTry();
    _playing = !_playing;
    _rangeIsNew = false;
    if (waveform case final p?) {
      if (_playing && (_playhead < p.start || _playhead >= p.end)) {
        _playhead = p.start;
      }
    } else if (_playing && _playhead >= timeline.length) {
      _playhead = Duration.zero;
    }
    unawaited(_playing ? _startAudio() : _stopAudio());
    _notify();
  }

  Future<void> _stopAudio() {
    _playRequest++;
    _preparingAudio = false;
    _clearAudition();
    return session.audio.stop();
  }

  Future<void> _startAudio() async {
    if (trying) return endTry();
    if (waveform case final placed?) {
      return _sound([_solo(placed)].mixFrom(_playhead, until: placed.end));
    }
    _sayUnfound();
    await _sound(_mixFrom(_playhead, until: _looping ? _range?.end : null));
  }

  /// Moves the playhead on by [elapsed] while playing, and stops at the
  /// end of the talk.
  void advance(Duration elapsed) {
    if (!_playing || _preparingAudio) return;
    if (_try case (:final left, :final back)) {
      if (left <= elapsed) return endTry();
      _try = (left: left - elapsed, back: back);
      _playhead = _bounded(_playhead + elapsed);
      return _notify();
    }
    _playhead += elapsed;
    if (waveform case final p?) {
      if (_playhead >= p.end) {
        _playhead = p.end;
        togglePlay();
      } else {
        _notify();
      }
      return;
    }
    if (_range case final r? when _looping && _playhead >= r.end) {
      final extra =
          (_playhead - r.start).inMicroseconds %
          (r.end - r.start).inMicroseconds;
      _playhead = r.start + Duration(microseconds: extra);
      unawaited(_startAudio());
    } else if (_playhead >= _timeline.length) {
      _playhead = _timeline.length;
      _playing = false;
      unawaited(_stopAudio());
    }
    _notify();
  }

  void _clearAudition() {
    _auditionTimer?.cancel();
    _audition = null;
    _previewId = null;
  }

  PlacedClip _solo(PlacedClip p) =>
      p.clip.muted ? p.withClip(p.clip.copyWith(muted: false)) : p;

  /// Plays [mix], and says once which sound could not be loaded, until it
  /// plays again.
  Future<void> _sound(
    List<ClipMix> mix, {
    StudioSound? preview,
    String? previewId,
    Duration? lasts,
  }) async {
    final request = ++_playRequest;
    _clearAudition();
    _audition = preview;
    _previewId = previewId;
    if (preview != null) _notify();
    _preparingAudio = _playing && mix.isNotEmpty;
    final List<StudioSound> missing;
    try {
      missing = await session.audio.play(mix);
    } on Object catch (error) {
      if (request != _playRequest) return;
      _clearAudition();
      _playing = false;
      _error = "The studio cannot play: $error";
      _notify();
      return;
    } finally {
      if (request == _playRequest && _preparingAudio) {
        _preparingAudio = false;
        _notify();
      }
    }
    if (request != _playRequest) return;
    if (preview != null) {
      if (mix.isEmpty || missing.contains(preview)) {
        _clearAudition();
        _notify();
      } else {
        _auditionTimer = Timer(lasts ?? mix.first.plays, () {
          _clearAudition();
          _notify();
        });
      }
    }
    final silent = {for (final sound in missing) sound.hash};
    _unplayable.removeWhere(
      (hash) =>
          !silent.contains(hash) &&
          mix.any((play) => play.placed.sound.hash == hash),
    );
    final fresh = [
      for (final sound in missing)
        if (_unplayable.add(sound.hash)) sound,
    ];
    if (fresh.isEmpty) return;
    final names = fresh.map((sound) => sound.name).join(", ");
    _say(
      "Cannot play $names. Check that the audio files are available and readable.",
    );
    _notify();
  }
}
