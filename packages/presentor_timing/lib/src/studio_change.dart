import "package:collection/collection.dart";
import "package:meta/meta.dart";
import "package:presentor_timing/src/studio_clip.dart";
import "package:presentor_timing/src/studio_setting.dart";
import "package:presentor_timing/src/studio_table.dart";

/// A conflict a git merge left in a studio file, named by where it is: the
/// [table], the primary key of its [row], and its [column], or null for a
/// conflict on the whole row.
typedef ConflictOn = ({String table, List<Object?> row, String? column});

/// One edit of a talk's studio file, written in one transaction, the only
/// way anything writes one: [cells] to their value, or back to the code
/// where the value is null, every setting of [unsetKeys] back to the code,
/// [clips] by id to the clip, or removed where it is null, [sounds] by
/// hash, put or removed, and the conflicts of [keptConflicts] resolved by
/// keeping what the file holds. [audio] gives, by sound hash, the audio
/// file a new sound of a clip is copied from.
///
/// Every cell, clip and sound it writes resolves the conflicts a merge
/// left on it, also when the file already holds that value; a clip
/// resolves only those on the fields [clipFields] names for its id, and on
/// the whole row, when its id is named there.
///
/// A change can hold only where the file still holds what it expects:
/// [cellsWere] and [clipsWere] name, for some of its cells and clips, the
/// value the file must hold for that one to be written. The undo of a
/// change expects what the change wrote, so an undo never writes over what
/// another process changed since. A [whole] change is written whole or not
/// at all: when one part would be skipped, nothing is written.
@immutable
class StudioChange {
  /// Creates a change of [cells], [unsetKeys], [clips], [sounds],
  /// [keptConflicts] and the [audio] they need, each cell in [cellsWere]
  /// and clip in [clipsWere] written only where the file holds the value
  /// given there.
  const StudioChange({
    this.cells = const {},
    this.unsetKeys = const {},
    this.clips = const {},
    this.clipFields = const {},
    this.sounds = const {},
    this.keptConflicts = const [],
    this.audio = const {},
    this.cellsWere = const {},
    this.clipsWere = const {},
    this.whole = false,
  });

  /// The settings to write, by cell; a null value unsets the cell.
  final Map<StudioCell, Object?> cells;

  /// The keys whose every setting goes back to the code, also a setting
  /// this Presentor does not know.
  final Set<String> unsetKeys;

  /// The clips to write, by id; a null clip removes it, and every conflict
  /// on it, also when only conflicts or a row that does not read are left.
  final Map<String, StudioClip?> clips;

  /// For the ids named, the fields of the clip whose conflicts its write
  /// resolves; a clip of an id not named resolves those on every field.
  final Map<String, Set<ClipField>> clipFields;

  /// The sounds to write, by hash; a null sound removes it, only where no
  /// clip plays it, and is skipped otherwise. A clip brings its own sound,
  /// so a sound is named here only to remove it, or to put one back.
  final Map<String, StudioSound?> sounds;

  /// The conflicts to resolve by keeping what the file holds, our side; a
  /// conflict the file does not hold is skipped.
  final List<ConflictOn> keptConflicts;

  /// The audio file of each new sound, by its hash.
  final Map<String, String> audio;

  /// What the file must hold for a cell of [cells] to be written, for the
  /// cells named; null is a cell the file does not set.
  final Map<StudioCell, Object?> cellsWere;

  /// What the file must hold for a clip of [clips] to be written, for the
  /// ids named; null is an id the file has no clip of that reads.
  final Map<String, StudioClip?> clipsWere;

  /// Whether the change is written whole or not at all.
  final bool whole;

  /// Whether the change changes nothing.
  bool get isEmpty =>
      cells.isEmpty &&
      unsetKeys.isEmpty &&
      clips.isEmpty &&
      sounds.isEmpty &&
      keptConflicts.isEmpty;
}

/// Which write of a studio file something was read at: the [file], by its
/// inode, and how many writes it has seen ([writes], the change counter
/// SQLite keeps in the file). A later write of the same file has more; a
/// file git put in its place is another [file].
@immutable
class StudioVersion {
  /// The version after [writes] writes of [file].
  const StudioVersion(this.file, this.writes);

  /// The file, by its inode, or null where its inode cannot be read.
  final int? file;

  /// How many writes the file has seen.
  final int writes;

  /// Whether this version may be newer than [other]: a later write of the
  /// same file, or another file. Null, no version, is the oldest.
  bool isAfter(StudioVersion? other) =>
      other == null || file != other.file || writes > other.writes;

  @override
  bool operator ==(Object other) =>
      other is StudioVersion && other.file == file && other.writes == writes;

  @override
  int get hashCode => Object.hash(file, writes);

  @override
  String toString() => "StudioVersion($file, $writes)";
}

/// A studio [layer] as its file held it at [version], or with no version
/// for a layer no file gave, such as the one a build carries.
@immutable
class StudioSnapshot {
  /// The [layer] the file held at [version].
  const StudioSnapshot(this.layer, {this.version});

  /// The snapshot of no studio file.
  static final none = StudioSnapshot(StudioLayer.none);

  /// What the file gives a deck.
  final StudioLayer layer;

  /// Which write of the file [layer] was read at, or null.
  final StudioVersion? version;

  @override
  bool operator ==(Object other) =>
      other is StudioSnapshot &&
      other.layer == layer &&
      other.version == version;

  @override
  int get hashCode => Object.hash(layer, version);
}

/// What writing a [StudioChange] did: the [layer] the file holds after it,
/// at [version], the change that [undo]es what it wrote, what it [skipped]
/// since the file no longer held what the change expected there, and how
/// many [rows] it put or removed.
@immutable
class AppliedChange {
  /// What a change did.
  const AppliedChange({
    required this.layer,
    required this.undo,
    this.version,
    this.skipped = const StudioChange(),
    this.rows = 0,
  });

  /// The layer the file holds after the change.
  final StudioLayer layer;

  /// Which write of the file [layer] was read at.
  final StudioVersion? version;

  /// Writes back what the change replaced, where the file still holds what
  /// the change wrote.
  final StudioChange undo;

  /// The parts of the change it did not write.
  final StudioChange skipped;

  /// How many rows of settings, clips and sounds it put or removed.
  final int rows;

  /// [layer] at [version].
  StudioSnapshot get snapshot => StudioSnapshot(layer, version: version);
}

/// The change from one studio layer to another.
extension StudioLayerDiff on StudioLayer {
  /// The change that turns this layer into [after]: every cell and clip
  /// that differs, at its value in [after], each expecting its value here
  /// ([StudioChange.cellsWere], [StudioChange.clipsWere]).
  StudioChange changeTo(StudioLayer after) {
    final cells = <StudioCell, Object?>{};
    final cellsWere = <StudioCell, Object?>{};
    for (final cell in {...settings.cells.keys, ...after.settings.cells.keys}) {
      final was = settings.cells[cell];
      final now = after.settings.cells[cell];
      if (was == now) continue;
      cells[cell] = now;
      cellsWere[cell] = was;
    }
    final before = {for (final clip in clips) clip.id: clip};
    final now = {for (final clip in after.clips) clip.id: clip};
    final changed = <String, StudioClip?>{};
    final clipsWere = <String, StudioClip?>{};
    for (final id in {...before.keys, ...now.keys}) {
      if (before[id] == now[id]) continue;
      changed[id] = now[id];
      clipsWere[id] = before[id];
    }
    return StudioChange(
      cells: cells,
      clips: changed,
      cellsWere: cellsWere,
      clipsWere: clipsWere,
    );
  }
}

/// The part of one change another one does not touch.
extension StudioChangeOutside on StudioChange {
  /// The cells and clips of this change that [other] does not write, with
  /// what they were: what else changed when [other] was written.
  StudioChange outside(StudioChange other) {
    bool touches(StudioCell cell) =>
        other.cells.containsKey(cell) || other.unsetKeys.contains(cell.key);
    return StudioChange(
      cells: {
        for (final MapEntry(:key, :value) in cells.entries)
          if (!touches(key)) key: value,
      },
      clips: {
        for (final MapEntry(:key, :value) in clips.entries)
          if (!other.clips.containsKey(key)) key: value,
      },
      cellsWere: {
        for (final MapEntry(:key, :value) in cellsWere.entries)
          if (!touches(key)) key: value,
      },
      clipsWere: {
        for (final MapEntry(:key, :value) in clipsWere.entries)
          if (!other.clips.containsKey(key)) key: value,
      },
    );
  }
}

/// Whether two conflicts name one spot.
extension ConflictOnSpot on ConflictOn {
  /// Whether this names the same conflict as [other].
  bool same(ConflictOn other) =>
      table == other.table &&
      column == other.column &&
      const ListEquality<Object?>().equals(row, other.row);
}
