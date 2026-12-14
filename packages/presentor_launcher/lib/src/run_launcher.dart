import "dart:convert";

import "package:flutter/foundation.dart";
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/launcher_app.dart";
import "package:presentor_launcher/src/studio_live.dart";
import "package:presentor_studio/studio_settings.dart";

// ignore: do_not_use_environment
const _talkId = String.fromEnvironment("TALK");

// ignore: do_not_use_environment
const _talkDirs = String.fromEnvironment("TALK_DIRS");

// ignore: do_not_use_environment
const _talksRoot = String.fromEnvironment("TALKS_ROOT");

// ignore: do_not_use_environment
const _studio = String.fromEnvironment("PRESENTOR_STUDIO");

/// Runs the launcher with [talks], keyed by id, in the order of the picker.
///
/// `--dart-define=TALK=<id>` opens one talk straight away, as
/// `presentor build <talk>` does for a standalone app. With
/// `--dart-define=TALK_DIRS=<id>=<folder>,...`, which `presentor run` passes,
/// each talk records its rehearsals in `rehearsals.json` in its folder,
/// except on the web, which has no folders to record into.
/// `--dart-define=TALKS_ROOT=<folder>`, which `presentor run` passes too,
/// lets the style picker save the folder style into its root pubspec.
///
/// Each talk plays the settings of its studio file (`studio.db`) over its
/// code. With its folder known from `TALK_DIRS`, the launcher reads the
/// file itself and follows it live ([followStudios]), so a change by an
/// agent or a git checkout plays within a frame. A built app or a web page
/// has no file to read: it plays the settings `presentor build` carries in
/// the `PRESENTOR_STUDIO` define ([studioFromDefine]).
void runLauncher(Map<String, Deck> talks, {String title = "Presentor"}) {
  final folders = kIsWeb ? const <String, String>{} : talkFolders(_talkDirs);
  final built = studioFromDefine(_studio);
  final studio = followStudios({
    for (final id in talks.keys)
      if (folders[id] case final folder?) id: "$folder/studio.db",
  }, start: built);
  final recorded = withRehearsals({
    for (final MapEntry(key: id, value: deck) in talks.entries)
      id: switch (built[id]) {
        final overrides? when !studio.containsKey(id) => deck.copyWith(
          overrides: deck.overrides.merge(overrides),
        ),
        _ => deck,
      },
  }, folders);
  final live = {
    for (final MapEntry(key: id, value: deck) in recorded.entries)
      deck: ?studio[id],
  };
  if (_talkId.isEmpty) {
    runPresentor(
      LauncherApp(
        talks: recorded.values.toList(),
        talksFolder: kIsWeb || _talksRoot.isEmpty ? null : _talksRoot,
        studio: live,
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
  final overrides = live[deck];
  if (overrides == null) {
    deck.run();
    return;
  }
  runPresentor(
    ValueListenableBuilder(
      valueListenable: overrides,
      builder: (context, studio, _) =>
          DeckApp(deck: deck.copyWith(overrides: deck.overrides.merge(studio))),
    ),
    title: deck.title,
  );
}

/// The overrides of each talk in [define], the `PRESENTOR_STUDIO` define
/// `presentor build` and `presentor run` pass: per talk id, each key with
/// its settings ([StudioSetting.settingsToJson]). Settings this Presentor
/// does not know are left out; an empty define gives none.
Map<String, Overrides> studioFromDefine(String define) {
  if (define.isEmpty) return const {};
  final json = jsonDecode(define) as Map<String, Object?>;
  return {
    for (final MapEntry(key: id, :value) in json.entries)
      if (value is Map<String, Object?>)
        id: StudioSetting.overridesOf(StudioSetting.settingsFromJson(value)),
  };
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
