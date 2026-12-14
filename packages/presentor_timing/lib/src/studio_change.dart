import "package:collection/collection.dart";
import "package:meta/meta.dart";
import "package:presentor_timing/src/overrides.dart";
import "package:presentor_timing/src/studio_clip.dart";
import "package:presentor_timing/src/studio_setting.dart";
import "package:presentor_timing/src/studio_table.dart";

/// A conflict a git merge left in a studio file, named by where it is: the
/// [table], the primary key of its [row], and its [column], or null for a
/// conflict on the whole row.
typedef ConflictOn = ({String table, List<Object?> row, String? column});

/// What a [RowEdit] expects the file to hold where it writes: a [row], by
/// column as the file stores it, or null for no row that reads.
typedef RowWas = ({Map<String, Object?>? row});

/// One row of a table of a talk's studio file that a [StudioChange]
/// writes, described by its [table] ([StudioTable]): the row of [key] put
/// as [row], by column as the file stores it, or removed where [row] is
/// null. A [key] shorter than the table's key removes every row under it,
/// such as every setting of a stage.
///
/// An edit of [fields] writes only those columns, onto the row the file
/// holds when it writes, so what another process changed in the other
/// columns stays; with no row there it puts [row] whole. It resolves the
/// conflicts a merge left on those columns and on the whole row, and an
/// edit of every column resolves every conflict on its row.
///
/// An edit that expects what the file holds ([were]) is written only where
/// the file holds that, on [fields] when it names them, and skipped
/// otherwise: what an undo does, so it never writes over another process.
@immutable
class RowEdit {
  /// The edit that puts [row] under [key] in [table], or removes it.
  const RowEdit(this.table, this.key, this.row, {this.fields, this.were});

  /// The edit of the setting [cell] to [value], or back to its code where
  /// [value] is null. Throws a [FormatException] for a [value] its setting
  /// does not play.
  factory RowEdit.cell(StudioCell cell, Object? value, {RowWas? were}) =>
      RowEdit(
        StudioTable.settings,
        [cell.key, cell.setting.name],
        value == null ? null : _cellRow(cell, value),
        were: were,
      );

  /// The edit of the clip [id] to [clip], or its removal where [clip] is
  /// null; of only [fields] when they are given.
  factory RowEdit.clip(
    String id,
    StudioClip? clip, {
    Set<ClipField>? fields,
    RowWas? were,
  }) => RowEdit(
    StudioTable.clips,
    [id],
    clip?.toRow(),
    fields: fields?.map((field) => field.columnName).toSet(),
    were: were,
  );

  /// The edit of the sound [hash] to [sound], or its removal where [sound]
  /// is null.
  factory RowEdit.sound(String hash, StudioSound? sound, {RowWas? were}) =>
      RowEdit(StudioTable.sounds, [hash], sound?.toRow(), were: were);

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

  /// The row it puts, by column as the file stores it, or null to remove.
  final Map<String, Object?>? row;

  /// The columns it writes onto the row the file holds, or null for the
  /// whole row.
  final Set<String>? fields;

  /// What the file must hold for it to be written, or null to write it
  /// whatever the file holds.
  final RowWas? were;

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

  /// The part of [row] it writes: the columns of [fields], or all.
  Map<String, Object?>? partOf(Map<String, Object?>? row) => switch (fields) {
    _ when row == null => null,
    null => row,
    final fields => {for (final field in fields) field: row[field]},
  };

  /// The row it leaves where the file holds [held]: [row], or [held] with
  /// the columns of [fields] from [row].
  Map<String, Object?>? onto(Map<String, Object?>? held) {
    final row = this.row;
    if (row == null) return null;
    final fields = this.fields;
    if (fields == null || held == null) return row;
    return {...held, for (final field in fields) field: row[field]};
  }

  /// Whether the file, holding [held], holds what it expects.
  bool expects(Map<String, Object?>? held) {
    final were = this.were;
    if (were == null) return true;
    return _equality.equals(partOf(were.row), partOf(held));
  }

  /// Whether [a] and [b] are the same row, by column.
  static bool same(Map<String, Object?>? a, Map<String, Object?>? b) =>
      _equality.equals(a, b);

  @override
  bool operator ==(Object other) =>
      other is RowEdit &&
      other.table.name == table.name &&
      _equality.equals(other.key, key) &&
      _equality.equals(other.row, row) &&
      _equality.equals(other.fields, fields) &&
      _equality.equals(other.were?.row, were?.row) &&
      (other.were == null) == (were == null);

  @override
  int get hashCode => Object.hash(
    table.name,
    _equality.hash(key),
    _equality.hash(row),
    _equality.hash(fields),
    _equality.hash(were?.row),
  );

  @override
  String toString() =>
      "RowEdit(${table.name} ${key.join(" ")}: $row"
      "${fields == null ? "" : " on $fields"}"
      "${were == null ? "" : ", expects ${were!.row}"})";
}

/// One edit of a talk's studio file, written in one transaction, the only
/// way anything writes one: [edits], each one row of a table or the rows
/// under a key ([RowEdit]), and the conflicts of [keptConflicts] resolved
/// by keeping what the file holds. [brings] holds the sounds the clips it
/// writes play, put where the file has none of that hash, and [audio]
/// gives, by sound hash, the audio file a new sound is copied from.
///
/// A sound is removed only where no clip plays it, and skipped otherwise.
/// An edit that expects what the file holds ([RowEdit.were]) is skipped
/// where the file holds something else: the undo of a change expects what
/// the change wrote, so an undo never writes over what another process
/// changed since.
@immutable
class StudioChange {
  /// The change of [cells] to their value, or back to the code where the
  /// value is null, every setting of [unsetKeys] back to the code, [clips]
  /// by id to the clip, or removed where it is null, [sounds] by hash, put
  /// or removed, and [keptConflicts] resolved by keeping what the file
  /// holds, with the [audio] its new sounds need.
  ///
  /// A clip of an id [clipFields] names writes only those fields onto the
  /// clip the file holds. Each cell in [cellsWere] and clip in [clipsWere]
  /// is written only where the file holds the value given there, null
  /// being none.
  factory StudioChange({
    Map<StudioCell, Object?> cells = const {},
    Set<String> unsetKeys = const {},
    Map<String, StudioClip?> clips = const {},
    Map<String, Set<ClipField>> clipFields = const {},
    Map<String, StudioSound?> sounds = const {},
    List<ConflictOn> keptConflicts = const [],
    Map<String, String> audio = const {},
    Map<StudioCell, Object?> cellsWere = const {},
    Map<String, StudioClip?> clipsWere = const {},
  }) => StudioChange.of(
    [
      for (final MapEntry(key: cell, :value) in cells.entries)
        RowEdit.cell(
          cell,
          value,
          were: cellsWere.containsKey(cell)
              ? (row: _cellRowOf(cell, cellsWere[cell]))
              : null,
        ),
      for (final key in unsetKeys) RowEdit(StudioTable.settings, [key], null),
      for (final MapEntry(key: id, value: clip) in clips.entries)
        RowEdit.clip(
          id,
          clip,
          fields: clipFields[id],
          were: clipsWere.containsKey(id)
              ? (row: clipsWere[id]?.toRow())
              : null,
        ),
      for (final MapEntry(key: hash, value: sound) in sounds.entries)
        RowEdit.sound(hash, sound),
    ],
    keptConflicts: keptConflicts,
    audio: audio,
    brings: {
      for (final clip in [...clips.values, ...clipsWere.values].nonNulls)
        clip.sound.hash: clip.sound,
    },
  );

  /// The change of [edits], [keptConflicts], and the sounds and audio they
  /// need ([brings], [audio]).
  const StudioChange.of(
    this.edits, {
    this.keptConflicts = const [],
    this.audio = const {},
    this.brings = const {},
  });

  /// The change that changes nothing.
  static const nothing = StudioChange.of([]);

  static Map<String, Object?>? _cellRowOf(StudioCell cell, Object? value) =>
      value == null ? null : RowEdit._cellRow(cell, value);

  /// The rows it writes, in order.
  final List<RowEdit> edits;

  /// The conflicts to resolve by keeping what the file holds, our side; a
  /// conflict the file does not hold is skipped.
  final List<ConflictOn> keptConflicts;

  /// The audio file of each new sound, by its hash.
  final Map<String, String> audio;

  /// The sounds the clips it writes or expects play, by hash.
  final Map<String, StudioSound> brings;

  /// Whether the change changes nothing.
  bool get isEmpty => edits.isEmpty && keptConflicts.isEmpty;

  Iterable<RowEdit> _rowsOf(StudioTable table) =>
      edits.where((edit) => edit.table.name == table.name && edit.isRow);

  /// The settings it writes, by cell; null unsets one.
  Map<StudioCell, Object?> get cells => {
    for (final edit in _rowsOf(StudioTable.settings))
      ?_cellOf(edit.key): _valueOf(edit.row),
  };

  /// What the file must hold for a cell of [cells] to be written, for the
  /// cells that expect a value; null is a cell the file does not set.
  Map<StudioCell, Object?> get cellsWere => {
    for (final edit in _rowsOf(StudioTable.settings))
      if (edit.were case final were?) ?_cellOf(edit.key): _valueOf(were.row),
  };

  /// The keys whose every setting it puts back to the code.
  Set<String> get unsetKeys => {
    for (final edit in edits)
      if (edit.table.name == StudioTable.settings.name && !edit.isRow)
        "${edit.key.first}",
  };

  /// The clips it writes, by id, each as it writes it whole; null removes
  /// one.
  Map<String, StudioClip?> get clips => {
    for (final edit in _rowsOf(StudioTable.clips))
      "${edit.key.first}": _clipOf(edit.row),
  };

  /// What the file must hold for a clip of [clips] to be written, for the
  /// clips that expect one; null is no clip that reads.
  Map<String, StudioClip?> get clipsWere => {
    for (final edit in _rowsOf(StudioTable.clips))
      if (edit.were case final were?) "${edit.key.first}": _clipOf(were.row),
  };

  /// The sounds it writes, by hash; null removes one.
  Map<String, StudioSound?> get sounds => {
    for (final edit in _rowsOf(StudioTable.sounds))
      "${edit.key.first}": switch (edit.row) {
        null => null,
        final row => StudioSound.ofRow(row),
      },
  };

  static StudioCell? _cellOf(List<Object?> key) =>
      StudioSetting.named("${key.last}")?.on("${key.first}");

  static Object? _valueOf(Map<String, Object?>? row) => switch (row) {
    null => null,
    final row => StudioTable.settings.valuesOf(row)[SettingField.value],
  };

  StudioClip? _clipOf(Map<String, Object?>? row) =>
      row == null ? null : StudioClip.ofRow(row, brings);

  @override
  bool operator ==(Object other) =>
      other is StudioChange &&
      const ListEquality<RowEdit>().equals(other.edits, edits) &&
      const DeepCollectionEquality().equals(
        other.keptConflicts,
        keptConflicts,
      ) &&
      const MapEquality<String, String>().equals(other.audio, audio);

  @override
  int get hashCode => Object.hash(
    const ListEquality<RowEdit>().hash(edits),
    const DeepCollectionEquality().hash(keptConflicts),
  );

  @override
  String toString() => "StudioChange($edits, kept $keptConflicts)";
}

/// What writing a [StudioChange] did: the [layer] the file holds after it,
/// the change that [undo]es what it wrote, what it [skipped] since the file
/// no longer held what the change expected there, and how many [rows] it
/// put or removed.
@immutable
class AppliedChange {
  /// What a change did.
  const AppliedChange({
    required this.layer,
    required this.undo,
    this.skipped = StudioChange.nothing,
    this.rows = 0,
  });

  /// The layer the file holds after the change.
  final StudioLayer layer;

  /// Writes back what the change replaced, where the file still holds what
  /// the change wrote.
  final StudioChange undo;

  /// The parts of the change it did not write.
  final StudioChange skipped;

  /// How many rows of settings, clips and sounds it put or removed.
  final int rows;
}

/// The change from one studio layer to another, and a change played on a
/// layer.
extension StudioLayerDiff on StudioLayer {
  /// The change that turns this layer into [after]: every cell and clip
  /// that differs, at its value in [after], each expecting its value here
  /// ([RowEdit.were]).
  StudioChange changeTo(StudioLayer after) {
    final before = {for (final clip in clips) clip.id: clip};
    final now = {for (final clip in after.clips) clip.id: clip};
    return StudioChange.of(
      [
        for (final cell in {
          ...settings.cells.keys,
          ...after.settings.cells.keys,
        })
          if (settings.cells[cell] != after.settings.cells[cell])
            RowEdit.cell(
              cell,
              after.settings.cells[cell],
              were: (row: StudioChange._cellRowOf(cell, settings.cells[cell])),
            ),
        for (final id in {...before.keys, ...now.keys})
          if (before[id] != now[id])
            RowEdit.clip(id, now[id], were: (row: before[id]?.toRow())),
      ],
      brings: {...sounds, ...after.sounds},
    );
  }

  /// This layer with [change] written, as the file would hold it after,
  /// where the change holds: what the studio shows of an edit until the
  /// file gives its layer back. Expectations are not checked, sounds and
  /// conflicts are left out, and a clip that would not read is left as it
  /// was.
  StudioLayer withChange(StudioChange change) {
    final cells = {...settings.cells};
    final clips = {for (final clip in this.clips) clip.id: clip};
    final sounds = {...this.sounds, ...change.brings};
    for (final edit in change.edits) {
      if (edit.table.name == StudioTable.settings.name) {
        cells.removeWhere(
          (cell, _) =>
              edit.writes(StudioTable.settings, [cell.key, cell.setting.name]),
        );
        if (edit.row != null) {
          if (StudioChange._cellOf(edit.key) case final cell?) {
            cells[cell] = StudioChange._valueOf(edit.row)!;
          }
        }
        continue;
      }
      if (edit.table.name != StudioTable.clips.name || !edit.isRow) continue;
      final id = "${edit.key.first}";
      final row = edit.onto(clips[id]?.toRow());
      if (row == null) {
        clips.remove(id);
        continue;
      }
      try {
        clips[id] = StudioClip.ofRow(row, sounds);
      } on FormatException {
        continue;
      }
    }
    return StudioLayer(Overrides(cells), [
      for (final id in clips.keys.sorted()) clips[id]!,
    ]);
  }
}

/// The part of one change another one does not touch.
extension StudioChangeOutside on StudioChange {
  /// The edits of this change that [other] does not write, and the
  /// conflicts it does not keep: what else changed when [other] was
  /// written.
  StudioChange outside(StudioChange other) => StudioChange.of(
    [
      for (final edit in edits)
        if (!other.edits.any((written) => written.writes(edit.table, edit.key)))
          edit,
    ],
    keptConflicts: [
      for (final conflict in keptConflicts)
        if (!other.keptConflicts.any(conflict.same)) conflict,
    ],
    audio: audio,
    brings: brings,
  );
}

/// Whether two conflicts name one spot.
extension ConflictOnSpot on ConflictOn {
  /// Whether this names the same conflict as [other].
  bool same(ConflictOn other) =>
      table == other.table &&
      column == other.column &&
      const ListEquality<Object?>().equals(row, other.row);
}
