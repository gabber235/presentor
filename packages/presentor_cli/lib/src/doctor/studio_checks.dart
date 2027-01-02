import "package:presentor_cli/src/doctor/doctor_finding.dart";
import "package:presentor_cli/src/studio/studio_git_setup.dart";

/// What there is to say of the git setup of the talks folder at [root]. Outside
/// git it checks nothing, and says so.
List<DoctorFinding> gitFindings(String root) {
  if (inGit(root)) return [studioGitFinding(root), audioLfsFinding(root)];
  return const [
    DoctorFinding(
      "Git",
      DoctorLevel.unchecked,
      "This folder is not in git. After git init, run "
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
