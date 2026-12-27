import "package:presentor_cli/src/doctor/doctor_finding.dart";
import "package:presentor_timing/presentor_timing.dart";

/// What doctor finds in a play of the talks ([kinds]).
List<DoctorFinding> soundFindings(KindsPlay kinds) => [
  soundKindsFinding(kinds),
  if (kinds case final KindsPlayed played) ...[
    kindImportanceFinding(played),
    repeatedEffectsFinding(played),
  ],
];

/// What doctor knows of the sound kinds the talks' plays hit
/// ([soundKindsFinding]).
sealed class KindsPlay {
  const KindsPlay();
}

/// The talks were not played: doctor plays them only once it finds no
/// other problem, since a play needs a folder that builds.
final class KindsWaiting extends KindsPlay {
  /// The talks not played yet.
  const KindsWaiting();
}

/// The play of the talks failed.
final class KindsUnplayed extends KindsPlay {
  /// The talks that could not be played for [reason].
  const KindsUnplayed(this.reason);

  /// What went wrong, such as the first error of a talk that does not
  /// compile.
  final String reason;
}

/// The sound kinds each talk's play hits, a kit's among them, by talk id:
/// one for each cue that hits a kind, with the importance its beat gives;
/// and the kinds of each that the library has no sounds for.
final class KindsPlayed extends KindsPlay {
  /// The kinds of [talks], and of those the [silent] ones.
  const KindsPlayed(
    this.talks, {
    this.silent = const {},
    this.repeated = const {},
  });

  /// The kinds in [json], the report of a timeline of every talk
  /// (`presentor deck timeline` without a talk): each talk's timeline
  /// under `talks`, by id, with its kinds under `kinds`
  /// ([StudioTimeline.kinds]) and those the library has no sounds for
  /// under `silentKinds` ([StudioTimeline.silentKinds]).
  factory KindsPlayed.ofTimelines(Map<String, Object?> json) {
    final timelines = (json["talks"]! as Map).cast<String, Map>();
    return KindsPlayed(
      {
        for (final MapEntry(key: talk, value: timeline) in timelines.entries)
          talk: [
            for (final kind
                in (timeline["kinds"] as Map? ?? const {}).values.cast<Map>())
              SoundKind(
                kind["name"]! as String,
                importance: SoundImportance.values.byName(
                  kind["importance"]! as String,
                ),
              ),
          ],
      },
      repeated: {
        for (final MapEntry(key: talk, value: timeline) in timelines.entries)
          if (timeline["repeatedEffects"] case final Map effects
              when effects.isNotEmpty)
            talk: effects.cast<String, String>(),
      },
      silent: {
        for (final MapEntry(key: talk, value: timeline) in timelines.entries)
          talk: [...?(timeline["silentKinds"] as List?)?.cast<String>()],
      },
    );
  }

  /// The kinds each talk's play hits, by talk id.
  final Map<String, List<SoundKind>> talks;

  /// The kinds of each talk's play that the folder's library has no sounds
  /// for, by talk id, as its timeline found them.
  final Map<String, List<String>> silent;

  /// Effects worth varying, by talk and recording.
  final Map<String, Map<String, String>> repeated;
}

/// A suggestion when the same effect plays often or can repeat on live input.
DoctorFinding repeatedEffectsFinding(KindsPlayed played) {
  const check = "Repeated effects";
  if (played.repeated.isEmpty) {
    return const DoctorFinding(
      check,
      DoctorLevel.ok,
      "no frequent identical effects found",
    );
  }
  final examples = [
    for (final talk in played.repeated.entries)
      for (final effect in talk.value.entries)
        "${talk.key}: ${effect.key} (${effect.value})",
  ];
  return DoctorFinding(
    check,
    DoctorLevel.warning,
    examples.join(", "),
    "Consider pitchSpread: 30 or alternatives on a script SoundTrack, or add recordings to the Studio sound group.",
  );
}

/// Whether every sound kind has one importance across the talks of the
/// folder ([played]): a kind is its name, with one group and one library
/// for the whole folder, so two importances of one name are a warning
/// that names each importance with its talks.
DoctorFinding kindImportanceFinding(KindsPlayed played) {
  const check = "Kind importance";
  final given = <String, Map<SoundImportance, Set<String>>>{};
  for (final MapEntry(key: talk, value: kinds) in played.talks.entries) {
    for (final kind in kinds) {
      ((given[kind.name] ??= {})[kind.importance] ??= {}).add(talk);
    }
  }
  final clashes = [
    for (final MapEntry(key: name, value: importances) in given.entries)
      if (importances.length > 1) name,
  ]..sort();
  if (clashes.isEmpty) {
    return const DoctorFinding(
      check,
      DoctorLevel.ok,
      "every sound kind has one importance across the talks",
    );
  }
  String talksOf(Set<String> talks) => (talks.toList()..sort()).join(", ");
  return DoctorFinding(
    check,
    DoctorLevel.warning,
    "These sound kinds are given more than one importance: "
        "${[
          for (final name in clashes) "$name (${[for (final MapEntry(key: importance, value: talks) in given[name]!.entries) "${importance.name} in ${talksOf(talks)}"].join("; ")})",
        ].join(", ")}. "
        "A kind is its name, so each pick plays at the importance its own "
        "beat gives.",
    "Give each kind one importance, best as one constant that every talk "
        "and kit shares.",
  );
}

/// Whether every sound kind a play of a talk hits ([play], by talk id,
/// from one timeline of every talk, so a kind a kit declares counts too)
/// has sounds in the folder's library, as each timeline found
/// ([KindsPlayed.silent]): a kind with no group, or an empty one, plays
/// nothing. Talks not played yet, since other problems come first, or
/// are a warning; talks that do not play are a problem.
DoctorFinding soundKindsFinding(KindsPlay play) {
  const check = "Sound kinds";
  final Map<String, List<String>> silentKinds;
  switch (play) {
    case KindsWaiting():
      return const DoctorFinding(
        check,
        DoctorLevel.warning,
        "Not checked: the talks are played to find the sound kinds they hit "
            "only once no other problem is found, so this waits on the "
            "problems above.",
        "Fix the problems above, then run presentor doctor again.",
      );
    case KindsUnplayed(:final reason):
      return DoctorFinding(
        "Play",
        DoctorLevel.problem,
        "The talks do not build or play: $reason",
        "Fix it, then run presentor doctor again; presentor deck timeline "
            "plays the talks alone.",
      );
    case KindsPlayed(:final silent):
      silentKinds = silent;
  }
  final silent = <String, Set<String>>{};
  for (final MapEntry(key: talk, value: kinds) in silentKinds.entries) {
    for (final kind in kinds) {
      (silent[kind] ??= {}).add(talk);
    }
  }
  if (silent.isEmpty) {
    return const DoctorFinding(
      check,
      DoctorLevel.ok,
      "every sound kind a talk's play hits has sounds in the library",
    );
  }
  final kinds = silent.keys.toList()..sort();
  return DoctorFinding(
    check,
    DoctorLevel.problem,
    "These sound kinds have no sounds in sounds/library.db, so they play "
        "nothing: ${[for (final kind in kinds) "$kind (${(silent[kind]!.toList()..sort()).join(", ")})"].join(", ")}.",
    "Give each sounds with presentor sounds add <kind> <file> source=.. "
        "license=.. author=.., or run presentor sounds starter.",
  );
}
