part of "studio_controller.dart";

/// Source files and timeline edits shared by drag, menu and keyboard actions.
extension StudioEditing on StudioController {
  /// Stores a group of authored settings as one undoable change.
  /// A null resets a knob to the value supplied by the deck. Returns whether
  /// every one of them is in the file: one another process changed since the
  /// studio last looked stays as that has it.
  Future<bool> setParameters(
    Map<StudioParameter<Object>, Object?> values,
  ) async {
    final edits = <RowEdit>[];
    for (final MapEntry(key: parameter, :value) in values.entries) {
      if (!deck.presenter.parameters.contains(parameter)) {
        throw ArgumentError.value(parameter.name, "parameter");
      }
      if (value != null) parameter.decode(value);
      final cell = StudioSetting.knob.on(parameter.name);
      final before = layer.settings.cells[cell];
      if (value == before) continue;
      edits.add(RowEdit.cell(cell, value, were: RowEdit.cellWas(cell, before)));
    }
    if (edits.isEmpty) return true;
    final applied = await _edit(StudioChange(edits));
    return applied != null && applied.skipped.isEmpty;
  }

  /// All imported sources, including recordings with no placements.
  List<StudioSound> get assets => _shown.sounds.values.toList(growable: false);

  /// Whether a batch of files is being read.
  bool get importing => _importDone != null;

  /// The current step and position in a batch, also shown with the browser closed.
  String? get importStatus => _importStatus;

  /// Original filename for the active import.
  String? get importFile => _importFile;

  String _newId() =>
      "clip-${DateTime.now().microsecondsSinceEpoch}-${_serial++}";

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
      timeline.clips
          .where((p) => p.kind != null && p.key == key)
          .firstOrNull
          ?.lands ??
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
    ).clips.where((p) => p.kind != null && p.key == key).firstOrNull;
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

  StudioClip _placedSource(StudioSound sound, ClipTrack track, Duration time) =>
      StudioClip(
        key: StudioClip.fixed,
        id: _newId(),
        sound: TalkSound(sound),
        track: track,
        offset: StudioController._rounded(time),
      );

  /// Places a reusable source. An explicitly chosen library file becomes
  /// local so the edit survives a later change to the shared library.
  void insert(StudioSound sound, ClipTrack track, Duration time) {
    if (track.onePerKey || recording || _closed) return;
    final local = _shown.sounds[sound.hash];
    final clip = _marked(_placedSource(local ?? sound, track, time), sound);
    final change = StudioChange(
      [RowEdit.clip(clip.id, clip)],
      audio: {
        if (local == null)
          sound.hash: "${session.file.folders.library}/${sound.file}",
      },
    );
    if (local != null) {
      select(SelectedClip(clip.id));
      unawaited(_edit(change));
      return;
    }
    final before = selected;
    unawaited(
      _edit(change).then((result) {
        if (!_closed && result != null && selected == before) {
          select(SelectedClip(clip.id));
        }
      }),
    );
  }

  /// Reports a failed system dialog without starting a file import.
  void pickerFailed() {
    _error =
        "Could not open the file picker. Drop audio into Talk or onto a track.";
    _notify();
  }

  /// Imports files in one transaction. Files dropped onto a lane play in
  /// sequence, with the original recordings available for further edits.
  Future<void> importAudio(
    Iterable<String> paths, {
    ClipTrack? track,
    Duration? at,
  }) async {
    final read = session.readAudio;
    if (read == null ||
        _closed ||
        importing ||
        recording ||
        paths.isEmpty ||
        (track?.onePerKey ?? false)) {
      return;
    }
    _importDone = Completer<void>();
    _error = null;
    try {
      final audio = <String, String>{};
      final edits = <RowEdit>[];
      var cursor = at ?? playhead;
      String? first;
      final skipped = <String>[];
      String? failure;
      final files = paths.toList();
      for (final (index, path) in files.indexed) {
        final name = path.split(RegExp(r"[/\\]")).last;
        final position = files.length > 1
            ? " ${index + 1} of ${files.length}"
            : "";
        _importFile = name;
        _importStatus = "Importing$position";
        _notify();
        final StudioSound measured;
        try {
          measured = await read(path);
        } on Object catch (error) {
          if (error is FormatException &&
              error.message.startsWith("Cannot run ")) {
            failure = error.message;
          }
          skipped.add(name);
          debugPrint("studio: cannot import $path: $error");
          continue;
        }
        if (track == null && audio.containsKey(measured.hash)) continue;
        final sound = _shown.sounds[measured.hash] ?? measured;
        audio[sound.hash] = path;
        if (track == null) {
          edits.add(RowEdit.sound(sound.hash, sound));
          continue;
        }
        final clip = _placedSource(sound, track, cursor);
        first ??= clip.id;
        edits.add(RowEdit.clip(clip.id, clip));
        cursor += clip.toIn(sound) - clip.fromIn(sound);
      }
      if (edits.isEmpty) {
        _error =
            failure ??
            "Cannot read ${skipped.join(", ")}. Choose an audio file.";
        return;
      }
      _importFile = null;
      _importStatus = "Saving audio";
      _notify();
      final result = await _edit(StudioChange(edits, audio: audio));
      if (result != null) {
        if (first != null && !_closed) select(SelectedClip(first));
        final message = audio.length == 1
            ? "Audio ready"
            : "${audio.length} files ready";
        _say(
          skipped.isEmpty ? message : "$message. Skipped ${skipped.join(", ")}",
        );
      }
    } on Object catch (e) {
      _error = "Could not import audio. $e";
    } finally {
      _importDone!.complete();
      _importDone = null;
      _importStatus = null;
      _importFile = null;
      _notify();
    }
  }

  Iterable<RowEdit> _keepTiming(StudioClip clip) sync* {
    if (!clip.track.holdsStage) return;
    for (final stage in timeline.stages) {
      if (stage.key == clip.key && stage.holdFrom == StudioSource.voice) {
        yield holdEdit(stage.key, stage.hold ?? stage.length);
        return;
      }
    }
  }

  /// Moves a clip without changing its audible bounds or its followers. Off
  /// the music track, music that loops plays one round, and music that stops
  /// at a key ends where it did.
  void moveTo(PlacedClip p, ClipTrack track, {Duration? offset}) {
    final clip = p.clip;
    if (clip.track == ClipTrack.pick || track.onePerKey) return;
    if (track == clip.track && offset == null) return;
    final heard = p.end - p.start;
    final stopped = track.playsOn || clip.until == null ? null : p.fadeAt;
    final kept = stopped != null && heard >= 1.ms && heard < p.kept
        ? _partBefore(p, heard).copyWith(fadeOut: p.end - stopped)
        : clip;
    final sameTrim = clip.track.trimmed == track.trimmed;
    final moved = kept.copyWith(
      track: track,
      id: clip.track.onePerKey ? _newId() : clip.id,
      offset: offset == null ? null : StudioController._rounded(offset),
      cutIn: () => sameTrim ? kept.cutIn : kept.fromIn(p.sound),
      cutOut: () => sameTrim ? kept.cutOut : kept.toIn(p.sound),
      loop: track.playsOn ? null : false,
      until: track.playsOn ? null : () => null,
    );
    if (moved.id == clip.id) {
      setClip(moved);
      return;
    }
    _replaceRole(clip, moved);
  }

  /// The free stage under the beginning of a continuous recording.
  TimelineStage? get takeStage {
    final p = placement;
    if (p == null ||
        p.clip.track != ClipTrack.narration ||
        p.start.isNegative ||
        p.start >= timeline.length) {
      return null;
    }
    final stage = timeline.at(p.start)?.stage;
    if (stage == null || stage.key.isEmpty || voiceOf(stage.key) != null) {
      return null;
    }
    return stage;
  }

  /// Converts a recording only on request, leaving an existing take intact.
  void useAsTake() {
    final stage = takeStage;
    if (stage == null || recording) return;
    final p = placement!;
    _replaceRole(
      p.clip,
      p.clip.copyWith(
        track: ClipTrack.voice,
        key: stage.key,
        offset: StudioController._rounded(p.start - stage.start),
      ),
    );
  }

  void _replaceRole(StudioClip clip, StudioClip moved) {
    select(SelectedClip(moved.id));
    unawaited(
      _edit(
        StudioChange([
          ..._keepTiming(clip),
          RowEdit.clip(clip.id, null),
          RowEdit.clip(moved.id, moved),
          for (final child in layer.clips)
            if (child.parentId == clip.id)
              RowEdit.clipFields(
                child.copyWith(key: StudioClip.attachedTo(moved.id)),
                {ClipField.key},
              ),
        ]),
      ),
    );
  }

  /// Extends only the last stage, leaving every existing cue in place.
  void extendToAudio() {
    final last = timeline.stages.lastOrNull;
    if (last == null || last.key.isEmpty) return;
    final end = audioEnd;
    if (end <= timeline.length) return;
    final frames = (end.inMicroseconds * framesPerSecond / 1000000).ceil();
    setHold(last.key, frames.frames - last.start);
  }

  /// Last audible placement, including recordings past the final stage.
  Duration get audioEnd => timeline.clips.fold(
    Duration.zero,
    (end, p) => !p.clip.muted && p.end > end ? p.end : end,
  );

  /// Whether a cut leaves audio on both sides of the playhead.
  bool get canSplit {
    final p = placement;
    if (p == null || p.kind != null || p.loops || recording) return false;
    final delta = StudioController._rounded(playhead - p.start);
    return delta >= 1.ms && delta < p.end - p.start;
  }

  /// Cuts only on request, keeping both pieces on their original source.
  void split() {
    if (!canSplit) return;
    final p = placement!;
    final delta = StudioController._rounded(playhead - p.start);
    _divide(p, delta, delta);
  }

  /// True when a time selection cuts into this clip.
  bool get canLift {
    final p = placement;
    final r = range;
    return p != null &&
        p.kind == null &&
        !p.loops &&
        r != null &&
        waveform == null &&
        !recording &&
        r.end > p.start &&
        r.start < p.end;
  }

  /// Removes only the selected audio from this clip. The other tracks,
  /// the presentation and the source recording stay where they were.
  void lift() {
    if (!canLift) return;
    final p = placement!;
    final r = range!;
    final from = StudioController._rounded(r.start - p.start);
    final to = StudioController._rounded(r.end - p.start);
    final visible = p.end - p.start;
    if (to <= Duration.zero || from >= visible || from == to) return;
    clearRange();
    if (from <= Duration.zero && to >= visible) {
      removePlacement();
    } else if (from <= Duration.zero || to >= visible) {
      final trim = from <= Duration.zero
          ? RowEdit.clipFields(_partAfter(p, to), {
              ClipField.cutIn,
              ClipField.offset,
              if (_ownLength(p)) ClipField.length,
            })
          : RowEdit.clipFields(_partBefore(p, from), {
              ClipField.cutOut,
              if (_ownLength(p)) ClipField.length,
            });
      unawaited(
        _edit(
          StudioChange([..._keepTiming(p.clip), ..._withFollowers(trim).edits]),
        ),
      );
    } else {
      _divide(p, from, to);
    }
  }

  /// Whether [p] is stretched to a length of its own, which each part of it
  /// takes its share of to keep its speed.
  static bool _ownLength(PlacedClip p) =>
      p.fit == ClipFit.stretch && p.clip.length != null;

  /// The clip of [p] with only what it plays up to [end] after its start.
  static StudioClip _partBefore(PlacedClip p, Duration end) => p.clip.copyWith(
    cutOut: () => StudioController._rounded(p.sourceAt(p.start + end)),
    length: _ownLength(p) ? () => end : null,
  );

  /// The clip of [p] with only what it plays from [start] after its start,
  /// where it plays that now.
  static StudioClip _partAfter(PlacedClip p, Duration start) => p.clip.copyWith(
    offset: p.clip.offset + start,
    cutIn: () => StudioController._rounded(p.sourceAt(p.start + start)),
    length: _ownLength(p) ? () => p.clip.length! - start : null,
  );

  void _divide(PlacedClip p, Duration leftEnd, Duration rightStart) {
    final clip = p.clip;
    final right = _partAfter(p, rightStart).copyWith(
      id: _newId(),
      track: clip.track == ClipTrack.voice ? ClipTrack.narration : clip.track,
      fadeIn: Duration.zero,
    );
    final left = _partBefore(p, leftEnd).copyWith(fadeOut: Duration.zero);
    final edits = [
      ..._keepTiming(clip),
      RowEdit.clipFields(left, {
        ClipField.cutOut,
        ClipField.fadeOut,
        if (_ownLength(p)) ClipField.length,
      }),
      RowEdit.clip(right.id, right),
      for (final child in layer.clips)
        if (child.parentId == clip.id && child.offset >= rightStart)
          RowEdit.clipFields(
            child.copyWith(
              key: StudioClip.attachedTo(right.id),
              offset: child.offset - rightStart,
            ),
            {ClipField.key, ClipField.offset},
          ),
    ];
    _selected = SelectedClip(right.id);
    _occurrence = p.key;
    unawaited(_edit(StudioChange(edits)));
  }

  /// Duplicates just the selected clip, immediately after its audible end.
  void duplicate() {
    final p = placement;
    if (p == null || p.kind != null || recording) return;
    final copy = p.clip.copyWith(
      id: _newId(),
      track: p.clip.track == ClipTrack.voice
          ? ClipTrack.narration
          : p.clip.track,
      offset: StudioController._rounded(p.end - p.at),
    );
    select(SelectedClip(copy.id));
    _occurrence = p.key;
    unawaited(_edit(StudioChange([RowEdit.clip(copy.id, copy)])));
  }

  /// Removes the selected clips. Children keep their timing relative to its
  /// anchor. An automatic sound stays, since the talk itself asks for it.
  void removePlacement() {
    if (recording) return;
    final chosen = placements;
    final ids = {
      for (final p in chosen)
        if (p.clip.track != ClipTrack.pick) p.clip.id,
    };
    if (ids.length < chosen.length && chosen.length > 1) {
      _say("Automatic sounds stay. Mute them instead");
      _notify();
    }
    if (ids.isEmpty) return;
    select(null);
    unawaited(_edit(StudioChange.removeClips(layer.clips, ids)));
  }
}
