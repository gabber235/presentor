import "dart:convert";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/create/folder_template.dart";
import "package:presentor_cli/src/create/runner_files.dart";
import "package:presentor_cli/src/create/runner_icons.dart";
import "package:presentor_cli/src/create/space_runner_files.dart";
import "package:presentor_cli/src/doctor/space_checks.dart";
import "package:presentor_cli/src/setup/bundle.g.dart";
import "package:presentor_cli/src/setup/managed_files.dart";
import "package:presentor_cli/src/talks_folder.dart";

/// The bytes of the runner files Presentor manages, by their path below the
/// root: the native files of [runnerFiles], or [spaceRunnerFiles] for talks
/// [withSpace], and the icons of [runnerIcons].
Map<String, List<int>> managedRunnerFiles({required bool withSpace}) => {
  for (final MapEntry(:key, :value)
      in (withSpace ? spaceRunnerFiles : runnerFiles).entries)
    "${FolderTemplate.launcherFolder}/$key": utf8.encode(value),
  for (final MapEntry(:key, :value) in bundledRunnerIcons.entries)
    "${FolderTemplate.launcherFolder}/$key": base64.decode(value),
};

/// The hashes of Flutter's stock icons and runner files, which count as
/// untouched, by their path below the root.
Map<String, Set<String>> get _stockRunnerIcons => {
  for (final MapEntry(:key, :value) in {
    ...runnerIcons,
    ...stockRunnerFiles,
  }.entries)
    "${FolderTemplate.launcherFolder}/$key": {value},
};

/// Whether [path] belongs to the managed runner files.
bool ownsRunnerFile(String path) =>
    path.startsWith("${FolderTemplate.launcherFolder}/");

/// The decisions for the managed runner files of the folder at [root], whose
/// talks draw [withSpace] or not. A folder whose last talk with 3D is gone gets
/// the runner of a plain one back where nobody changed it, and keeps
/// [amdHeader] for as long as something in its Linux runner names it.
List<ManagedChange> planRunnerFiles(
  String root,
  ManagedState state, {
  required bool withSpace,
}) {
  const launcher = FolderTemplate.launcherFolder;
  const linux = "$launcher/$linuxRunner";
  List<ManagedChange> plan({required bool withHeader}) => planManaged(
    root,
    {
      if (state.files.containsKey(linux)) linux: utf8.encode(plainLinuxRunner),
      ...managedRunnerFiles(withSpace: withSpace),
      if (withHeader)
        "$launcher/$amdHeader": utf8.encode(spaceRunnerFiles[amdHeader]!),
    },
    state,
    owns: ownsRunnerFile,
    stock: _stockRunnerIcons,
  );
  final changes = plan(withHeader: withSpace);
  if (withSpace || !state.files.containsKey("$launcher/$amdHeader")) {
    return changes;
  }
  final isReplaced = changes.any(
    (change) => change.path == linux && change.outcome.writes,
  );
  final isNeeded = needsAmdHeader(
    p.join(root, launcher),
    withoutRunner: isReplaced,
  );
  return isNeeded ? plan(withHeader: true) : changes;
}

/// Brings the managed runner files of [folder] to the current templates for
/// its talks and records them; returns what happened to each.
List<ManagedChange> syncRunnerFiles(TalksFolder folder) {
  final root = folder.root;
  final state = ManagedState.read(root);
  final changes = planRunnerFiles(
    root,
    state,
    withSpace: folder.hasTalksWithSpace,
  );
  applyManaged(root, changes, state);
  state.write(root);
  return changes;
}
