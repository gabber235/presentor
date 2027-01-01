part of "studio_controller.dart";

/// Timeline edits shared by drag, menu and keyboard actions, and the sound a
/// beat plays.
extension StudioEditing on StudioController {
  String _newId() =>
      "clip-${DateTime.now().microsecondsSinceEpoch}-${_serial++}";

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
    look(null);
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
    look(null);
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
    look(null);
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
    look(null);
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
    look(null);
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

  /// Pins the pick of the cue of [key] to the library's [sound] of its
  /// kind's group, or leaves it to the library again where [sound] is null
  /// ([StudioLayerPins.pinning]); a key no sound of a beat plays at, or a
  /// sound of another group, is said as the error and not written.
  void pin(String key, StudioSound? sound) {
    look(null);
    final kind = _timeline.kinds[key];
    if (kind == null) {
      _error = "No sound of a beat plays at $key";
      _notify();
      return;
    }
    final StudioChange change;
    try {
      change = _layer.pinning(key, sound);
    } on FormatException catch (error) {
      _error = error.message;
      _notify();
      return;
    }
    if (change.isEmpty) return;
    _edit(change);
  }

  /// Has the pick at [key] play [sound], also one the folder's library does
  /// not hold yet, which it then does. With [everywhere] the kind of the
  /// pick picks from it too from then on, in every talk of the folder.
  ///
  /// False, with [error], when the library could not take it.
  Future<bool> useSound(
    String key,
    StudioSound sound, {
    bool everywhere = false,
  }) async {
    final kind = everywhere ? _timeline.kinds[key]?.name : null;
    final shared = _layer.library.sounds.containsKey(sound.hash);
    final before = seen;
    if (!shared || kind != null) {
      final folder = shared
          ? session.file.folders.library
          : session.file.folders.talk;
      final added = await _share(sound, "$folder/${sound.file}", group: kind);
      if (!added) return false;
    }
    before.edit(() => pin(key, sound));
    return true;
  }

  /// Reads the audio file at [path] into the folder's library and gives its
  /// sound, or null, with [error], when that did not work.
  Future<StudioSound?> shareFile(String path) async {
    final read = session.readAudio;
    if (read == null) return null;
    final StudioSound sound;
    try {
      sound = await read(path);
    } on Object catch (error) {
      debugPrint("studio: cannot read $path: $error");
      if (_closed) return null;
      final name = path.split(RegExp(r"[/\\]")).last;
      _error = "Cannot read $name. Choose an audio file.";
      _notify();
      return null;
    }
    if (_layer.library.sounds[sound.hash] case final known?) return known;
    return await _share(sound, path) ? sound : null;
  }

  Future<bool> _share(StudioSound sound, String path, {String? group}) async {
    try {
      await session.file.addToLibrary(sound, path, group: group);
    } on StateError catch (error) {
      if (_closed) return false;
      _error = error.message;
      _notify();
      return false;
    }
    if (_closed) return false;
    _show();
    return true;
  }

  /// Has the pick at [key] stay silent, or play again
  /// ([StudioLayerPins.mutingPick]).
  void mutePick(String key, {required bool muted}) {
    look(null);
    final change = _layer.mutingPick(key, muted: muted);
    if (!change.isEmpty) _edit(change);
  }
}
