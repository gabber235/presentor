import "dart:convert";
import "dart:typed_data";

import "package:collection/collection.dart";
import "package:meta/meta.dart";
import "package:presentor_timing/src/studio_change.dart";
import "package:presentor_timing/src/studio_rows.dart";
import "package:presentor_timing/src/studio_table.dart";

/// What a [StudioConflict] is on.
enum ConflictShape {
  /// One value of a row: the [StudioConflict.column] of the row
  /// [StudioConflict.key].
  cell,

  /// A whole row, which one side removed and the other changed, or both
  /// added differently: its values by column, or null where a side has no
  /// row.
  row,
}

/// A value or a row of a studio file that two sides changed differently, the
/// branches of a git merge or two people who changed the file at the same time
/// ([RowEdit.seen]), with every version of it that is still open
/// ([versions]). The file holds [ours], or what was written over it since
/// ([StudioConflictSettling.heldIn]).
///
/// A version leaves it only because someone chose about it
/// ([RowEdit.settles]), here or on a branch that is merged ([Versions.meet]):
/// a plain edit and a later merge leave every version there is.
///
/// It names its [table], the primary key of its row ([key]) and its
/// [column], and holds the values of each side as the file stores them:
/// a cell's value, or a row's values by column. How one reads comes from the
/// description of its table ([StudioConflictView]).
@immutable
class StudioConflict {
  /// Creates the conflict on [column] of the row [key] of [table], with the
  /// [base], [ours] and [theirs] values and [more] of them from later merges,
  /// each null where that side has no row; without a [column] the conflict is
  /// on the whole row.
  const StudioConflict({
    required this.table,
    required this.key,
    required this.base,
    required this.ours,
    required this.theirs,
    this.more = const [],
    this.column,
  });

  /// The conflict between [versions], two or more that differ, of which the
  /// file holds the first.
  StudioConflict.between(
    List<Object?> versions, {
    required this.table,
    required this.key,
    required this.base,
    this.column,
  }) : ours = versions[0],
       theirs = versions[1],
       more = versions.sublist(2);

  /// The conflict a row of the conflicts table stores ([toRow]).
  ///
  /// Throws a [FormatException] for a row [toRow] does not write.
  factory StudioConflict.ofRow(Map<String, Object?> row) {
    final table = row[ConflictField.table.columnName];
    final key = row[ConflictField.row.columnName];
    final column = row[ConflictField.column.columnName];
    if (table is! String || key is! String || column is! String) {
      throw const FormatException("it does not name a table, row and column");
    }
    Object? side(Object? stored) => column.isEmpty && stored is String
        ? _decoded<Map<String, Object?>>(stored)
        : stored;
    return StudioConflict(
      table: table,
      key: _decoded<List<Object?>>(key),
      column: column.isEmpty ? null : column,
      base: side(row[ConflictField.base.columnName]),
      ours: side(row[ConflictField.ours.columnName]),
      theirs: side(row[ConflictField.theirs.columnName]),
      more: switch (row[ConflictField.more.columnName]) {
        null => const [],
        final stored => _decoded<List<Object?>>("$stored"),
      },
    );
  }

  static T _decoded<T>(String stored) {
    final Object? value;
    try {
      value = jsonDecode(stored);
    } on FormatException {
      throw FormatException('"$stored" is no JSON');
    }
    if (value is T) return value;
    throw FormatException('"$stored" is no row or key of one');
  }

  /// How a side without the row reads to people.
  static const absent = "(none)";

  /// The table it is on.
  final String table;

  /// The values of the primary key of the row, in the order of the key's
  /// columns, such as `["tick"]` for a clip.
  final List<Object?> key;

  /// The column, or null for a conflict on the whole row.
  final String? column;

  /// The value in the merge base, or null without a row.
  final Object? base;

  /// Our value, which the file held after the merge, or null without a row.
  final Object? ours;

  /// Their value, or null without a row.
  final Object? theirs;

  /// The versions later merges added to these.
  final List<Object?> more;

  /// Every version still open, [ours] first.
  List<Object?> get versions => [ours, theirs, ...more];

  /// Every version but [ours].
  List<Object?> get others => [theirs, ...more];

  /// What the conflict is on.
  ConflictShape get shape =>
      column == null ? ConflictShape.row : ConflictShape.cell;

  /// The row of the conflicts table that stores it, by column: its row key
  /// as JSON, its column (empty for a row), and a row's values as JSON.
  Map<String, Object?> toRow() {
    Object? stored(Object? value) => shape == ConflictShape.row
        ? value == null
              ? null
              : jsonEncode(_jsonable(value))
        : value;
    return {
      ConflictField.table.columnName: table,
      ConflictField.row.columnName: jsonEncode(_jsonable(key)),
      ConflictField.column.columnName: column ?? "",
      ConflictField.base.columnName: stored(base),
      ConflictField.ours.columnName: stored(ours),
      ConflictField.theirs.columnName: stored(theirs),
      ConflictField.more.columnName: more.isEmpty
          ? null
          : jsonEncode(_jsonable(more)),
    };
  }

  /// The conflict as JSON: its table, row key and column, and the value of
  /// each side, a row as an object by column, with those of later merges as
  /// `more`.
  Map<String, Object?> toJson() => {
    "table": table,
    "key": _jsonable(key),
    "column": column,
    "base": _jsonable(base),
    "ours": _jsonable(ours),
    "theirs": _jsonable(theirs),
    if (more.isNotEmpty) "more": _jsonable(more),
  };

  static Object? _jsonable(Object? value) => switch (value) {
    final Uint8List bytes => [...bytes],
    final Map<String, Object?> row => {
      for (final MapEntry(:key, :value) in row.entries) key: _jsonable(value),
    },
    final List<Object?> list => [for (final item in list) _jsonable(item)],
    _ => value,
  };

  static const _equality = DeepCollectionEquality();

  @override
  bool operator ==(Object other) =>
      other is StudioConflict &&
      other.table == table &&
      _equality.equals(other.key, key) &&
      other.column == column &&
      _equality.equals(other.base, base) &&
      _equality.equals(other.ours, ours) &&
      _equality.equals(other.theirs, theirs) &&
      _equality.equals(other.more, more);

  @override
  int get hashCode => Object.hash(
    table,
    _equality.hash(key),
    column,
    _equality.hash(base),
    _equality.hash(ours),
    _equality.hash(theirs),
    _equality.hash(more),
  );

  @override
  String toString() =>
      "StudioConflict($table $key ${column ?? "(row)"}: base "
      "$base, ours $ours, theirs $theirs"
      "${more.isEmpty ? "" : ", more $more"})";
}

/// How a [StudioConflict] reads to people, from the description of the
/// table it is on ([StudioTable]).
extension StudioConflictView on StudioConflict {
  /// The description of the table it is on, or null for a table no
  /// description has.
  StudioTable? get described => StudioTable.called(table);

  /// What it is on, such as `Launch/intro  hold` or `clips tick  gain`.
  String get label => switch (described) {
    final table? => table.label(key, column),
    null => "$table ${key.join(" ")}${column == null ? "" : "  $column"}",
  };

  /// [side], one of its values, as people read it: a value as it is
  /// written, a row as the words that write it, or what the file stores;
  /// [StudioConflict.absent] where the side has none.
  String show(Object? side) {
    if (side == null) return StudioConflict.absent;
    if (described?.showSide(key, column, side) case final shown?) {
      return shown;
    }
    return switch (side) {
      final Map<String, Object?> row => [
        for (final MapEntry(:key, :value) in row.entries) "$key=$value",
      ].join(" "),
      _ => "$side",
    };
  }
}

/// Settling a [StudioConflict]: the one rule of what choosing a version of it
/// writes, for Studio and for `presentor studio`.
extension StudioConflictSettling on StudioConflict {
  /// The key of its row in the conflicts table.
  List<Object?> get spot => StudioTable.conflicts.keyOf(toRow());

  /// Whether it is on the same value or row as [other].
  bool isWith(StudioConflict other) =>
      table == other.table && column == other.column && _same(key, other.key);

  /// The sounds its versions name, which stay while one can be chosen.
  Set<String> get sounds => {
    for (final hash in StudioRows({
      StudioTable.conflicts.name: [toRow()],
    }).named(StudioTable.sounds))
      if (hash is String) hash,
  };

  /// What [rows], those of the file it is in, hold where it is: a value, or a
  /// row by column, or null without one.
  Object? heldIn(StudioRows rows) {
    final table = described;
    if (table == null) return null;
    final row = rows.under(table, key).firstOrNull;
    return column == null ? row : row?[column];
  }

  /// The change that keeps what [rows] hold and settles it, where the file
  /// still holds that.
  StudioChange keepingIn(StudioRows rows) {
    final table = described;
    final held = table == null ? null : rows.held(table, key);
    if (table == null || held == null && rows.holds(table, key)) {
      return StudioChange([
        RowEdit(StudioTable.conflicts, spot, null, were: (row: toRow())),
      ]);
    }
    if (held == null || column == null) {
      return StudioChange([
        RowEdit(table, key, held, were: (row: held), settles: [this]),
      ]);
    }
    final value = {column!: held[column]};
    return StudioChange([
      RowEdit.patch(table, key, value, were: (row: value), settles: [this]),
    ]);
  }

  /// The change that has the file with [rows] hold [side], one of the versions
  /// of it, and settles it, where the file still holds what [rows] do. A clip
  /// that goes leaves those that follow it where they are
  /// ([StudioChange.removeClips]), where they still are, and settles what else is open on it
  /// ([StudioRows.endedBy]).
  ///
  /// Throws a [FormatException] when the file cannot hold [side], such as a
  /// value of a clip that was removed since.
  StudioChange taking(Object? side, {required StudioRows rows}) {
    final change = StudioChange(_edits(side, rows), whole: true);
    if (rows.apply(change).skipped.isEmpty) return change;
    throw const FormatException("It no longer matches the saved data.");
  }

  List<RowEdit> _edits(Object? side, StudioRows rows) {
    final table = described;
    if (table == null) {
      throw FormatException('The studio file has no "${this.table}" table.');
    }
    final held = rows.held(table, key);
    if (column case final column?) {
      if (held != null) {
        return [
          RowEdit.patch(
            table,
            key,
            {column: side},
            were: (row: {column: held[column]}),
            settles: [this],
          ),
        ];
      }
      return [_whole(rowWith(side), rows)];
    }
    if (side is Map<String, Object?>) return [_whole(side, rows)];
    final removal = table.name == StudioTable.clips.name
        ? StudioChange.removeClips(rows.layer.clips, {"${key.first}"})
        : StudioChange([RowEdit(table, key, null)]);
    return [
      for (final edit in removal.edits)
        if (edit.row case final follower?)
          RowEdit.patch(
            table,
            edit.key,
            follower,
            were: (
              row: {
                for (final column in follower.keys)
                  column: rows.held(table, edit.key)?[column],
              },
            ),
          )
        else
          RowEdit(
            table,
            key,
            null,
            were: (row: held),
            settles: rows.endedBy(edit),
          ),
    ];
  }

  RowEdit _whole(Map<String, Object?> row, StudioRows rows) {
    final table = described!;
    if (rows.unreadable(table, row) case final why?) {
      throw FormatException(
        column == null
            ? why
            : switch (table) {
                StudioTable.clips => "The clip was removed.",
                StudioTable.notes => "The note was removed.",
                _ => "The item was removed.",
              },
      );
    }
    return RowEdit(
      table,
      key,
      row,
      were: (row: rows.held(table, key)),
      settles: [this],
    );
  }

  /// The row of its key with only [value] in its [column].
  Map<String, Object?> rowWith(Object? value) => {
    for (final (index, field) in described!.keys.indexed)
      field.columnName: key[index],
    ?column: value,
  };
}

/// What one side of a merge holds of a value or of a row: the [value] in use,
/// and every version that is [open], none where it is settled.
@immutable
class Versions {
  /// The [value] in use, with the versions that are [open].
  const Versions(this.value, {this.open = const [], this.isTouched = false});

  /// What [ours] and [theirs], both from [base], hold together: the one rule
  /// of a merge of a value and of what is open on it.
  ///
  /// What only one side changed is taken from it. Otherwise it is what each
  /// side set or chose, with every version open on a side, but for one that
  /// was open in [base] and that the other side chose against. A side chose
  /// once a version of [base] is open there no more, also where another choice
  /// opened since. More than one is left open, with ours in use where that is
  /// one of them. A version [unknown] says is none, such as a mark in place of
  /// a value, is left out.
  factory Versions.meet(
    Versions base,
    Versions ours,
    Versions theirs, {
    bool Function(Object? version)? unknown,
  }) {
    bool isUnknown(Object? version) => unknown?.call(version) ?? false;
    if (ours.sameAs(theirs) || theirs.sameAs(base)) return ours;
    if (ours.sameAs(base)) return theirs;
    final versions = [
      for (final (side, other) in [(ours, theirs), (theirs, ours)]) ...[
        if (side._isSetSince(base, isUnknown)) side.value,
        ...side._openAgainst(other, base),
      ],
    ].distinct.whereNot(isUnknown).toList();
    if (versions.isEmpty) return ours;
    final value = versions.holds(ours.value) || !versions.holds(theirs.value)
        ? ours.value
        : theirs.value;
    if (versions.length == 1) return Versions(versions.single);
    final met = Versions(value, open: [value, ...versions].distinct);
    return ours.sameAs(met) ? ours : met;
  }

  /// The value in use.
  final Object? value;

  /// The versions to choose from, none where nothing is left to choose.
  final List<Object?> open;

  /// Whether other versions are open on a part of the value than in the merge
  /// base, such as on one value of a row: it is set then, also where someone
  /// chose what there was, or where a merge left more to choose.
  final bool isTouched;

  /// Whether it holds [version], in use or to choose.
  bool has(Object? version) => _same(value, version) || open.holds(version);

  /// Whether it holds the same as [other], in any order.
  bool sameAs(Versions other) =>
      _same(value, other.value) &&
      isTouched == other.isTouched &&
      open.length == other.open.length &&
      open.every(other.open.holds);

  /// The versions open on [ours] or [theirs], both from [base], that neither
  /// chose against.
  static List<Object?> openOn(Versions base, Versions ours, Versions theirs) =>
      [
        ...ours._openAgainst(theirs, base),
        ...theirs._openAgainst(ours, base),
      ].distinct;

  bool _isSetSince(Versions base, bool Function(Object? version) unknown) {
    if (isTouched || open.isEmpty && base.open.isNotEmpty) return true;
    final isChosen = base.open.whereNot(unknown).any((it) => !open.holds(it));
    if (isChosen) return true;
    if (unknown(base.value)) return open.isEmpty || !base.open.holds(value);
    return !_same(value, base.value);
  }

  List<Object?> _openAgainst(Versions other, Versions base) => [
    for (final version in open)
      if (other.has(version) || !base.open.holds(version)) version,
  ];

  @override
  String toString() => "Versions($value, open $open)";
}

bool _same(Object? a, Object? b) => StudioConflict._equality.equals(a, b);

/// What is still open to choose, as whoever makes a film hears it.
extension OpenChoices on Iterable<StudioConflict> {
  /// How many choices are open and what a film does about them, or null when
  /// none is.
  String? get filmNote => switch (length) {
    0 => null,
    1 => "1 choice left in this talk. The video uses the current version.",
    final count =>
      "$count choices left in this talk. The video uses the current versions.",
  };
}

/// The versions of a value or a row in a list.
extension DistinctVersions on List<Object?> {
  /// Whether [version] is one of these.
  bool holds(Object? version) => any((one) => _same(one, version));

  /// These, each once.
  List<Object?> get distinct {
    final found = <Object?>[];
    for (final version in this) {
      if (!found.holds(version)) found.add(version);
    }
    return found;
  }
}
