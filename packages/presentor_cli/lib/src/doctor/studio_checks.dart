import "package:presentor_cli/src/doctor/doctor_finding.dart";
import "package:presentor_cli/src/studio/studio_files.dart";
import "package:presentor_cli/src/studio/studio_git_setup.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_studio/presentor_studio.dart";

/// What doctor finds of the git setup of the talks folder at [root]. Outside
/// git it checks nothing, and says so.
List<DoctorFinding> gitFindings(String root) {
  if (inGit(root)) return [studioGitFinding(root), audioLfsFinding(root)];
  return const [
    DoctorFinding(
      "Git",
      DoctorLevel.ok,
      "Not checked, since this folder is not in git. After git init, run "
          "presentor setup sync: it lets git merge studio files and store the "
          "audio of the talks.",
    ),
  ];
}

/// Whether the talks folder at [root] has git merge, add and diff studio
/// files through `presentor studio` ([missingStudioGit]).
DoctorFinding studioGitFinding(String root) => _gitFinding(
  root,
  "Studio in git",
  missingStudioGit(root),
  "studio.db files merge, add and diff through presentor studio",
);

/// Whether the talks folder at [root] keeps the audio of its talks in Git
/// LFS ([missingAudioLfs]).
DoctorFinding audioLfsFinding(String root) => _gitFinding(
  root,
  "Audio in Git LFS",
  missingAudioLfs(root),
  "the audio of every talk is stored and pushed through Git LFS",
);

/// The finding [check] of the git requirements [missing] in the folder at
/// [root]: ok with [ok] when none are, else a problem whose fix is what
/// the presenter does by hand and `presentor setup sync` for the rest.
DoctorFinding _gitFinding(
  String root,
  String check,
  List<GitRequirement> missing,
  String ok,
) {
  if (missing.isEmpty) return DoctorFinding(check, DoctorLevel.ok, ok);
  final byHand = [
    for (final requirement in missing) ?requirement.byHandIn(root),
  ];
  return DoctorFinding(
    check,
    DoctorLevel.problem,
    "Missing: ${missing.join("; ")}.",
    [
      ...byHand,
      if (byHand.length < missing.length)
        "Run presentor setup sync: it writes the lines, the local git config "
            "and the hooks, which every clone needs once.",
    ].join(" "),
  );
}

/// A note of the sounds no clip plays in the studio files of [folder]'s
/// talks ([StudioStore.unplayed]), with the command that lists what can go. It
/// is never a problem: sounds only grow on a branch until a prune. A file
/// that cannot be read is left to [studioConflictsFinding].
DoctorFinding studioSoundsFinding(TalksFolder folder) {
  final unplayed = <String, int>{};
  for (final talk in folder.talks) {
    try {
      final count = talk.readStudio((store) => store.unplayed.length);
      if (count > 0) unplayed[talk.id] = count;
    } on StudioFileException {
      continue;
    }
  }
  return DoctorFinding(
    "Studio sounds",
    DoctorLevel.ok,
    unplayed.isEmpty
        ? "every sound in a studio file is played by a clip"
        : "no clip plays some sounds of "
              "${[for (final MapEntry(key: talk, value: count) in unplayed.entries) "$talk ($count)"].join(", ")}; "
              "${unplayed.keys.map((talk) => "presentor studio sound prune $talk").join("; ")} "
              "lists those its code does not play either",
  );
}

/// Whether any talk of [folder] has conflicts a git merge left in its
/// studio file ([StudioStore.conflicts]).
DoctorFinding studioConflictsFinding(TalksFolder folder) {
  const check = "Studio conflicts";
  final open = <String, int>{};
  final unreadable = <String>[];
  for (final talk in folder.talks) {
    try {
      final count = talk.studioConflicts;
      if (count > 0) open[talk.id] = count;
    } on StudioFileException catch (error) {
      unreadable.add("${talk.id}: ${error.message}");
    }
  }
  if (unreadable.isNotEmpty) {
    return DoctorFinding(
      check,
      DoctorLevel.problem,
      "These studio files cannot be read.",
      unreadable.join("\n"),
    );
  }
  if (open.isEmpty) {
    return const DoctorFinding(
      check,
      DoctorLevel.ok,
      "no studio file holds a conflict from a merge",
    );
  }
  return DoctorFinding(
    check,
    DoctorLevel.problem,
    "A merge left conflicts in the studio file of "
        "${[for (final MapEntry(key: talk, value: count) in open.entries) "$talk ($count)"].join(", ")}.",
    "Run ${open.keys.map((talk) => "presentor studio show $talk").join("; ")} "
        "and resolve each conflict with the command it gives.",
  );
}
