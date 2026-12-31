import "package:collection/collection.dart";
import "package:meta/meta.dart";
import "package:presentor_timing/src/studio_clip.dart";
import "package:presentor_timing/src/studio_conflict.dart";
import "package:presentor_timing/src/studio_layer.dart";
import "package:presentor_timing/src/studio_meeting.dart";
import "package:presentor_timing/src/studio_note.dart";
import "package:presentor_timing/src/studio_rows.dart";
import "package:presentor_timing/src/studio_setting.dart";
import "package:presentor_timing/src/studio_sound.dart";
import "package:presentor_timing/src/studio_table.dart";

/// What a [RowEdit] expects the file to hold where it writes: a [row], by
/// column as the file stores it, or null for no row that reads.
typedef RowWas = ({Map<String, Object?>? row});

/// One row of a table of a talk's studio file that a [StudioChange]
/// writes, described by its [table] ([StudioTable]): the row of [key] put
/// whole as [row], by column as the file stores it, or removed where [row]
/// is null; or, as a patch ([RowEdit.patch]), only the columns [row] holds
/// written onto the row the file holds. A [key] shorter than the table's
/// key removes every row under it, such as every setting of a stage.
///
/// A patch leaves what another process changed in the other columns as it is.
///
/// A conflict a git merge left on what it writes ([StudioConflict]) stays
/// open, with every version, but for those the edit [settles].
///
/// An edit that expects what the file holds ([were]) is written only where
/// the file holds that, on a patch's columns, and skipped otherwise: what
/// an undo does, so it never writes over another process. What it [settles]
/// and [opens] is one step with what it writes: all of it, or none.
///
/// An edit that says what whoever made it had before them ([seen]) never
/// writes over what they did not see: where the file holds something else by
/// then, the row holds what they made of it and both versions are open to
/// choose, as after a git merge ([RowVersions.meet]).
@immutable
class RowEdit {
  /// The edit that puts [row] whole under [key] in [table], or removes it
  /// where [row] is null, needing the sounds of [brings].
  const RowEdit(
    this.table,
    this.key,
    this.row, {
    this.were,
    this.seen,
    this.parts,
    this.brings = const {},
    this.settles = const [],
    this.opens = const [],
  }) : patch = false;

  /// The edit of only the columns of [columns], by column as the file
  /// stores them, of the row of [key] in [table], written onto the row the
  /// file holds; skipped where the file holds no such row, or where the
  /// row it makes no longer reads. [were], when given, holds what those
  /// columns must hold.
  const RowEdit.patch(
    this.table,
    this.key,
    Map<String, Object?> columns, {
    this.were,
    this.seen,
    this.parts,
    this.brings = const {},
    this.settles = const [],
    this.opens = const [],
  }) : row = columns,
       patch = true;

  RowEdit._from(
    RowEdit edit, {
    RowWas? seen,
    Map<String, StudioSound>? brings,
    List<StudioConflict>? settles,
  }) : table = edit.table,
       key = edit.key,
       row = edit.row,
       patch = edit.patch,
       were = edit.were,
       parts = edit.parts,
       opens = edit.opens,
       seen = seen ?? edit.seen,
       brings = brings ?? edit.brings,
       settles = settles ?? edit.settles;

  /// The edit of the setting [cell] to [value], or back to its code where
  /// [value] is null. Throws a [FormatException] for a [value] its setting
  /// does not play. A setting of several [parts] gives what its code has of
  /// them.
  factory RowEdit.cell(
    StudioCell cell,
    Object? value, {
    RowWas? were,
    Map<String, Object?>? parts,
  }) => RowEdit(
    StudioTable.settings,
    [cell.key, cell.setting.name],
    value == null ? null : _cellRow(cell, value),
    were: were,
    parts: parts,
  );

  /// The edit that puts every setting of [key] back to the code.
  factory RowEdit.unset(String key) =>
      RowEdit(StudioTable.settings, [key], null);

  /// The edit of the clip [id] to [clip], whole, or its removal where
  /// [clip] is null.
  factory RowEdit.clip(String id, StudioClip? clip, {RowWas? were}) => RowEdit(
    StudioTable.clips,
    [id],
    clip?.toRow(),
    were: were,
    brings: {if (clip?.sound case TalkSound(:final sound)) sound.hash: sound},
  );

  /// The edit of only the [fields] of [clip], onto the clip of its id the
  /// file holds, expecting the values [were] has there when given.
  factory RowEdit.clipFields(
    StudioClip clip,
    Set<ClipField> fields, {
    StudioClip? were,
  }) {
    Map<String, Object?> columnsOf(StudioClip clip) {
      final row = clip.toRow();
      return {
        for (final field in fields) field.columnName: row[field.columnName],
      };
    }

    return RowEdit.patch(
      StudioTable.clips,
      [clip.id],
      columnsOf(clip),
      were: were == null ? null : (row: columnsOf(were)),
      brings: {
        if (clip.sound case TalkSound(
          :final sound,
        ) when fields.contains(ClipField.sound))
          sound.hash: sound,
      },
    );
  }

  /// The edit that turns the note [from] into [to], the same note changed:
  /// only the columns that differ, so what another process writes in the
  /// others meanwhile, such as an answer, stays.
  ///
  /// Its words take the place only of those they were made from. A note is
  /// moved to another clip only while nobody answered it, since
  /// its [StudioNote.before] belongs to the clip it is on.
  factory RowEdit.noteChange(StudioNote from, StudioNote to) {
    final (old, next) = (from.toRow(), to.toRow());
    final kept = {
      if (from.text != to.text) NoteField.text.columnName,
      if (from.clip != to.clip) NoteField.before.columnName,
    };
    return RowEdit.patch(
      StudioTable.notes,
      [from.id],
      {
        for (final MapEntry(:key, :value) in next.entries)
          if (value != old[key]) key: value,
      },
      were: kept.isEmpty
          ? null
          : (row: {for (final column in kept) column: old[column]}),
    );
  }

  /// The edit of the sound [hash] to [sound], or its removal where [sound]
  /// is null.
  factory RowEdit.sound(String hash, StudioSound? sound, {RowWas? were}) =>
      RowEdit(
        StudioTable.sounds,
        [hash],
        sound?.toRow(),
        were: were,
        brings: {?sound?.hash: ?sound},
      );

  /// The edit that puts the sound [hash] in the group of the kind [kind] in
  /// the sound library, or takes it out when [into] is false.
  factory RowEdit.group(String kind, String hash, {bool into = true}) =>
      RowEdit(
        StudioTable.groups,
        [kind, hash],
        into
            ? {
                GroupField.group.columnName: kind,
                GroupField.sound.columnName: hash,
              }
            : null,
      );

  /// What [RowEdit.cell] of [cell] expects where the file holds [value],
  /// or no setting where [value] is null.
  static RowWas cellWas(StudioCell cell, Object? value) =>
      (row: value == null ? null : _cellRow(cell, value));

  /// Throws a [FormatException] for a [value] its setting cannot hold.
  static Map<String, Object?> _cellRow(StudioCell cell, Object value) {
    if (!cell.setting.value.plays(value)) {
      throw FormatException(
        "$value is no ${cell.setting.value.name} for the "
        "${cell.setting.name} of ${cell.key}",
      );
    }
    return StudioTable.settings.rowOf({
      SettingField.key: cell.key,
      SettingField.setting: cell.setting.name,
      SettingField.value: value,
    });
  }

  /// The table it writes.
  final StudioTable table;

  /// The primary key of the row, or the start of the keys of the rows it
  /// removes.
  final List<Object?> key;

  /// The row it puts whole, by column as the file stores it, or null to
  /// remove; for a [patch], the columns it writes.
  final Map<String, Object?>? row;

  /// Whether it writes only the columns of [row] onto the row the file
  /// holds.
  final bool patch;

  /// The conflicts on what it writes that it settles, also where the file
  /// already holds what it writes. It is skipped where one of them is not open
  /// as it is here, such as with a version more.
  final List<StudioConflict> settles;

  /// The conflicts it opens again, as the undo of what settled them. It is
  /// skipped where another one is open there by then.
  final List<StudioConflict> opens;

  /// Whether it opens a conflict again.
  bool get opensAny =>
      opens.isNotEmpty ||
      row != null && table.name == StudioTable.conflicts.name;

  /// This edit, settling [conflicts].
  RowEdit settling(List<StudioConflict> conflicts) =>
      RowEdit._from(this, settles: conflicts);

  /// This edit, made by someone who had [rows] before them. An edit of what no
  /// person makes ([StudioTable.commands]), or of several rows, stays as it is.
  RowEdit seenIn(StudioRows rows) {
    if (seen != null || !isRow || table.commands == null) return this;
    final row = rows.held(table, key);
    final sound = table.name == StudioTable.clips.name
        ? rows.sound("${row?[ClipField.sound.columnName]}")
        : null;
    return RowEdit._from(
      this,
      seen: (row: row),
      brings: sound == null ? null : {sound.hash: sound, ...brings},
    );
  }

  /// What the file must hold for it to be written, or null to write it
  /// whatever the file holds: the whole row, or for a [patch] the values of
  /// the columns it names.
  final RowWas? were;

  /// The whole row as whoever made the edit had it before them, or null where
  /// that is not known. What the file holds instead by then on what it writes
  /// stays, open to choose beside what it writes. Where [were] is given too and
  /// does not hold, it is skipped.
  final RowWas? seen;

  /// Of a setting that holds several parts, each by a key that stays: those its
  /// code has, which it holds without a row. What someone else changed
  /// meanwhile in another part than this edit does, stays without a word
  /// ([meetParts]).
  final Map<String, Object?>? parts;

  /// Whether the file, holding [held] as a deck reads it, holds something else
  /// on what it writes than was [seen].
  bool isUnseen(Map<String, Object?>? held) {
    final seen = this.seen;
    if (seen == null) return false;
    final columns = row?.keys;
    if (!patch || columns == null || held == null || seen.row == null) {
      return !_equality.equals(seen.row, held);
    }
    return columns.any(
      (column) => !_equality.equals(seen.row![column], held[column]),
    );
  }

  /// The sounds the row it writes plays, by hash, put where the file holds
  /// none of that hash.
  final Map<String, StudioSound> brings;

  static const _equality = DeepCollectionEquality();

  /// Whether it names every column of the key, one row.
  bool get isRow => key.length == table.keys.length;

  /// Whether it writes the row of [key] in [table]: its row, or one of the
  /// rows it removes.
  bool writes(StudioTable table, List<Object?> key) =>
      table.name == this.table.name &&
      this.key.length <= key.length &&
      const ListEquality<Object?>().equals(
        key.take(this.key.length).toList(),
        this.key,
      );

  /// Whether the file, holding [held] as a deck reads it, holds what it
  /// expects: the whole row, or for a [patch] the values of its columns.
  bool expects(Map<String, Object?>? held) {
    final were = this.were;
    if (were == null) return true;
    if (!patch) return _equality.equals(were.row, held);
    if (held == null) return false;
    final expected = were.row ?? const {};
    return expected.keys.every(
      (column) => _equality.equals(expected[column], held[column]),
    );
  }

  /// Whether [a] and [b] are the same row, by column.
  static bool same(Map<String, Object?>? a, Map<String, Object?>? b) =>
      _equality.equals(a, b);

  @override
  bool operator ==(Object other) =>
      other is RowEdit &&
      other.table.name == table.name &&
      other.patch == patch &&
      _equality.equals(other.settles, settles) &&
      _equality.equals(other.opens, opens) &&
      _equality.equals(other.key, key) &&
      _equality.equals(other.row, row) &&
      _equality.equals(other.were?.row, were?.row) &&
      (other.were == null) == (were == null) &&
      _equality.equals(other.seen?.row, seen?.row) &&
      (other.seen == null) == (seen == null) &&
      _equality.equals(other.parts, parts);

  @override
  int get hashCode => Object.hash(
    table.name,
    patch,
    _equality.hash(settles),
    _equality.hash(opens),
    _equality.hash(key),
    _equality.hash(row),
    _equality.hash(were?.row),
  );

  @override
  String toString() =>
      "RowEdit(${table.name} ${key.join(" ")}${patch ? " patch" : ""}: $row"
      "${were == null ? "" : ", expects ${were!.row}"}"
      "${seen == null ? "" : ", saw ${seen!.row}"}"
      "${settles.isEmpty ? "" : ", settles $settles"}"
      "${opens.isEmpty ? "" : ", opens $opens"})";
}

/// One edit of a talk's studio file, written in one transaction, the only
/// way anything writes one: [edits], each one row of a table, the columns
/// of one row, or the rows under a key ([RowEdit]). [brings] holds
/// the sounds the rows it writes play, put where the file has none of that
/// hash, and [audio] gives, by sound hash, the audio file a new sound is
/// copied from.
///
/// What writing it means is one pure function ([StudioRows.apply]), the
/// same for the file and for what the launcher's studio shows. A sound is
/// removed only where no clip plays it, and skipped otherwise. An edit
/// that expects what the file holds ([RowEdit.were]) is skipped where the
/// file holds something else: the undo of a change expects what the
/// change wrote, so an undo never writes over what another process
/// changed since. An edit that says what was seen ([RowEdit.seen]) keeps both
/// there instead, to choose.
@immutable
class StudioChange {
  /// The change of [edits], with the [audio] its new sounds need and the
  /// sounds of [brings] beside those of its edits.
  const StudioChange(
    this.edits, {
    this.audio = const {},
    this.whole = false,
    this.file,
    Map<String, StudioSound> brings = const {},
  }) : _brings = brings;

  /// Removes [ids] together. Surviving followers keep their timing on the
  /// nearest remaining parent or on the original timeline cue.
  factory StudioChange.removeClips(
    Iterable<StudioClip> clips,
    Set<String> ids,
  ) {
    final parents = {
      for (final p in clips)
        if (ids.contains(p.id)) p.id: p,
    };
    final edits = <RowEdit>[];
    for (final child in clips) {
      if (ids.contains(child.id) || !parents.containsKey(child.parentId)) {
        continue;
      }
      var moved = child;
      final seen = <String>{};
      while (true) {
        final parent = parents[moved.parentId];
        if (parent == null) break;
        if (!seen.add(parent.id)) {
          throw const FormatException("Circular audio attachment");
        }
        moved = moved.copyWith(
          key: parent.key,
          offset: moved.offset + parent.offset,
        );
      }
      edits.add(RowEdit.clipFields(moved, {ClipField.key, ClipField.offset}));
    }
    return StudioChange([
      ...edits,
      for (final id in ids) RowEdit.clip(id, null),
    ]);
  }

  /// The change that changes nothing.
  static const nothing = StudioChange([]);

  /// The rows it writes, in order.
  final List<RowEdit> edits;

  /// The audio file of each new sound, by its hash.
  final Map<String, String> audio;

  /// Whether it is written only when every edit of it can be, as a choice is:
  /// what someone saw when they made it, or nothing.
  final bool whole;

  /// Which file it undoes a write of, as the store that wrote it counts them,
  /// or null for a change of any. Once git put another file in its place,
  /// that store opens no conflict of it any more.
  final int? file;

  final Map<String, StudioSound> _brings;

  /// The sounds the rows it writes or puts back play, by hash.
  Map<String, StudioSound> get brings => {
    for (final edit in edits) ...edit.brings,
    ..._brings,
  };

  /// Whether the change changes nothing.
  bool get isEmpty => edits.isEmpty;

  /// This change with every edit settling the conflicts in [rows] on what it
  /// writes ([StudioRows.endedBy]): what someone does who names a value to
  /// write it.
  StudioChange settlingIn(StudioRows rows) {
    final settled = <StudioConflict>{};
    return StudioChange(
      [
        for (final edit in edits)
          edit.settling([
            for (final conflict in rows.endedBy(edit))
              if (settled.add(conflict)) conflict,
          ]),
      ],
      audio: audio,
      whole: whole,
      brings: _brings,
    );
  }

  /// This change, made by someone who had [rows] before them
  /// ([RowEdit.seenIn]).
  StudioChange seenIn(StudioRows rows) => StudioChange(
    [for (final edit in edits) edit.seenIn(rows)],
    audio: audio,
    whole: whole,
    brings: _brings,
    file: file,
  );

  /// This change without [left].
  StudioChange without(Set<RowEdit> left) => left.isEmpty
      ? this
      : StudioChange(
          [
            for (final edit in edits)
              if (!left.contains(edit)) edit,
          ],
          audio: audio,
          whole: whole,
          brings: _brings,
          file: file,
        );

  /// This change, made by the undo of a write of [file].
  StudioChange of(int file) => StudioChange(
    edits,
    audio: audio,
    whole: whole,
    brings: _brings,
    file: file,
  );

  /// The rows it puts whole into [table], by column as the file stores
  /// them, such as the sounds the undo of a prune puts back; patches and
  /// removals are left out.
  List<Map<String, Object?>> putsInto(StudioTable table) => [
    for (final edit in edits)
      if (edit.table.name == table.name && !edit.patch && edit.isRow) ?edit.row,
  ];

  @override
  bool operator ==(Object other) =>
      other is StudioChange &&
      const ListEquality<RowEdit>().equals(other.edits, edits) &&
      const MapEquality<String, String>().equals(other.audio, audio);

  @override
  int get hashCode => const ListEquality<RowEdit>().hash(edits);

  @override
  String toString() => "StudioChange($edits)";
}

/// What writing a [StudioChange] did: the [rows] the file holds after it,
/// the change that [undo]es what it wrote, what it [skipped] since the file
/// no longer held what the change expected there, and how many rows it
/// put or removed ([count]).
@immutable
class AppliedChange {
  /// What a change did.
  const AppliedChange({
    required this.rows,
    required this.undo,
    this.skipped = StudioChange.nothing,
    this.count = 0,
  });

  /// The rows the file holds after the change, unreadable ones too.
  final StudioRows rows;

  /// What the file holds after the change as a deck plays it.
  StudioLayer get layer => rows.layer;

  /// Writes back what the change replaced, where the file still holds what
  /// the change wrote.
  final StudioChange undo;

  /// The parts of the change it did not write.
  final StudioChange skipped;

  /// How many rows it put or removed, without the conflicts it settled.
  final int count;

  /// The conflicts it settled, which [undo] opens again.
  List<StudioConflict> get settled => [
    for (final edit in undo.edits) ...edit.opens,
    for (final row in undo.putsInto(StudioTable.conflicts))
      StudioConflict.ofRow(row),
  ];
}

/// The change from one studio layer to another.
extension StudioLayerDiff on StudioLayer {
  /// The change that turns this layer into [after]: every cell and clip
  /// that differs, at its value in [after], each expecting its value here
  /// ([RowEdit.were]).
  StudioChange changeTo(StudioLayer after) {
    final before = {for (final clip in clips) clip.id: clip};
    final now = {for (final clip in after.clips) clip.id: clip};
    return StudioChange(
      [
        for (final cell in {
          ...settings.cells.keys,
          ...after.settings.cells.keys,
        })
          if (settings.cells[cell] != after.settings.cells[cell])
            RowEdit.cell(
              cell,
              after.settings.cells[cell],
              were: RowEdit.cellWas(cell, settings.cells[cell]),
            ),
        for (final id in {...before.keys, ...now.keys})
          if (!RowEdit.same(before[id]?.toRow(), now[id]?.toRow()))
            RowEdit.clip(id, now[id], were: (row: before[id]?.toRow())),
      ],
      brings: {...sounds, ...after.sounds},
    );
  }
}

/// The pin of a pick: which sound of the library a cue plays.
extension StudioLayerPins on StudioLayer {
  /// The change that pins the pick of [key] to [sound], any sound of the
  /// library, also one of no group or of another kind's: the pick row names
  /// the library's sound by its hash ([PinnedSound]), and the talk takes no
  /// copy of its row or audio. Another sound than the one before has another
  /// wave, so it drops the row's cut and plays again when it was muted; how
  /// it fits its beat ([StudioClip.fit]) stays. Where [sound] is null, it
  /// leaves the pick to the library again ([AutoSound]), removing a pick row
  /// that then changes nothing ([StudioClip.isPlain]) and that no other row
  /// would stand in for.
  ///
  /// The row it starts from is the one that plays at [key]
  /// ([PickRows.pickRowOf]): where only a row that covers it does, such as
  /// the row of a loop's beat for one of its rounds, the round gets a row
  /// of its own with that row's offset, gain and fades, so pinning or
  /// unpinning one round changes only its sound.
  ///
  /// Throws a [FormatException] when [sound] is not in the library.
  StudioChange pinning(String key, StudioSound? sound) {
    final row = clips.pickRowOf(key);
    if (sound == null) {
      if (row == null || row.sound is AutoSound) return StudioChange.nothing;
      final unpinned = row.withValues({
        ClipField.key: key,
        ..._uncut,
      }, sound: const AutoSound());
      final removes = unpinned.isPlain && clips.coveringPickRowOf(key) == null;
      return StudioChange([
        if (removes) RowEdit.clip(key, null) else _pinned(row, unpinned),
      ]);
    }
    if (!library.sounds.containsKey(sound.hash)) {
      throw FormatException("${sound.name} is no sound of the library");
    }
    final pin = PinnedSound(sound.hash);
    final pinned = switch (row) {
      null => StudioClip(track: ClipTrack.pick, key: key, sound: pin),
      final row => row.withValues({
        ClipField.key: key,
        if (row.sound != pin) ..._uncut,
        ClipField.muted: false,
      }, sound: pin),
    };
    return StudioChange([
      if (row == null) RowEdit.clip(key, pinned) else _pinned(row, pinned),
    ]);
  }

  /// The edit that has the pick of [next] play its sound, made from [row]: only
  /// the sound and what changes with it where that is its own row, so a value
  /// of it that a merge left open stays open.
  static RowEdit _pinned(StudioClip row, StudioClip next) {
    if (row.id != next.id) return RowEdit.clip(next.id, next);
    final (was, now) = (row.toRow(), next.toRow());
    return RowEdit.clipFields(next, {
      ClipField.sound,
      for (final field in ClipField.values)
        if (was[field.columnName] != now[field.columnName]) field,
    });
  }

  static const _uncut = <ClipField, Object?>{
    ClipField.cutIn: null,
    ClipField.cutOut: null,
  };

  /// The change that has the pick of the cue of [key] stay silent, or play
  /// again: a row of its own, so a mute of one round of a loop leaves the
  /// others, and no row at all once it changes nothing.
  StudioChange mutingPick(String key, {required bool muted}) {
    final row = clips.pickRowOf(key);
    if ((row?.muted ?? false) == muted) return StudioChange.nothing;
    final next =
        row?.withValues({ClipField.key: key, ClipField.muted: muted}) ??
        StudioClip(
          track: ClipTrack.pick,
          key: key,
          sound: const AutoSound(),
          muted: muted,
        );
    final removes =
        next.sound is AutoSound &&
        next.isPlain &&
        clips.coveringPickRowOf(key) == null;
    return StudioChange([RowEdit.clip(key, removes ? null : next)]);
  }

  /// Throws a [FormatException] when [clip], a pick pinned to a sound of
  /// the library, cuts it past its end or keeps nothing of it
  /// ([StudioClip.cutProblemIn]): the check of a pick's cut, made where the
  /// library is known, as a clip of a talk sound is checked when it is
  /// made.
  void checkPickCut(StudioClip clip) {
    final pinned = switch (clip.sound) {
      PinnedSound(:final hash) => library.sounds[hash],
      _ => null,
    };
    if (pinned == null) return;
    if (clip.cutProblemIn(pinned) case final problem?) {
      throw FormatException(problem);
    }
  }
}

/// The part of one change another one does not touch.
extension StudioChangeOutside on StudioChange {
  /// The edits of this change that [other] does not write: what else changed
  /// when [other] was written.
  StudioChange outside(StudioChange other) => StudioChange(
    [
      for (final edit in edits)
        if (!other.edits.any((written) => written.writes(edit.table, edit.key)))
          edit,
    ],
    audio: audio,
    brings: brings,
  );
}
