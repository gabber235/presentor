import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/setup/managed_files.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_cli/src/upgrade/versions.dart";
import "package:presentor_cli/src/version.dart";

/// The update check's cache, below a talks folder's root.
const updateCacheFile = "$stateFolder/update-check.json";

/// How long an answer from pub.dev is trusted before asking again.
const updateCheckInterval = Duration(days: 1);

/// The line to print when a version later than [current] is out, or `null`.
///
/// Asks [latest] at most once per [updateCheckInterval] for the folder at
/// [root], keeping the answer in [updateCacheFile]; in between it uses the
/// cached answer. A failed ask is remembered as asked, so a folder without
/// network does not try on every command.
Future<String?> updateNotice(
  String root, {
  required DateTime now,
  required LatestVersion latest,
  String current = cliVersion,
}) async {
  final cache = File(p.join(root, updateCacheFile));
  var (checked, known) = _readCache(cache);
  if (checked == null || now.difference(checked) >= updateCheckInterval) {
    known = await latest() ?? known;
    try {
      cache
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          jsonEncode({
            "checked": now.toUtc().toIso8601String(),
            "latest": ?known,
          }),
        );
    } on FileSystemException {
      // A folder that cannot be written to only loses the cache.
    }
  }
  if (!isNewer(known, current)) return null;
  return "Presentor $known is out (this is $current); run presentor upgrade.";
}

/// Starts the daily update check for the talks folder around the current
/// folder, when it is one that Presentor manages. Completes with the line to
/// print, or `null`; never throws. Set `PRESENTOR_NO_UPDATE_CHECK` to turn
/// it off.
Future<String?> startUpdateCheck() async {
  if (Platform.environment.containsKey("PRESENTOR_NO_UPDATE_CHECK")) {
    return null;
  }
  try {
    final root = TalksFolder.rootOf();
    if (!ManagedState.existsIn(root)) return null;
    return await updateNotice(
      root,
      now: DateTime.now(),
      latest: latestFromPubDev,
    );
  } on Object {
    return null;
  }
}

(DateTime?, String?) _readCache(File cache) {
  try {
    final json = jsonDecode(cache.readAsStringSync());
    if (json is! Map) return (null, null);
    return (DateTime.tryParse("${json["checked"]}"), json["latest"] as String?);
  } on Object {
    return (null, null);
  }
}
