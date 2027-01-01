import "package:collection/collection.dart";
import "package:meta/meta.dart";
import "package:presentor_timing/src/studio_conflict.dart";
import "package:presentor_timing/src/studio_table.dart";

/// What one side holds of one row of a studio file: its values by column, or
/// null without the row, and what is open to choose on it ([StudioConflict]),
/// by the column that is on, empty for the whole row.
///
/// [RowVersions.meet] is the one rule of what two sides make of a row they
/// both had: the branches of a git merge, and two people who change the same
/// file at the same time.
@immutable
class RowVersions {
  /// What a side holds of a row of [table].
  const RowVersions(this.table, this.row, this.open);

  /// What [ours] and [theirs], both from [base], hold together.
  ///
  /// What only one of them changed is taken from it, column by column. Where
  /// both changed a value the row holds ours, and every version is open to
  /// choose ([Versions.meet]). Where one of them has no row, or has the row
  /// open as a whole, it is one thing to choose ([RowVersions.meetWhole]). A
  /// version [unknown] says is none is left out.
  factory RowVersions.meet(
    RowVersions base,
    RowVersions ours,
    RowVersions theirs, {
    bool Function(Object? version)? unknown,
  }) {
    if (ours.sameAs(theirs) || theirs.sameAs(base)) return ours;
    if (ours.sameAs(base)) return theirs;
    if (base.isWhole || ours.isWhole || theirs.isWhole) {
      return RowVersions.meetWhole(base, ours, theirs, unknown: unknown);
    }
    final row = <String, Object?>{};
    final open = <String, StudioConflict>{};
    for (final StudioColumn(columnName: name) in ours.table.columns) {
      final met = Versions.meet(
        base.at(name),
        ours.at(name),
        theirs.at(name),
        unknown: unknown,
      );
      row[name] = met.value;
      if (_opened(name, met, base, ours, theirs, unknown) case final left?) {
        open[name] = left;
      }
    }
    return RowVersions(ours.table, row, open);
  }

  /// What [ours] and [theirs], both from [base], hold together of the row as
  /// one thing to choose, since a side has no row, has the whole row open, or
  /// their values do not go together. What is open on one of its values stays
  /// open beside it, without what the other side chose against.
  factory RowVersions.meetWhole(
    RowVersions base,
    RowVersions ours,
    RowVersions theirs, {
    bool Function(Object? version)? unknown,
  }) {
    final table = ours.table;
    final met = Versions.meet(
      base._folded.whole,
      ours._folded._wholeSince(base._folded),
      theirs._folded._wholeSince(base._folded),
      unknown: unknown,
    );
    final row = met.value as Map<String, Object?>?;
    final rows = [
      met.value,
      ...met.open,
    ].whereType<Map<String, Object?>>().toList();
    final open = <String, StudioConflict>{
      "": ?_opened("", met, base, ours, theirs, unknown),
    };
    for (final name in {...ours.open.keys, ...theirs.open.keys}) {
      if (name.isEmpty || name == table.only?.columnName) continue;
      final left = Versions.openOn(
        base.at(name),
        ours.at(name),
        theirs.at(name),
      );
      final held = row?[name];
      final inRows = [for (final row in rows) row[name]];
      if (left.length < 2 && left.every(inRows.holds)) continue;
      final inUse = row != null || inRows.isEmpty ? [held] : inRows;
      final versions = Versions(
        held,
        open: [
          for (final version in inUse)
            if (left.length == 1 || left.holds(version)) version,
          ...left,
        ].distinct,
      );
      if (_opened(name, versions, base, ours, theirs, unknown)
          case final left?) {
        open[name] = left;
      }
    }
    return RowVersions(table, row, open);
  }

  /// What is left to choose of [name] once it is [met], as ours has it where
  /// that is the same.
  static StudioConflict? _opened(
    String name,
    Versions met,
    RowVersions base,
    RowVersions ours,
    RowVersions theirs,
    bool Function(Object? version)? unknown,
  ) {
    if (met.open.isEmpty) return null;
    final known = ours.open[name];
    if (known != null &&
        met.sameAs(name.isEmpty ? ours.whole : ours.at(name))) {
      return known;
    }
    final before = name.isEmpty ? base.row : base.row?[name];
    return StudioConflict.between(
      met.open,
      table: ours.table.name,
      key: ours._key ?? theirs._key ?? base._key ?? const [],
      column: name.isEmpty ? null : name,
      base: switch (known ?? theirs.open[name]) {
        final conflict? => conflict.base,
        null when unknown?.call(before) ?? false => null,
        null => before,
      },
    );
  }

  /// The table the row is of.
  final StudioTable table;

  /// Its values by column, as the file stores them, or null without the row.
  final Map<String, Object?>? row;

  /// What is open to choose on it, by column, empty for the whole row.
  final Map<String, StudioConflict> open;

  /// Whether it can only be chosen as a whole.
  bool get isWhole => row == null || open.containsKey("");

  /// What it holds of the whole row.
  Versions get whole => Versions(row, open: open[""]?.versions ?? const []);

  /// What it holds of [column].
  Versions at(String column) =>
      Versions(row?[column], open: open[column]?.versions ?? const []);

  /// Whether it holds the same as [other], with the same versions open.
  bool sameAs(RowVersions other) =>
      whole.sameAs(other.whole) &&
      {...open.keys, ...other.open.keys}.every(
        (column) => column.isEmpty || at(column).sameAs(other.at(column)),
      );

  List<Object?>? get _key => switch (row) {
    final row? => table.keyOf(row),
    null => open.values.firstOrNull?.key,
  };

  Versions _wholeSince(RowVersions base) => Versions(
    row,
    open: whole.open,
    isTouched:
        row != null &&
        {
          ...open.keys,
          ...base.open.keys,
        }.any((column) => column.isNotEmpty && !_isOpenAs(base, column)),
  );

  bool _isOpenAs(RowVersions other, String column) => Versions(
    null,
    open: at(column).open,
  ).sameAs(Versions(null, open: other.at(column).open));

  /// This side with what is open on its one value open on its row, where the
  /// row is that value ([StudioTable.only]).
  RowVersions get _folded {
    final conflict = open[table.only?.columnName];
    if (conflict == null) return this;
    final row = open[""];
    return RowVersions(table, this.row, {
      "": StudioConflict.between(
        [
          ...?row?.versions,
          ...conflict.versions.map(conflict.rowWith),
        ].distinct,
        table: table.name,
        key: conflict.key,
        base: row?.base ?? conflict.rowWith(conflict.base),
      ),
    });
  }
}

/// What the code has of a setting that holds several parts, each by a key that
/// stays, and how two changes of it meet.
@immutable
class SettingParts {
  /// Parts that are [code] without a row, and that meet by [rule].
  const SettingParts(this.code, {this.rule = const PartsRule()});

  /// What the code has of them, which the setting holds without a row.
  final Map<String, Object?> code;

  /// What two people who changed them at the same time made of them.
  final PartsRule rule;

  @override
  bool operator ==(Object other) =>
      other is SettingParts &&
      other.rule == rule &&
      const DeepCollectionEquality().equals(other.code, code);

  @override
  int get hashCode =>
      Object.hash(rule, const DeepCollectionEquality().hash(code));
}

/// How two changes of a setting of several parts meet, when two people made
/// them at the same time.
///
/// It goes along with an edit to whatever writes the file, which Studio does
/// on another isolate. So a rule that needs to know something holds just that,
/// as numbers, text and lists and maps of them, and never something of the
/// slide, such as a widget, a signal or a function.
@immutable
class PartsRule {
  /// The rule of parts that stand on their own.
  const PartsRule();

  /// What two people made of parts that both had as [was]: a part only one of
  /// them changed is in both [ours] and [theirs], so these differ only in what
  /// both changed. Where they differ, a person has to choose one of them.
  ///
  /// Override it where two parts can be in the way of each other, so that what
  /// the value does is never something nobody asked for.
  ({Map<String, Object?> ours, Map<String, Object?> theirs}) meet(
    Map<String, Object?> was,
    Map<String, Object?> ours,
    Map<String, Object?> theirs,
  ) {
    const same = DeepCollectionEquality();
    final mine = <String, Object?>{};
    final other = <String, Object?>{};
    for (final key in {...theirs.keys, ...ours.keys}) {
      final [before, a, b] = [
        for (final parts in [was, ours, theirs])
          if (parts.containsKey(key)) parts[key] else _none,
      ];
      final isTheirs = same.equals(a, before);
      final isOurs = same.equals(b, before);
      mine[key] = isTheirs ? b : a;
      other[key] = isOurs ? a : b;
    }
    bool isNone(String key, Object? part) => identical(part, _none);
    return (
      ours: mine..removeWhere(isNone),
      theirs: other..removeWhere(isNone),
    );
  }

  /// What a part is that a side does not have, which is something else than a
  /// part that is null.
  static const _none = Object();

  @override
  bool operator ==(Object other) => other.runtimeType == runtimeType;

  @override
  int get hashCode => runtimeType.hashCode;
}
