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
/// which writes its studio file ([studioSessionOf]); a built app and a
/// web page have no studio and never write.
///
/// Throws an [ArgumentError] when `TALK` names no talk of [talks].
void runLauncher(Map<String, Deck> talks, {String title = "Presentor"}) {
  final launcher = launcherOf(
    talks,
    talk: _talkId,
    folders: kIsWeb ? const {} : talkFolders(_talkDirs),
    talksRoot: kIsWeb || _talksRoot.isEmpty ? null : _talksRoot,
    built: studioFromDefine(_studio),
    title: title,
  );
  runPresentor(launcher.app, title: launcher.title);
}

/// The app [runLauncher] runs, and the title of its window: the picker of
/// [talks] titled [title], or with [talk] the app of that one talk
/// ([TalkApp]), titled as the talk. Only the talks it shows follow their
/// studio file in [folders] with [follow], over the layer a build carries
/// in [built], and only those open a studio session with [open].
///
/// Throws an [ArgumentError] when [talk] names no talk of [talks].
({Widget app, String title}) launcherOf(
  Map<String, Deck> talks, {
  String talk = "",
  Map<String, String> folders = const {},
  String? talksRoot,
  Map<String, StudioLayer> built = const {},
  String title = "Presentor",
  Map<String, FollowedStudio> Function(
        Map<String, String> files, {
        Map<String, StudioLayer> start,
      })
      follow =
      followStudios,
  StudioSession Function()? Function(
        String folder,
        StudioFile Function()? writer,
      )
      open =
      studioSessionOf,
}) {
  if (talk.isNotEmpty && !talks.containsKey(talk)) {
    throw ArgumentError.value(
      talk,
      "TALK",
      "Unknown talk, expected one of ${talks.keys.join(", ")}",
    );
  }
  final ids = talk.isEmpty ? talks.keys : [talk];
  final followed = follow({
    for (final id in ids)
      if (folders[id] case final folder?) id: "$folder/studio.db",
  }, start: built);
  final recorded = withRehearsals({
    for (final id in ids) id: talks[id]!.withStudio(built[id]),
  }, folders);
  TalkStudio? studioOf(String id) => switch ((followed[id], folders[id])) {
    (final file?, final folder?) => TalkStudio(
      file.live,
      openSession: open(folder, file.writer),
    ),
    (final file?, null) => TalkStudio(file.live),
    _ => null,
  };
  if (talk.isEmpty) {
    return (
      app: LauncherApp(
        talks: recorded.values.toList(),
        talksFolder: talksRoot,
        studios: {
          for (final MapEntry(key: id, value: deck) in recorded.entries)
            deck: ?studioOf(id),
        },
      ),
      title: title,
    );
  }
  final deck = recorded[talk]!;
  return (app: TalkApp(deck: deck, studio: studioOf(talk)), title: deck.title);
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
