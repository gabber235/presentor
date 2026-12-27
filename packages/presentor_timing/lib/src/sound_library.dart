import "dart:convert";
import "dart:math";

import "package:collection/collection.dart";
import "package:meta/meta.dart";
import "package:presentor_timing/src/durations.dart";
import "package:presentor_timing/src/studio_change.dart";
import "package:presentor_timing/src/studio_clip.dart";
import "package:presentor_timing/src/studio_rows.dart";
import "package:presentor_timing/src/studio_sound.dart";
import "package:presentor_timing/src/studio_table.dart";

/// The sound library of a talks folder, `sounds/library.db`: its [sounds]
/// by hash, each with its loudness, source, license and author, and the
/// [groups] of sounds of each sound kind by the kind's name. Its audio
/// lies in `sounds/audio`, named by hash as a talk's ([StudioSound.file]).
///
/// The studio and a film play a pick of a kind's group for every beat that
/// hits the kind ([placeClips]); a talk's studio file holds only the
/// presenter's changes to those picks ([ClipTrack.pick]).
@immutable
class SoundLibrary {
  /// The library of [sounds], by hash, and [groups] of their hashes by the
  /// name of a kind. A hash a group names that [sounds] lacks is left out.
  SoundLibrary(
    Map<String, StudioSound> sounds,
    Map<String, List<String>> groups,
  ) : sounds = Map.unmodifiable(sounds),
      groups = Map.unmodifiable({
        for (final MapEntry(key: kind, value: hashes) in groups.entries)
          kind: List<StudioSound>.unmodifiable(
            [for (final hash in hashes.toSet()) ?sounds[hash]]
              ..sort((a, b) => a.hash.compareTo(b.hash)),
          ),
      });

  const SoundLibrary._none() : sounds = const {}, groups = const {};

  /// The library read from the rows of a library file: every sound that
  /// reads and every group row whose sound reads.
  factory SoundLibrary.of(StudioRows rows) {
    final groups = <String, List<String>>{};
    for (final row in rows.rowsOf(StudioTable.groups)) {
      final values = StudioTable.groups.valuesOf(row);
      (groups["${values[GroupField.group]}"] ??= []).add(
        "${values[GroupField.sound]}",
      );
    }
    return SoundLibrary(rows.sounds, groups);
  }

  /// The library of a folder without one: no sounds, so every kind stays
  /// silent.
  static const none = SoundLibrary._none();

  /// The folder of the library, at the root of a talks folder.
  static const folder = "sounds";

  /// The name of the library's file, in [folder].
  static const file = "library.db";

  /// The name of the credits file, in [folder], written from the library
  /// on every change ([credits]).
  static const creditsFile = "CREDITS.md";

  /// How close after the last sound of a kind another one shifts its pitch.
  static final closeRepeat = 300.ms;

  /// The most a close repeat shifts its pitch, in cents.
  static const mostCents = 30;

  /// The least a close repeat shifts its pitch, in cents, so the shift is
  /// heard.
  static const leastCents = 10;

  /// Every sound of the library, by hash.
  final Map<String, StudioSound> sounds;

  /// The sounds of each kind's group, by the kind's name, in the order of
  /// their hashes.
  final Map<String, List<StudioSound>> groups;

  /// The sounds of the group of the kind [kind], or none.
  List<StudioSound> groupOf(String kind) => groups[kind] ?? const [];

  /// The sound of the group of [kind] the cue of [key] plays: the one its
  /// key seeds, or the next one when that is [after], the hash the kind
  /// played last, so a kind never plays one sound twice in a row; null for
  /// a kind with no sounds.
  ///
  /// With [room], the time a kind that ends with its beat has
  /// ([SoundEnding.beat]), it picks from the [closest] sounds of the group
  /// that fill that time best, so a short line gets a short stroke and a
  /// long one a long stroke.
  StudioSound? pick(String kind, String key, {String? after, Duration? room}) {
    final group = _fitting(groupOf(kind), room);
    if (group.isEmpty) return null;
    final seeded = _seed(key) % group.length;
    if (group[seeded].hash != after || group.length == 1) return group[seeded];
    return group[(seeded + 1) % group.length];
  }

  /// How many sounds of a group a pick with a time to fill chooses from.
  static const closest = 3;

  static List<StudioSound> _fitting(List<StudioSound> group, Duration? room) {
    if (room == null || room <= Duration.zero || group.length <= closest) {
      return group;
    }
    double misfit(StudioSound sound) {
      final heard = max(1, (sound.end - sound.start).inMicroseconds);
      final ratio = log(heard / room.inMicroseconds);
      return ratio < 0 ? -2 * ratio : ratio;
    }

    return group.sortedBy<num>(misfit).take(closest).toList();
  }

  /// How many cents the close repeat of the cue of [key] shifts, seeded by
  /// its key: between [leastCents] and [mostCents], up or down.
  static int centsFor(String key) {
    final seed = _seed("$key#pitch");
    final size = leastCents + seed % (mostCents - leastCents + 1);
    return seed >> 16 & 1 == 0 ? size : -size;
  }

  /// The names of the kinds of [names], by name, that have no sounds here,
  /// sorted, once each: a kind without a group, or with an empty one,
  /// plays nothing.
  List<String> silentKindsOf(Iterable<String> names) => {
    for (final name in names)
      if (groupOf(name).isEmpty) name,
  }.toList()..sort();

  /// The change that writes this library into an empty library file: every
  /// sound and every group row.
  StudioChange get writing => StudioChange([
    for (final sound in sounds.values) RowEdit.sound(sound.hash, sound),
    for (final MapEntry(key: kind, value: group) in groups.entries)
      for (final sound in group) RowEdit.group(kind, sound.hash),
  ]);

  /// The credits of every sound, as `CREDITS.md` holds them: per kind, each
  /// sound with its source, license and author, and the sounds in no group
  /// after them.
  String get credits {
    String line(StudioSound sound) =>
        "- ${sound.name}: ${sound.license ?? "license unknown"}, by "
        "${sound.author ?? "unknown"}, from ${sound.source ?? "unknown"} "
        "(`${sound.file}`)";
    final grouped = {
      for (final group in groups.values)
        for (final sound in group) sound.hash,
    };
    final kinds = groups.keys.toList()..sort();
    final loose = [
      for (final sound in sounds.values)
        if (!grouped.contains(sound.hash)) sound,
    ]..sort((a, b) => a.name.compareTo(b.name));
    return [
      "# Sound credits",
      "",
      "Written by presentor sounds from sounds/library.db; do not edit.",
      for (final kind in kinds)
        if (groupOf(kind).isNotEmpty) ...[
          "",
          "## $kind",
          "",
          for (final sound in groupOf(kind)) line(sound),
        ],
      if (loose.isNotEmpty) ...[
        "",
        "## In no group",
        "",
        for (final sound in loose) line(sound),
      ],
      "",
    ].join("\n");
  }

  /// A seed of [text]: its FNV-1a hash of 32 bits, the same on every
  /// platform, also the web.
  static int _seed(String text) {
    var hash = 0x811c9dc5;
    for (final byte in utf8.encode(text)) {
      hash ^= byte;
      hash =
          (hash +
              (hash << 1) +
              (hash << 4) +
              (hash << 7) +
              (hash << 8) +
              (hash << 24)) &
          0xffffffff;
    }
    return hash;
  }

  static const _equality = DeepCollectionEquality();

  @override
  bool operator ==(Object other) =>
      other is SoundLibrary &&
      _equality.equals(other.sounds, sounds) &&
      _equality.equals(other.groups, groups);

  @override
  int get hashCode =>
      Object.hash(_equality.hash(sounds), _equality.hash(groups));

  @override
  String toString() =>
      "SoundLibrary(${sounds.length} sounds, ${groups.length} kinds)";
}
