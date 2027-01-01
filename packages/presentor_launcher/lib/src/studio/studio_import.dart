part of "studio_controller.dart";

/// How sounds come into the talk: the files that are read and the sources that
/// are placed on a track.
extension StudioImport on StudioController {
  /// All imported sources, including recordings with no placements.
  List<StudioSound> get assets => _shown.sounds.values.toList(growable: false);

  /// Whether a batch of files is being read.
  bool get importing => _importDone != null;

  /// The current step and position in a batch, also shown with the browser closed.
  String? get importStatus => _importStatus;

  /// Original filename for the active import.
  String? get importFile => _importFile;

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
    look(null);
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
      look(null);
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
}
