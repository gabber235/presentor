import "dart:convert";

import "package:collection/collection.dart";
import "package:meta/meta.dart";
import "package:presentor_timing/src/durations.dart";
import "package:presentor_timing/src/placed_clip.dart";
import "package:presentor_timing/src/script_key.dart";
import "package:presentor_timing/src/sound_library.dart";
import "package:presentor_timing/src/studio_change.dart";
import "package:presentor_timing/src/studio_clip.dart";
import "package:presentor_timing/src/studio_rows.dart";
import "package:presentor_timing/src/studio_sound.dart";
import "package:presentor_timing/src/studio_table.dart";

/// Whose turn a [StudioNote] is.
enum NoteState {
  /// The presenter asks for a change nobody made yet.
  open,

  /// A sound was put in place for it, for the presenter to hear and keep or
  /// send back.
  check;

  /// The state called [name].
  ///
  /// Throws a [FormatException] for another name.
  static NoteState parse(String name) =>
      values.where((state) => state.name == name).firstOrNull ??
      (throw FormatException(
        '"$name" is no state of a note; it is open or check',
      ));
}

/// A remark of the presenter on a moment of a talk's video: a sound to
/// replace ([clip]), a sound that is missing, or anything to look at, over a
/// whole part of the talk when it has a [length].
///
/// It hangs on the beat that plays there ([key]), [offset] after its start,
/// so it moves along when the talk is retimed. Notes are remarks for whoever
/// works on the video: no deck, film or build reads them, so a
/// [StudioLayer] leaves them out and [StudioRowNotes.notes] reads them.
///
/// Whoever answers it puts sounds in place with
/// [StudioRowNotes.offering], which makes it a note to [NoteState.check].
/// A note that is done is removed.
@immutable
class StudioNote {
  /// The note [id] on [key].
  ///
  /// Throws a [FormatException] when [id] or [key] is empty.
  StudioNote({
    required this.id,
    required this.key,
    this.offset = Duration.zero,
    this.length,
    this.clip,
    this.text,
    this.state = NoteState.open,
    this.reply,
    this.before,
    List<String> sounds = const [],
  }) : sounds = List.unmodifiable(sounds) {
    if (id.isEmpty || id.contains(RegExp(r"\s"))) {
      throw FormatException('"$id" is no id of a note: give it one word');
    }
    if (key != StudioClip.fixed && !ScriptKey.isKey(key)) {
      throw FormatException('"$key" is no key a note can hang on');
    }
  }

  /// The note a row of the notes table holds, by column.
  ///
  /// Throws a [FormatException] when the row is no note.
  factory StudioNote.ofRow(Map<String, Object?> row) {
    final values = StudioTable.notes.valuesOf(row);
    final before = values[NoteField.before] as String?;
    if (before != null) _beforeRow(before);
    return StudioNote(
      id: values[NoteField.id]! as String,
      key: values[NoteField.key]! as String,
      offset: values[NoteField.offset]! as Duration,
      length: values[NoteField.length] as Duration?,
      clip: values[NoteField.clip] as String?,
      text: values[NoteField.text] as String?,
      state: NoteState.parse(values[NoteField.state]! as String),
      reply: values[NoteField.reply] as String?,
      before: before,
      sounds: [...?(values[NoteField.sounds] as String?)?.split(" ")],
    );
  }

  /// What [before] holds where no clip was there.
  static const nothing = "none";

  /// Its id: a number, from 1, so people can say which note they mean.
  final String id;

  /// The stage, beat or mark it hangs on, or [StudioClip.fixed] for a time
  /// of the talk.
  final String key;

  /// When it is, from the start of [key].
  final Duration offset;

  /// How long the part of the talk is that it is about, or null for one
  /// moment.
  final Duration? length;

  /// The id of the clip it is about, or null for a moment without one. For
  /// a pick it is the key whose row changes it, also before there is a row.
  final String? clip;

  /// What the presenter wrote, or null for a sound to just replace.
  final String? text;

  /// Whose turn it is.
  final NoteState state;

  /// What whoever answered it wrote, or null.
  final String? reply;

  /// The row of [clip] before the first answer, as JSON, or [nothing] where
  /// there was none: what taking every answer back restores. Null while
  /// nobody answered.
  final String? before;

  /// The hashes of the library's sounds offered for it, the best first.
  final List<String> sounds;

  /// Whether [clip] is a pick's key rather than the id of another clip.
  bool get onPick => clip?.contains("/") ?? false;

  /// The row of the clip before the first answer, or null where there was
  /// none.
  Map<String, Object?>? get rowBefore => switch (before) {
    final before? => _beforeRow(before),
    null => null,
  };

  static Map<String, Object?>? _beforeRow(String before) {
    if (before == nothing) return null;
    return switch (jsonDecode(before)) {
      final Map<String, Object?> row => row,
      _ => throw FormatException('"$before" is no row of a clip'),
    };
  }

  /// Every sound it names, which a prune keeps while it is there.
  Set<String> get keeps => {
    ...sounds,
    if (rowBefore?[ClipField.sound.columnName] case final String hash) hash,
  };

  /// Whether it is about [placed].
  bool isAbout(PlacedClip placed) => isOn(
    clip: placed.clip.id,
    key: placed.key,
    pick: placed.clip.track == ClipTrack.pick,
  );

  /// Whether it is about the clip [clip] that plays at [key], a [pick] or
  /// not.
  bool isOn({required String clip, required String key, required bool pick}) =>
      switch (this.clip) {
        null => false,
        final own when own == clip => true,
        final own => pick && ScriptKey.covers(own, key),
      };

  /// When it starts, given when each key of the play starts: [offset] after
  /// its [key], or at the nearest beat or stage around it when no play
  /// reaches that any more, so a note never gets lost.
  Duration startIn(Map<String, Duration> starts) {
    if (key == StudioClip.fixed) return offset;
    if (starts[key] case final start?) return start + offset;
    var scope = key;
    while (scope.contains(RegExp("[/@]"))) {
      scope = scope.substring(0, scope.lastIndexOf(RegExp("[/@]")));
      if (starts[scope] case final start?) return start;
    }
    return Duration.zero;
  }

  /// This note with the values given in place of its own.
  StudioNote copyWith({
    String? id,
    String? key,
    Duration? offset,
    Duration? Function()? length,
    String? Function()? clip,
    String? Function()? text,
    NoteState? state,
    String? Function()? reply,
    String? Function()? before,
    List<String>? sounds,
  }) => StudioNote(
    id: id ?? this.id,
    key: key ?? this.key,
    offset: offset ?? this.offset,
    length: length == null ? this.length : length(),
    clip: clip == null ? this.clip : clip(),
    text: text == null ? this.text : text(),
    state: state ?? this.state,
    reply: reply == null ? this.reply : reply(),
    before: before == null ? this.before : before(),
    sounds: sounds ?? this.sounds,
  );

  /// The row of the notes table that holds it, by column.
  Map<String, Object?> toRow() => StudioTable.notes.rowOf({
    NoteField.id: id,
    NoteField.key: key,
    NoteField.offset: offset,
    NoteField.length: length,
    NoteField.clip: clip,
    NoteField.text: _filled(text),
    NoteField.state: state.name,
    NoteField.reply: _filled(reply),
    NoteField.before: before,
    NoteField.sounds: _filled(sounds.join(" ")),
  });

  static String? _filled(String? text) =>
      (text?.trim().isEmpty ?? true) ? null : text!.trim();

  @override
  bool operator ==(Object other) =>
      other is StudioNote &&
      const MapEquality<String, Object?>().equals(other.toRow(), toRow());

  @override
  int get hashCode => const MapEquality<String, Object?>().hash(toRow());

  @override
  String toString() => "StudioNote($id on $key: ${text ?? "replace this"})";
}

/// The notes of a studio file, and the changes that answer them.
extension StudioRowNotes on StudioRows {
  /// Every note that reads, by its number.
  List<StudioNote> get notes => [
    for (final row in rowsOf(StudioTable.notes))
      if (readable(StudioTable.notes, row) != null) StudioNote.ofRow(row),
  ]..sort((a, b) => compareNatural(a.id, b.id));

  /// The note [id], or null.
  StudioNote? note(String id) =>
      notes.where((note) => note.id == id).firstOrNull;

  /// The first number no note has after the highest one in use.
  String get nextNoteId {
    final used = [
      for (final row in rowsOf(StudioTable.notes))
        ?int.tryParse("${row[NoteField.id.columnName]}"),
    ];
    return "${(used.maxOrNull ?? 0) + 1}";
  }

  /// The change that answers [note] with [sounds] of [library], the best
  /// first: the first is put in place right away, [reply] says why, and the
  /// note is the presenter's to check. What was there before the first
  /// answer is kept in the note ([StudioNote.before]).
  ///
  /// [audio] gives the path of a library sound's audio, for a clip whose
  /// sound the talk holds itself.
  ///
  /// Throws a [FormatException] without sounds, or for one the library does
  /// not hold.
  StudioChange offering(
    StudioNote note,
    List<StudioSound> sounds, {
    required SoundLibrary library,
    required String Function(StudioSound sound) audio,
    String? reply,
  }) {
    if (sounds.isEmpty) {
      throw const FormatException("Offer at least one sound");
    }
    final held = note.clip == null
        ? null
        : this.held(StudioTable.clips, [note.clip]);
    return _placing(
      note.copyWith(
        state: NoteState.check,
        reply: () => reply,
        before: () =>
            note.before ??
            (held == null ? StudioNote.nothing : jsonEncode(held)),
        sounds: [for (final sound in sounds) sound.hash],
      ),
      sounds.first,
      library: library,
      audio: audio,
    );
  }

  /// The change that plays [sound], one of those offered for [note], in
  /// place of what plays now, or what was there before the first answer
  /// where [sound] is null.
  StudioChange choosing(
    StudioNote note,
    StudioSound? sound, {
    required SoundLibrary library,
    required String Function(StudioSound sound) audio,
  }) {
    if (sound != null) {
      return _placing(note, sound, library: library, audio: audio);
    }
    final clip = note.clip;
    if (clip == null || note.before == null) return StudioChange.nothing;
    return StudioChange([
      RowEdit(StudioTable.clips, [clip], note.rowBefore),
    ]);
  }

  StudioChange _placing(
    StudioNote note,
    StudioSound sound, {
    required SoundLibrary library,
    required String Function(StudioSound sound) audio,
  }) {
    final (:id, :change) = _playing(note, sound, library);
    final next = note.copyWith(clip: () => id);
    return StudioChange(
      [
        ...change.edits,
        if (next != this.note(note.id))
          RowEdit(StudioTable.notes, [note.id], next.toRow()),
      ],
      brings: change.brings,
      audio: {
        if (change.brings.containsKey(sound.hash)) sound.hash: audio(sound),
      },
    );
  }

  ({String id, StudioChange change}) _playing(
    StudioNote note,
    StudioSound sound,
    SoundLibrary library,
  ) {
    if (!library.sounds.containsKey(sound.hash)) {
      throw FormatException("${sound.name} is no sound of the library");
    }
    final clips = layer.clips;
    final row = note.rowBefore;
    final original = row == null ? null : StudioClip.ofRow(row, sounds);
    final own = clips
        .where((clip) => clip.id == note.clip && clip.track != ClipTrack.pick)
        .firstOrNull;
    if (own ?? (original?.track == ClipTrack.pick ? null : original)
        case final clip?) {
      final next = clip.withValues({
        ClipField.cutIn: null,
        ClipField.cutOut: null,
        if (clip.track == ClipTrack.sound)
          ClipField.offset: clip.offset + _leadOf(clip) - sound.lead,
      }, sound: TalkSound(sound));
      return (id: next.id, change: StudioChange([RowEdit.clip(next.id, next)]));
    }
    if (note.onPick) {
      return (
        id: note.clip!,
        change: layer.withLibrary(library).pinning(note.clip!, sound),
      );
    }
    final added = StudioClip(
      id: clipIdFor(sound.name, [for (final clip in clips) clip.id]),
      track: ClipTrack.sound,
      key: note.key,
      offset: note.offset - (note.length == null ? sound.lead : Duration.zero),
      sound: TalkSound(sound),
    );
    return (
      id: added.id,
      change: StudioChange([RowEdit.clip(added.id, added)]),
    );
  }

  static Duration _leadOf(StudioClip clip) => switch (clip.sound) {
    TalkSound(:final sound) when clip.cutIn == null => sound.lead,
    _ => Duration.zero,
  };
}

/// When a sound put in place of another is heard.
extension SoundLead on StudioSound {
  /// The longest a sound swells before its hit and is still heard as one
  /// moment.
  static final longestLead = 1.seconds;

  /// How long after it starts sounding it hits ([hit]), for a sound of one
  /// moment, such as a whoosh; nothing for one that goes on, such as rain,
  /// whose loudest moment says nothing about where it belongs.
  Duration get lead {
    final hit = this.hit;
    if (hit == null) return Duration.zero;
    final lead = hit - start;
    return lead.isNegative || lead > longestLead ? Duration.zero : lead;
  }
}
