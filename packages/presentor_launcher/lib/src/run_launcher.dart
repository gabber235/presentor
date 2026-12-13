import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/launcher_app.dart";

// ignore: do_not_use_environment
const _talkId = String.fromEnvironment("TALK");

// ignore: do_not_use_environment
const _talkDirs = String.fromEnvironment("TALK_DIRS");

// ignore: do_not_use_environment
const _talksRoot = String.fromEnvironment("TALKS_ROOT");

/// Runs the launcher with [talks], keyed by id, in the order of the picker.
///
/// `--dart-define=TALK=<id>` opens one talk straight away, as
/// `presentor build <talk>` does for a standalone app. With
/// `--dart-define=TALK_DIRS=<id>=<folder>,...`, which `presentor run` passes,
/// each talk records its rehearsals in `rehearsals.json` in its folder,
/// except on the web, which has no folders to record into.
/// `--dart-define=TALKS_ROOT=<folder>`, which `presentor run` passes too,
/// lets the style picker save the folder style into its root pubspec.
void runLauncher(Map<String, Deck> talks, {String title = "Presentor"}) {
  final recorded = withRehearsals(
    talks,
    kIsWeb ? const {} : talkFolders(_talkDirs),
  );
  if (_talkId.isEmpty) {
    runPresentor(
      LauncherApp(
        talks: recorded.values.toList(),
        talksFolder: kIsWeb || _talksRoot.isEmpty ? null : _talksRoot,
      ),
      title: title,
    );
    return;
  }
  final deck = recorded[_talkId];
  if (deck == null) {
    throw ArgumentError.value(
      _talkId,
      "TALK",
      "Unknown talk, expected one of ${talks.keys.join(", ")}",
    );
  }
  deck.run();
}

/// The folder of each talk by its id, from `<id>=<folder>,...`.
Map<String, String> talkFolders(String dirs) => {
  for (final entry in dirs.split(","))
    if (entry.split("=") case [final id, final folder]) id: folder,
};

/// [talks] with each one recording its rehearsals in its folder, when
/// [folders] knows it.
Map<String, Deck> withRehearsals(
  Map<String, Deck> talks,
  Map<String, String> folders,
) => {
  for (final MapEntry(key: id, value: deck) in talks.entries)
    id: switch (folders[id]) {
      final folder? => deck.copyWith(
        rehearsals: RehearsalFile("$folder/rehearsals.json"),
      ),
      null => deck,
    },
};
