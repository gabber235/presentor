part of "studio_controller.dart";

/// How a sound is heard before it is placed: the part of it that is marked, the
/// sound that plays on its own and the one that is tried for a beat.
extension StudioAuditioning on StudioController {
  /// Session marks for this recording, shared across browser tabs.
  ({Duration start, Duration end})? sourceRange(StudioSound sound) =>
      _sourceRanges[sound.hash];

  /// Stores a nonempty source interval without changing any placed clip.
  void markSource(StudioSound sound, Duration start, Duration end) {
    final a = StudioController._rounded(start);
    final b = StudioController._rounded(end);
    if (a.isNegative || b > sound.length || b <= a) return;
    if (auditioning?.hash == sound.hash) stopPreview();
    _sourceRanges[sound.hash] = (start: a, end: b);
  }

  /// Restores the destination track's default trim for future insertions.
  void clearSourceRange(StudioSound sound) {
    if (auditioning?.hash == sound.hash) stopPreview();
    _sourceRanges.remove(sound.hash);
  }

  StudioClip _marked(StudioClip clip, StudioSound sound) {
    final trim = sourceRange(sound);
    if (trim == null) return clip;
    return clip.copyWith(cutIn: () => trim.start, cutOut: () => trim.end);
  }

  /// Sound currently previewing in the browser.
  StudioSound? get auditioning => _previewId == null ? _audition : null;

  /// The part of [auditioning] that plays, and a number that tells one start
  /// of it from the next.
  ({Duration start, Duration end, int turn})? get auditioned =>
      auditioning == null ? null : _auditioned;

  /// The level, in decibels, [sound] is previewed at: what it plays at on
  /// the track the talk already plays it on, and otherwise as music when it
  /// is a minute or longer and as an effect when it is not, so a preview is
  /// as loud as the placed sound.
  double previewLevel(StudioSound sound) {
    final placed = layer.clips
        .where((clip) => clip.sound.hash == sound.hash)
        .firstOrNull;
    final track =
        placed?.track ??
        (sound.length >= 1.minutes ? ClipTrack.music : ClipTrack.sound);
    return SoundBalance.of(layer.clips).levelOf(sound, track);
  }

  /// Previews a source to its end without placing it, or stops
  /// it when it plays. With [from] it plays from there on instead, also when
  /// it plays already: to the end of its marks from inside them, else to its
  /// own end. It plays with the slide while [triesSounds].
  void audition(StudioSound sound, {Duration? from}) {
    if (recording) return;
    final stops = from == null && auditioning?.hash == sound.hash;
    if (playing) togglePlay();
    if (stops) return stopPreview();
    final chosen = from == null ? _placedChoice(sound) : null;
    if (chosen != null) return _auditionPlaced(chosen);
    final part = _heardOf(sound, from);
    final length = part.end - part.start;
    final tried = triesSounds ? _beginTry(length) : null;
    final lead = tried?.lead ?? Duration.zero;
    final tail = tried?.tail ?? Duration.zero;
    final at = tried == null ? Duration.zero : tried.from + lead;
    _auditioned = (
      start: part.start - lead,
      end: part.end,
      turn: (_auditioned?.turn ?? 0) + 1,
    );
    final placed = _previewSource(
      sound,
      part: from == null ? null : part,
      at: at,
    );
    unawaited(
      _sound(
        tried == null
            ? [placed].mixFrom(Duration.zero, until: length)
            : _mixFrom(tried.from, until: at + length + tail, tried: placed),
        preview: sound,
        lasts: lead + length + tail,
      ),
    );
  }

  /// The key of the automatic sound another is being chosen for, or null. A
  /// sound that is tried then plays there, as it would once chosen, in place
  /// of the one that plays there now.
  String? get choosing => _choosing;

  set choosing(String? key) {
    if (trying) endTry();
    _choosing = key;
    final at = key == null ? null : _momentOf(key);
    if (at != null) seek(at, sound: false);
  }

  Duration? _momentOf(String key) =>
      timeline.clips.where((p) => p.picks(key)).firstOrNull?.lands ??
      timeline.silentHits.where((hit) => hit.key == key).firstOrNull?.at;

  /// How [sound] of the library would play as the pick at [key], or the one
  /// the library would pick by itself where [sound] is null; null where
  /// nothing would.
  PlacedClip? placedAs(String key, StudioSound? sound) {
    var rows = _shown;
    var layer = rows.layer.withLibrary(session.file.library);
    if (sound != null && !layer.library.sounds.containsKey(sound.hash)) {
      return null;
    }
    for (final change in [
      layer.pinning(key, sound),
      layer.mutingPick(key, muted: false),
    ]) {
      if (change.isEmpty) continue;
      rows = StudioController._apply(rows, change);
      layer = rows.layer.withLibrary(session.file.library);
      if (sound != null) break;
    }
    return StudioTimeline.of(
      _ahead ?? _play,
      studio: layer,
    ).clips.where((p) => p.picks(key)).firstOrNull;
  }

  PlacedClip? _placedChoice(StudioSound sound) => switch (choosing) {
    final key? when triesSounds => placedAs(key, sound),
    _ => null,
  };

  void _auditionPlaced(PlacedClip placed) {
    final length = placed.end - placed.start;
    final (:from, :lead, :tail) = _beginTry(length, at: placed.start);
    _auditioned = (
      start: placed.from - lead,
      end: placed.from + length,
      turn: (_auditioned?.turn ?? 0) + 1,
    );
    unawaited(
      _sound(
        _mixFrom(from, until: placed.end + tail, tried: placed),
        preview: placed.sound,
        lasts: lead + length + tail,
      ),
    );
  }

  /// How long before a sound that is tried the talk starts playing.
  static final tryLead = 1.seconds;

  /// How long the talk plays on after a sound that is tried, or after the
  /// movement it is chosen for where that ends later.
  static final tryTail = 1.seconds;

  /// Whether a sound from the browser is heard with the slide: the talk plays
  /// from a second before the playhead, the sound starts at the playhead, and
  /// the talk plays on for a second after it.
  bool get triesSounds => _tries && waveform == null;

  /// Turns [triesSounds] on or off.
  set triesSounds(bool tries) {
    if (trying) endTry();
    _tries = tries;
    _notify();
  }

  /// Whether a sound is being tried with the slide.
  bool get trying => _try != null;

  Duration? get _choosingEnds {
    final key = _choosing;
    if (key == null) return null;
    final beat = ScriptKey.isMark(key)
        ? key.substring(0, key.lastIndexOf("@"))
        : key;
    return timeline.stages
        .expand((stage) => stage.beats)
        .where((played) => played.key == beat)
        .firstOrNull
        ?.end;
  }

  ({Duration from, Duration lead, Duration tail}) _beginTry(
    Duration length, {
    Duration? at,
  }) {
    final back = _playhead;
    final starts = _bounded(at ?? back);
    final lead = starts < tryLead ? starts : tryLead;
    final ends = starts + length;
    final moves = _choosingEnds ?? ends;
    final until = _bounded((moves > ends ? moves : ends) + tryTail);
    final tail = until > ends ? until - ends : Duration.zero;
    _try = (left: lead + length + tail, back: back);
    _playhead = starts - lead;
    _playing = true;
    return (from: _playhead, lead: lead, tail: tail);
  }

  /// Plays the talk from [tryLead] before the playhead, at most, for [start]
  /// to play a sound of [length] with, which starts at the playhead, and on
  /// for [tryTail] after it. Gives how long the talk plays before and after
  /// the sound. The playhead goes back once the talk stops ([endTry]).
  ///
  /// Throws what [start] throws.
  Future<TalkAround> tryWith(
    Duration length,
    Future<void> Function(StudioBackdrop talk) start,
  ) async {
    if (playing) togglePlay();
    stopPreview();
    final (:from, :lead, :tail) = _beginTry(length);
    final request = ++_playRequest;
    _preparingAudio = true;
    _notify();
    try {
      await start((
        clips: _mixFrom(from, until: from + lead + length + tail),
        lead: lead,
      ));
    } on Object {
      if (request == _playRequest) endTry();
      rethrow;
    }
    if (request != _playRequest) return (lead: lead, tail: tail);
    _preparingAudio = false;
    _notify();
    return (lead: lead, tail: tail);
  }

  /// Stops the sound that is tried and the talk under it, and puts the
  /// playhead back where it was.
  void endTry() {
    final tried = _try;
    if (tried == null) return;
    _try = null;
    _playing = false;
    _playhead = _bounded(tried.back);
    unawaited(_stopAudio());
    _notify();
  }

  ({Duration start, Duration end}) _heardOf(StudioSound sound, Duration? from) {
    final marks = sourceRange(sound);
    final whole = (start: Duration.zero, end: sound.length.inMilliseconds.ms);
    if (from == null) return marks ?? whole;
    final inside = marks != null && from >= marks.start && from < marks.end;
    final part = inside ? marks : whole;
    final last = part.end - 100.ms;
    final start = StudioController._rounded(from < last ? from : last);
    return (start: start > part.start ? start : part.start, end: part.end);
  }

  /// Reads the selected file without inserting a clip or starting playback.
  Future<List<double>?> sourcePeaks(StudioSound sound) =>
      waveformPeaks(_previewSource(sound));

  PlacedClip _previewSource(
    StudioSound sound, {
    ({Duration start, Duration end})? part,
    Duration at = Duration.zero,
  }) {
    final local = _shown.sounds.containsKey(sound.hash);
    final clip = local
        ? StudioClip(
            id: "preview",
            sound: TalkSound(sound),
            track: ClipTrack.narration,
            key: StudioClip.fixed,
          )
        : StudioClip(
            track: ClipTrack.pick,
            key: "Audio/preview/hit",
            sound: PinnedSound(sound.hash),
          );
    final cut = part == null
        ? _marked(clip, sound)
        : clip.copyWith(cutIn: () => part.start, cutOut: () => part.end);
    return PlacedClip(cut, sound, clip.key, at, level: previewLevel(sound));
  }
}
