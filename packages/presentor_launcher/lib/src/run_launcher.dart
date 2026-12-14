import "dart:convert";

import "package:flutter/foundation.dart";
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/launcher_app.dart";
import "package:presentor_launcher/src/studio/studio_open.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio_live.dart";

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
/// Each talk plays what its studio file (`studio.db`) gives over its code:
/// its settings and its clips. With its folder known from `TALK_DIRS`, the launcher reads the
/// file itself and follows it live ([followStudios]), so a change by an
/// agent or a git checkout plays within a frame. A built app or a web page
/// has no file to read: it plays the layer `presentor build` carries in the
/// `PRESENTOR_STUDIO` define ([studioFromDefine]).
///
/// On a desktop with a talk's folder known, S opens the talk's studio,
/// which writes its studio file ([openStudioSession]); a built app and a
/// web page have no studio and never write.
void runLauncher(Map<String, Deck> talks, {String title = "Presentor"}) {
  final folders = kIsWeb ? const <String, String>{} : talkFolders(_talkDirs);
  final built = studioFromDefine(_studio);
  final studio = followStudios({
    for (final id in talks.keys)
      if (folders[id] case final folder?) id: "$folder/studio.db",
  }, start: built);
  final recorded = withRehearsals({
    for (final MapEntry(key: id, value: deck) in talks.entries)
      id: deck.withStudio(built[id]),
  }, folders);
  final live = {
    for (final MapEntry(key: id, value: deck) in recorded.entries)
      deck: ?studio[id],
  };
  final sessions = <Deck, StudioSession>{
    for (final MapEntry(key: id, value: deck) in recorded.entries)
      if ((folders[id], studio[id]) case (final folder?, final layer?))
        deck: ?openStudioSession(folder, layer),
  };
  if (_talkId.isEmpty || sessions.isNotEmpty) {
    runPresentor(
      LauncherApp(
        talks: _talkId.isEmpty
            ? recorded.values.toList()
            : [?recorded[_talkId]],
        talksFolder: kIsWeb || _talksRoot.isEmpty ? null : _talksRoot,
        studio: live,
        studios: sessions,
        startWith: _talkId.isEmpty ? null : recorded[_talkId],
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
  final layer = live[deck];
  if (layer == null) {
    deck.run();
    return;
  }
  runPresentor(
    ValueListenableBuilder(
      valueListenable: layer,
      builder: (context, studio, _) => DeckApp(deck: deck.withStudio(studio)),
    ),
    title: deck.title,
  );
}

/// The studio layer of each talk in [define], the `PRESENTOR_STUDIO`
/// define `presentor build` and `presentor run` pass: per talk id, its
/// layer as JSON ([StudioLayer.toJson]). Settings this Presentor does not
/// know are left out; an empty define gives none.
///
/// Throws a [FormatException] for a sound or clip that does not read.
Map<String, StudioLayer> studioFromDefine(String define) {
  if (define.isEmpty) return const {};
  final json = jsonDecode(define) as Map<String, Object?>;
  return {
    for (final MapEntry(key: id, :value) in json.entries)
      if (value is Map<String, Object?>) id: StudioLayer.fromJson(value),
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
