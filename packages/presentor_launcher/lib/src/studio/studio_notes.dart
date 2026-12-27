part of "studio_controller.dart";

/// A [note] on the timeline: from [start] to [end], the same for one moment,
/// with the [sound] it is about where that plays.
typedef PlacedNote = ({
  StudioNote note,
  Duration start,
  Duration end,
  PlacedClip? sound,
});

/// What a note left now is about: the [sounds], the [range] or both, or else
/// just the moment [at]. Several sounds get a note each.
typedef NoteSpot = ({
  Duration at,
  ({Duration start, Duration end})? range,
  List<PlacedClip> sounds,
});

/// A note to write: the note the file [held] for it by now, if any, and what
/// it then says, with the number to give a new one.
typedef _NoteWork = ({
  StudioNote? Function() held,
  StudioNote Function(StudioNote? held, String id) next,
});

/// The colours of a note, by whose turn it is.
extension NoteLook on NoteState {
  /// A note that waits for an answer.
  static const open = Color(0xFFFFB454);

  /// A note whose answer the presenter hears.
  static const check = Color(0xFF7FD4FF);

  /// The colour of this state.
  Color get look => switch (this) {
    NoteState.open => open,
    NoteState.check => check,
  };
}

/// The notes the presenter leaves on the timeline, for whoever works on the
/// video to answer ([StudioNote]).
extension StudioNoting on StudioController {
  /// Every note, in the order the talk plays them.
  List<PlacedNote> get notes {
    if (identical(_notesRows, _shown) && identical(_notesTimeline, _timeline)) {
      return _notes;
    }
    _notesRows = _shown;
    _notesTimeline = _timeline;
    final starts = {
      for (final stage in timeline.stages) ...{
        stage.key: stage.start,
        for (final beat in stage.beats) ...{
          beat.key: beat.start,
          ScriptKey.end(beat.key): beat.end,
          for (final mark in beat.marks) mark.key: beat.start + mark.at,
        },
      },
    };
    return _notes = [for (final note in _shown.notes) _placeNote(note, starts)]
      ..sort((a, b) => a.start.compareTo(b.start));
  }

  PlacedNote _placeNote(StudioNote note, Map<String, Duration> starts) {
    final about = timeline.clips.where(note.isAbout);
    final sound =
        about.where((p) => p.key == note.key).firstOrNull ?? about.firstOrNull;
    final length = note.length;
    if (sound != null && length == null) {
      return (note: note, start: sound.start, end: sound.end, sound: sound);
    }
    final start = _bounded(note.startIn(starts));
    return (
      note: note,
      start: start,
      end: start + (length ?? Duration.zero),
      sound: sound,
    );
  }

  /// The selected note, or null.
  PlacedNote? get selectedNote => switch (_selected) {
    SelectedNote(:final id) => _noteOf(id),
    _ => null,
  };

  PlacedNote? _noteOf(String id) =>
      notes.where((placed) => placed.note.id == id).firstOrNull;

  /// The notes an answer waits in for the presenter to hear.
  List<PlacedNote> get notesToCheck => [
    for (final placed in notes)
      if (placed.note.state == NoteState.check) placed,
  ];

  /// What a note left now is about. The selected sounds come first, but not
  /// when they are silent now while the talk plays: the presenter has moved on
  /// from them then. The marked range counts while the playhead is in it, or
  /// has not moved since it was marked, and the one sound, if any, plays in it.
  NoteSpot get noteSpot {
    final at = _playhead;
    final chosen = placements;
    final sounds =
        !_playing ||
            waveform != null ||
            chosen.any((p) => at >= p.start && at < p.end)
        ? chosen
        : const <PlacedClip>[];
    final marked = waveform == null ? _range : null;
    final range =
        marked != null &&
            sounds.length < 2 &&
            (_rangeIsNew || (at >= marked.start && at <= marked.end)) &&
            sounds.every(marked.holds)
        ? marked
        : null;
    return (at: at, range: range, sounds: sounds);
  }

  /// The selected note where the presenter is with it: it plays, or the
  /// talk stands still on it. What is written then goes on in it.
  PlacedNote? get noteToWriteOn {
    final placed = selectedNote;
    if (placed == null || trying) return placed;
    final on = _playhead >= placed.start && _playhead <= placed.end;
    return on && !_playing ? placed : null;
  }

  /// The note on the whole of [sound] a new remark on it belongs to, or null.
  StudioNote? noteOn(PlacedClip sound) => _shown.notes
      .where((note) => note.length == null && note.isAbout(sound))
      .firstOrNull;

  /// What the notes on the sounds of [spot] say already, where they all wait
  /// and say the same, and whether every one of them is answered, so new
  /// words send it back.
  ({String words, bool answered}) saidOn(NoteSpot spot) {
    if (spot.sounds.isEmpty || spot.range != null) {
      return (words: "", answered: false);
    }
    final notes = spot.sounds.map(noteOn).toList();
    final said = {
      for (final note in notes)
        if (note case StudioNote(state: NoteState.open, :final text?))
          text
        else
          "",
    };
    return (
      words: said.singleOrNull ?? "",
      answered: notes.every((note) => note?.state == NoteState.check),
    );
  }

  /// Leaves a note on [spot] that says [text], which may be empty for a
  /// sound to just replace. Several sounds get a note each, all with these
  /// words, so each is answered on its own.
  ///
  /// A second remark on a sound goes on in its note ([noteOn]): it takes the
  /// place of the words that were shared ([saidOn]), comes after others, and
  /// sends an answered note back.
  ///
  /// Returns whether it is in the file, which [toast] then says with the
  /// number it got there ([_writeNotes]).
  Future<bool> leaveNote(NoteSpot spot, String text) async {
    if (_closed) return false;
    final sounds = spot.sounds;
    final whole = spot.range == null;
    if (sounds.singleOrNull case final sound? when whole) {
      final note = noteOn(sound);
      if (note?.state == NoteState.check) return sendBack(note!.id, text);
    }
    final known = saidOn(spot).words;
    final about = <PlacedClip?>[];
    for (final sound in sounds.isEmpty ? const [null] : sounds) {
      final id = sound == null ? null : _rowIdOf(sound);
      if (about.every((other) => other == null || _rowIdOf(other) != id)) {
        about.add(sound);
      }
    }
    final written = await _writeNotes([
      for (final sound in about)
        (
          held: () => whole && sound != null ? noteOn(sound) : null,
          next: (note, id) => switch (note) {
            null => _newNote(id, spot, sound, text),
            StudioNote(state: NoteState.check) => _sentBack(note, text),
            _ when (note.text ?? "") == known => note.copyWith(
              text: () => text,
            ),
            _ => _withRemark(note, text),
          },
        ),
    ]);
    if (written == null) return false;
    if (written.isEmpty) return true;
    _say(
      written.length == 1
          ? "Note ${written.single} saved"
          : "Note on ${written.length} sounds saved",
    );
    _notify();
    return true;
  }

  /// Writes what each of [works] makes of the note it finds, or of none, and
  /// returns the numbers of the notes it wrote, or null when the file could
  /// not be written, which [error] says. Where another process took the
  /// number or changed the words meanwhile, it is worked out again from what
  /// the file holds then, so neither loses what they wrote.
  Future<List<String>?> _writeNotes(List<_NoteWork> works) async {
    final written = <String>[];
    var left = works;
    while (left.isNotEmpty) {
      var id = int.parse(_shown.nextNoteId);
      final edits = <RowEdit, _NoteWork>{};
      for (final work in left) {
        final held = work.held();
        final next = work.next(held, "$id");
        if (held == next) continue;
        if (held != null) {
          edits[RowEdit.noteChange(held, next)] = work;
          continue;
        }
        id++;
        edits[RowEdit(
              StudioTable.notes,
              [next.id],
              next.toRow(),
              were: (row: null),
            )] =
            work;
      }
      if (edits.isEmpty) return written;
      final applied = await _send(StudioChange([...edits.keys]), _Kind.edit);
      if (applied == null) return null;
      final skipped = applied.skipped.edits.toSet();
      written.addAll([
        for (final edit in edits.keys)
          if (!skipped.contains(edit)) "${edit.key.single}",
      ]);
      left = [
        for (final MapEntry(key: edit, value: work) in edits.entries)
          if (skipped.contains(edit)) work,
      ];
    }
    return written;
  }

  StudioNote _newNote(
    String id,
    NoteSpot spot,
    PlacedClip? sound,
    String text,
  ) {
    final start = spot.range?.start ?? sound?.start ?? spot.at;
    final (:key, :at) = _anchorOf(start);
    return StudioNote(
      id: id,
      key: key,
      offset: StudioController._rounded(start - at),
      length: switch (spot.range) {
        final range? => StudioController._rounded(range.end - range.start),
        null => null,
      },
      clip: sound == null ? null : _rowIdOf(sound),
      text: text,
    );
  }

  static StudioNote _withRemark(StudioNote note, String remark) =>
      note.copyWith(
        text: () => [
          ?note.text,
          if (remark.trim().isNotEmpty) remark.trim(),
        ].join("\n"),
      );

  static StudioNote _sentBack(StudioNote note, String comment) =>
      _withRemark(note, comment).copyWith(state: NoteState.open);

  /// The id of the row that changes [placed]: for a pick no row changes yet,
  /// its key in every round.
  String _rowIdOf(PlacedClip placed) =>
      placed.clip.track != ClipTrack.pick ||
          _shown.holds(StudioTable.clips, [placed.clip.id])
      ? placed.clip.id
      : ScriptKey.withoutRounds(placed.key);

  /// The beat that started last of those that play at [time], or else its
  /// stage, and when that starts.
  ({String key, Duration at}) _anchorOf(Duration time) {
    final stage = timeline.at(_bounded(time))?.stage;
    if (stage == null || stage.key.isEmpty) {
      return (key: StudioClip.fixed, at: Duration.zero);
    }
    final beat = stage.beats
        .where((beat) => beat.start <= time && beat.end >= time)
        .fold<TimelineBeat?>(
          null,
          (last, beat) =>
              last == null || beat.start >= last.start ? beat : last,
        );
    return beat == null
        ? (key: stage.key, at: stage.start)
        : (key: beat.key, at: beat.start);
  }

  /// Whether [placed] can be dragged. One on a sound that was answered stays
  /// with it, since its answers take the place of that sound.
  bool movesNote(PlacedNote placed) => !_onSound(placed) || !_answered(placed);

  bool _onSound(PlacedNote placed) =>
      placed.sound != null && placed.note.length == null;

  bool _answered(PlacedNote placed) => placed.note.before != null;

  /// The edit that has [placed] start at [start]. One on a sound goes to the
  /// sound that plays there, or else to that moment. Without words it only
  /// goes to another sound, since it asks to replace one.
  RowEdit moveNoteEdit(PlacedNote placed, Duration start) {
    final note = placed.note;
    final length = note.length ?? Duration.zero;
    final last = timeline.length - length;
    final at = _bounded(start > last ? last : start);
    if (!_onSound(placed)) {
      return RowEdit.noteChange(note, _noteAt(note, at));
    }
    final over = timeline.clips
        .where(
          (clip) =>
              StudioAudioLane.of(clip.clip.track) == StudioAudioLane.sounds &&
              clip.start <= at &&
              clip.end > at,
        )
        .firstOrNull;
    if (over != null) {
      return RowEdit.noteChange(
        note,
        _noteAt(note, over.start).copyWith(clip: () => _rowIdOf(over)),
      );
    }
    if (note.text == null) return RowEdit.noteChange(note, note);
    return RowEdit.noteChange(
      note,
      _noteAt(note, at).copyWith(clip: () => null),
    );
  }

  /// The edit that has [placed] cover the talk from [start] to [end], or be
  /// on one moment again where that is shorter than [least].
  RowEdit noteSpanEdit(
    PlacedNote placed, {
    required Duration start,
    required Duration end,
    required Duration least,
  }) {
    final from = _bounded(start);
    final to = _bounded(end);
    final length = to - from;
    return RowEdit.noteChange(
      placed.note,
      _noteAt(placed.note, from > to ? to : from).copyWith(
        length: () => length < least ? null : StudioController._rounded(length),
      ),
    );
  }

  StudioNote _noteAt(StudioNote note, Duration start) {
    final (:key, :at) = _anchorOf(start);
    return note.copyWith(
      key: key,
      offset: StudioController._rounded(start - at),
    );
  }

  /// Has [note], as the presenter saw it, say [text]. Words another process
  /// wrote in it since stay before them, and a note that is gone comes back
  /// with them. Returns whether they are in the file.
  Future<bool> setNoteText(StudioNote note, String text) async {
    if ((note.text ?? "") == text) return true;
    final written = await _writeNotes([
      (
        held: () => _shown.note(note.id),
        next: (held, id) => switch (held) {
          null => note.copyWith(id: id, text: () => text),
          _ when held.text == note.text => held.copyWith(text: () => text),
          _ => _withRemark(held, text),
        },
      ),
    ]);
    return written != null;
  }

  /// Takes the note [id] away once it is done, keeping what plays there now,
  /// and goes on to the next one to check.
  void finishNote(String id) {
    final note = _noteOf(id)?.note;
    if (note == null) return;
    final next = _nextToCheck(id);
    unawaited(
      _edit(
        StudioChange([
          RowEdit(StudioTable.notes, [id], null),
        ]),
      ),
    );
    if (note.state == NoteState.check) return _goOn(next);
    if (_selected == SelectedNote(id)) select(null);
  }

  /// Asks for another answer to the note [id], adding [comment] to what it
  /// says. The sounds offered before stay in it, so nobody offers them twice.
  /// Returns whether that is in the file.
  Future<bool> sendBack(String id, String comment) async {
    final note = _noteOf(id)?.note;
    if (note == null) return false;
    final next = _nextToCheck(id);
    final writing = _writeNotes([
      (
        held: () => _shown.note(id),
        next: (held, id) => _sentBack(held ?? note.copyWith(id: id), comment),
      ),
    ]);
    _goOn(next);
    return await writing != null;
  }

  String? _nextToCheck(String id) {
    final waiting = notesToCheck;
    final at = waiting.indexWhere((placed) => placed.note.id == id);
    final others = [...waiting.skip(at + 1), ...waiting.take(max(0, at))];
    return others.firstOrNull?.note.id;
  }

  void _goOn(String? next) {
    if (next != null) return playNote(next);
    if (trying) endTry();
    select(null);
    _say("Every answer is checked");
    _notify();
  }

  /// The library's sounds offered for [note], the best first.
  List<StudioSound> offeredFor(StudioNote note) => [
    for (final hash in note.sounds) ?_layer.library.sounds[hash],
  ];

  /// The offered sound that plays for [placed] now, or null when what was
  /// there before the answer does.
  StudioSound? chosenFor(PlacedNote placed) {
    final hash = placed.sound?.sound.hash;
    if (hash == null || !placed.note.sounds.contains(hash)) return null;
    return _layer.library.sounds[hash];
  }

  /// What was there before [note] was answered, in words.
  String beforeNote(StudioNote note) {
    final hash = note.rowBefore?[ClipField.sound.columnName];
    final sound = _shown.sounds[hash] ?? _layer.library.sounds[hash];
    if (sound != null) return "Before: ${sound.name}";
    return note.onPick ? "Before: the automatic one" : "No sound";
  }

  /// All that [placed] says, or else what it is about.
  String noteWords(PlacedNote placed) => placed.note.text ?? noteLine(placed);

  /// [placed] in one line: what it says, or else what it is about.
  String noteLine(PlacedNote placed) =>
      placed.note.text?.split("\n").last ??
      switch (placed.sound) {
        final sound? => "Replace ${sound.sound.name}",
        null => placed.note.clip == null ? "Missing sound" : "Replace it",
      };

  /// Puts [sound], one of those offered for the note [id], in place, or what
  /// was there before where it is null, and plays it with the slide.
  Future<void> chooseForNote(String id, StudioSound? sound) async {
    final placed = _noteOf(id);
    if (placed == null) return;
    if (chosenFor(placed) == sound) return playNote(id);
    final StudioChange change;
    try {
      change = _shown.choosing(
        placed.note,
        sound,
        library: _layer.library,
        audio: (sound) => "${session.file.folders.library}/${sound.file}",
      );
    } on FormatException catch (error) {
      _error = error.message;
      _notify();
      return;
    }
    if (change.isEmpty) return;
    final written = await _edit(change);
    if (written == null || _closed || _selected != SelectedNote(id)) return;
    playNote(id);
  }

  /// The most of a long sound, such as music, a note plays.
  static final _heardLength = 6.seconds;

  /// How much plays after a note on one moment.
  static final _momentLength = 1.seconds;

  /// Selects the note [id] and plays the talk around it, from a second
  /// before to a second after. The playhead stays on the note.
  void playNote(String id) {
    if (recording) return;
    final placed = _noteOf(id);
    if (placed == null) return;
    goToNote(id);
    final length = placed.note.length ?? placed.end - placed.start;
    final heard = placed.note.length == null && length > _heardLength
        ? _heardLength
        : length;
    final played = heard < _momentLength ? _momentLength : heard;
    final (:from, :lead, :tail) = _beginTry(played, at: placed.start);
    unawaited(_sound(_mixFrom(from, until: from + lead + played + tail)));
    _notify();
  }

  /// Selects the note [id] and moves the playhead to it.
  void goToNote(String id) {
    final placed = _noteOf(id);
    if (placed == null) return;
    if (trying) endTry();
    if (_playing) togglePlay();
    closeWaveform();
    select(SelectedNote(id));
    seek(placed.start, sound: false);
  }

  /// Plays the note after the selected one or the playhead, or the one
  /// before with [forward] off, going round at the end: of those to check
  /// while there are any, and of all of them otherwise.
  void stepNote({bool forward = true}) {
    final waiting = notesToCheck;
    final among = waiting.isEmpty ? notes : waiting;
    if (among.isEmpty) return;
    final chosen = selectedNote;
    final at = chosen == null
        ? -1
        : among.indexWhere((placed) => placed.note.id == chosen.note.id);
    final from = chosen?.start ?? _playhead;
    final next = at >= 0
        ? among[(at + (forward ? 1 : -1)) % among.length]
        : forward
        ? among.where((p) => p.start >= from).firstOrNull ?? among.first
        : among.where((p) => p.start < from).lastOrNull ?? among.last;
    playNote(next.note.id);
  }

  /// Says which notes became ready to check since [before], if any did.
  bool _sayAnswered(StudioRows before) {
    final waited = {
      for (final note in before.notes)
        if (note.state == NoteState.check) note.id,
    };
    final ready = [
      for (final note in _file.notes)
        if (note.state == NoteState.check && !waited.contains(note.id)) note.id,
    ];
    if (ready.isEmpty) return false;
    _say(
      ready.length == 1
          ? "Note ${ready.single} has an answer to check"
          : "${ready.length} notes have an answer to check",
    );
    return true;
  }
}
