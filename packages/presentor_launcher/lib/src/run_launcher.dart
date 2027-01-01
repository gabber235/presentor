import "dart:convert";

import "package:flutter/foundation.dart";
import "package:flutter/widgets.dart";
import "package:presentor/browser.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/launcher_app.dart";
import "package:presentor_launcher/src/opening/opening.dart";
import "package:presentor_launcher/src/standalone/bundled_studios.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio_live.dart";

// ignore: do_not_use_environment
const _talkId = String.fromEnvironment(LauncherDefine.talk);

// ignore: do_not_use_environment
const _talkFolders = String.fromEnvironment(LauncherDefine.talks);

// ignore: do_not_use_environment
const _talksRoot = String.fromEnvironment(LauncherDefine.root);

// ignore: do_not_use_environment
const _studio = String.fromEnvironment(LauncherDefine.studio);

// ignore: do_not_use_environment
const _firstPictures = String.fromEnvironment(LauncherDefine.firstPictures);

/// Runs the launcher with [talks], keyed by id, in the order of the picker.
///
/// `--dart-define=TALK=<id>` opens one talk straight away, as
/// `presentor build <talk>` does for a standalone app. With
/// `PRESENTOR_TALKS`, the folder of each talk by id as JSON, which
/// `presentor run` passes,
/// each talk records its rehearsals in `rehearsals.json` in its folder,
/// except on the web, which has no folders to record into.
/// `TALKS_ROOT`, the talks folder, which `presentor run` passes too,
/// lets the style picker save into a talk's own pubspec when it sets a
/// style, or into the root pubspec for talks that inherit the folder style.
///
/// Each talk plays what its studio file (`studio.db`) gives over its code:
/// its settings and its clips. With its folder known, the launcher reads the
/// file itself and follows it live ([followStudios]), so a change by an
/// agent or a git checkout plays within a frame. A built app or a web page
/// has no file to read: it plays the layer `presentor build` carries in the
/// `PRESENTOR_STUDIO` define ([studioFromDefine]), and the sound it carries
/// in its assets: on a desktop off until the presenter turns it on, as in the
/// launcher, and on a web page from the first touch or key on, since a
/// browser keeps a page silent until then.
///
/// A talk with 3D opens with the picture of its first moment until the 3D is
/// ready ([firstPicturesFromDefine]).
///
/// On a desktop with a talk's folder known, S opens the talk's studio,
/// which writes its studio file ([TalkStudio.openSession]); a built app and a
/// web page have no studio and never write.
///
/// Throws an [ArgumentError] when `TALK` names no talk of [talks].
Future<void> runLauncher(
  Map<String, Deck> talks, {
  String title = "Presentor",
}) async {
  final built = studioFromDefine(_studio);
  final talksRoot = kIsWeb || _talksRoot.isEmpty ? null : _talksRoot;
  final launcher = launcherOf(
    talks,
    talk: _talkId,
    folders: kIsWeb ? const {} : talkFoldersFromDefine(_talkFolders),
    talksRoot: talksRoot,
    built: built,
    bundled: await bundledStudios(built),
    pictures: firstPicturesFromDefine(_firstPictures, root: talksRoot),
    start: Presentation.startOf(
      links: switch (browserTab) {
        final tab? => SlideLinks(tab),
        null => null,
      },
    ),
    title: title,
  );
  runPresentor(launcher.app, title: launcher.title, opens: launcher.opens);
}

/// The app [runLauncher] runs, and the title of its window: the picker of
/// [talks] titled [title], or with [talk] the app of that one talk
/// ([TalkApp]), titled as the talk. Only the talks it shows follow their
/// studio file in [folders] with [follow], over the layer a build carries
/// in [built], and only those may open a studio session that writes it;
/// with [talksRoot] the studio follows the folder's sound library too. A
/// talk without a followed file has its studio in [bundled], which plays the
/// sound a built app carries. A talk with 3D that can open with a picture
/// ([Deck.opensAlike]) does so with its own in [pictures]. The app of one talk
/// reads that before it opens, unless the talk starts at a later [start].
///
/// Throws an [ArgumentError] when [talk] names no talk of [talks].
({Widget app, String title, Future<void> Function()? opens}) launcherOf(
  Map<String, Deck> talks, {
  String talk = "",
  Map<String, String> folders = const {},
  String? talksRoot,
  Map<String, StudioLayer> built = const {},
  Map<String, TalkStudio> bundled = const {},
  Map<String, StoredPicture> pictures = const {},
  PresentationPosition start = PresentationPosition.start,
  String title = "Presentor",
  Map<String, TalkStudio> Function(
        Map<String, String> files, {
        Map<String, StudioLayer> start,
        String? library,
      })
      follow =
      followStudios,
}) {
  if (talk.isNotEmpty && !talks.containsKey(talk)) {
    throw ArgumentError.value(
      talk,
      LauncherDefine.talk,
      "Unknown talk, expected one of ${talks.keys.join(", ")}",
    );
  }
  final ids = talk.isEmpty ? talks.keys : [talk];
  final studios = {
    ...bundled,
    ...follow(
      {
        for (final id in ids)
          if (folders[id] case final folder?) id: "$folder/studio.db",
      },
      start: built,
      library: talksRoot == null ? null : libraryIn(talksRoot),
    ),
  };
  final recorded = withRehearsals({
    for (final id in ids) id: talks[id]!.withStudio(built[id]),
  }, folders);
  if (talk.isEmpty) {
    return (
      app: LauncherApp(
        talks: recorded,
        talksFolder: talksRoot,
        talkFolders: {
          for (final MapEntry(key: id, value: deck) in recorded.entries)
            deck: ?folders[id],
        },
        studios: {
          for (final MapEntry(key: id, value: deck) in recorded.entries)
            deck: ?studios[id],
        },
        pictures: {
          for (final MapEntry(key: id, value: deck) in recorded.entries)
            if (deck.opensAlike) deck: ?pictures[id],
        },
      ),
      title: title,
      opens: null,
    );
  }
  final deck = recorded[talk]!;
  final picture = deck.opensAlike ? pictures[talk] : null;
  return (
    app: TalkApp(deck: deck, studio: studios[talk], picture: picture),
    title: deck.title,
    opens: start == PresentationPosition.start ? picture?.load : null,
  );
}

/// The sound library file of the talks folder at [root], whose groups the
/// kinds a talk hits pick from in the studio.
String libraryIn(String root) =>
    "$root/${SoundLibrary.folder}/${SoundLibrary.file}";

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

/// The folder of each talk by its id in [define], the `PRESENTOR_TALKS`
/// define `presentor run` passes; an empty define gives none.
Map<String, String> talkFoldersFromDefine(String define) => define.isEmpty
    ? const {}
    : (jsonDecode(define) as Map).cast<String, String>();

/// [talks] with each one recording its rehearsals in its folder, when
/// [folders] knows it.
Map<String, Deck> withRehearsals(
  Map<String, Deck> talks,
  Map<String, String> folders,
) => {
  for (final MapEntry(key: id, value: deck) in talks.entries)
    id: switch (folders[id]) {
      final folder? => deck.copyWith(
        rehearsals: RehearsalFile("$folder/${RehearsalHistory.file}"),
      ),
      null => deck,
    },
};
