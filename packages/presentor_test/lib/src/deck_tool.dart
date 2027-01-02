import "dart:async";
import "dart:convert";
import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:path/path.dart" as p;
import "package:presentor/presentor.dart";
import "package:presentor_cli/presentor_cli.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_test/src/card_binding.dart";
import "package:presentor_test/src/deck/deck_check.dart";
import "package:presentor_test/src/deck/deck_film.dart";
import "package:presentor_test/src/deck/deck_handout.dart";
import "package:presentor_test/src/deck/deck_list.dart";
import "package:presentor_test/src/deck/deck_session.dart";
import "package:presentor_test/src/deck/deck_shoot.dart";
import "package:presentor_test/src/fonts.dart";
import "package:presentor_test/src/shared_work.dart";
import "package:presentor_timing/host.dart";

/// The Flutter side of `presentor list`, `check`, `shoot`, `film` and the
/// handout: looks at the slides of [decks] headless, as one request asks, and writes what it found into
/// the request's output folder.
///
/// The command line writes the request as JSON to
/// the file at [request], generates a test file per [worker] that calls this
/// with every deck it can show, and runs them with one `flutter test`. The
/// workers share the run ([SharedWork]), and the first writes `report.txt`,
/// for people and agents to read, and `report.json`, next to the pictures
/// they made.
///
/// Call it from the `main` of a test file.
void runDeckTool(
  Map<String, Deck> decks, {
  required String request,
  int worker = 0,
}) => _declare((tester) => _runAsked(tester, decks, request, worker));

void _declare(WidgetTesterCallback body) {
  setUpAll(loadAppFonts);
  testWidgets("deck tool", timeout: Timeout.none, body);
}

/// Does the part of [worker] in the request in the file at [request].
Future<void> _runAsked(
  WidgetTester tester,
  Map<String, Deck> decks,
  String request,
  int worker,
) async {
  final asked = DeckRequest.fromJson(
    jsonDecode(File(request).readAsStringSync()) as Map<String, Object?>,
  );
  final shared = Directory("${asked.out}/${FilmProgress.shared}");
  final work = SharedWork(shared, worker)..reach(FilmProgress.began);
  await _runShared(tester, decks, asked, work);
}

/// Runs one [request] of the deck tool ([runDeckTool]) on its deck of
/// [decks] with [tester], and writes `report.txt` and `report.json` into
/// its output folder. The deck plays what the request's studio file gives
/// it, read once ([StudioLayer]).
Future<void> runDeckRequest(
  WidgetTester tester,
  Map<String, Deck> decks,
  DeckRequest request,
) async {
  final folder = Directory("${request.out}/${FilmProgress.shared}")
    ..createSync(recursive: true);
  try {
    await _runShared(tester, decks, request, SharedWork(folder, 0));
  } finally {
    folder.deleteSync(recursive: true);
  }
}

/// Does this worker's part of [request] in [work], and writes the report when
/// it leads.
Future<void> _runShared(
  WidgetTester tester,
  Map<String, Deck> decks,
  DeckRequest request,
  SharedWork work,
) async {
  try {
    await _runWorker(tester, decks, request, work);
  } on Object catch (error) {
    work.fail(error);
    rethrow;
  } finally {
    work.close();
  }
}

Future<void> _runWorker(
  WidgetTester tester,
  Map<String, Deck> decks,
  DeckRequest request,
  SharedWork work,
) async {
  final library = switch (request.libraryFile) {
    final path? => StudioStore.read(
      path,
      (store) => store.library,
      schema: StudioSchema.library,
    ),
    null => SoundLibrary.none,
  };
  StudioLayer studioOf(String? file) =>
      (file == null
              ? StudioLayer.none
              : StudioStore.read(file, (store) => store.layer))
          .withLibrary(library);
  final out = Directory(request.out!)..createSync(recursive: true);
  Future<ToolReport?> reportOf(Deck deck, String? studioFile) {
    final layer = studioOf(studioFile);
    return DeckSession(
      tester,
      deck
          .withStudio(
            StudioLayer(
              layer.settings.merge(request.tried),
              layer.clips,
              library: library,
            ),
          )
          .copyWith(secrets: request.reveal ? false : null),
      request,
      out,
      work,
    ).run();
  }

  final ToolReport? report;
  if (request.deck case final id?) {
    final deck =
        decks[id] ??
        (throw ArgumentError(
          'No deck "$id"; known decks: ${decks.keys.join(", ")}',
        ));
    report = await reportOf(
      deck,
      request.take == null ? request.studioFile : null,
    );
  } else {
    final reports = {
      for (final MapEntry(key: id, value: deck) in decks.entries)
        id: (await reportOf(deck, request.studioFiles?[id]))!,
    };
    report = ToolReport("", {
      "talks": {
        for (final MapEntry(key: id, value: report) in reports.entries)
          id: report.json,
      },
    });
  }
  if (report == null) return;
  File("${out.path}/report.txt").writeAsStringSync("${report.text}\n");
  File(
    "${out.path}/report.json",
  ).writeAsStringSync(const JsonEncoder.withIndent("  ").convert(report.json));
}

/// A deck made of whatever a sketch file declares as its `sketch`: a [Deck],
/// a [Slide] or a list of slides, for a command that is given the file in place of a talk.
Deck sketchDeck(Object? sketch) => switch (sketch) {
  final Deck deck => deck,
  final Slide slide => Deck(title: "Sketch", slides: [slide]),
  final List<Slide> slides => Deck(title: "Sketch", slides: slides),
  _ => throw ArgumentError(
    "A sketch file declares `sketch` as a Deck, a Slide or a List<Slide>, "
    "not ${sketch.runtimeType}",
  ),
};

extension on DeckSession {
  /// Does this worker's part of the request and returns the report of the
  /// whole run, or `null` when another worker leads it.
  Future<ToolReport?> run() async {
    if (request.command == DeckCommand.film && request.take != null) {
      return filmTake();
    }
    final report = switch (request.command) {
      DeckCommand.list => await list(),
      DeckCommand.shoot => await shoot(),
      DeckCommand.check => await check(),
      DeckCommand.handout => await handout(),
      DeckCommand.timeline => timeline(),
      DeckCommand.film => await filmLoop(),
    };
    return report == null ? null : withUnreached(report);
  }
}

/// [runDeckTool] in an app, where Flutter draws on the graphics card. This
/// [worker] says in the folder of the run that it started
/// ([FilmProgress.startOf]), before any code of the [decks], and how it ended
/// ([FilmProgress.endOf]), also when that code fails. When it cannot even say
/// that, the app ends.
///
/// Call it from the `main` of an app.
void runDeckToolOnCard(
  Map<String, Deck> Function() decks, {
  required String request,
  int worker = 0,
}) {
  if (Platform.environment[FilmProgress.home] case final home?) {
    Timer.periodic(2.seconds, (_) {
      if (!Directory(home).existsSync()) exit(0);
    });
  }
  void say(String name, String text) {
    final folder = p.join(File(request).parent.path, FilmProgress.shared);
    try {
      File(p.join(folder, name)).replaceWithString(text);
    } on FileSystemException catch (error) {
      stderr.writeln(
        "Error: The app that draws could not say how far it is: $error",
      );
      exit(1);
    }
  }

  CardBinding();
  var isDone = false;
  String? wrong;
  final report = reportTestException;
  reportTestException = (details, description) {
    wrong ??= "Error: ${details.exception}\n\n${details.stack}";
    report(details, description);
  };
  _declare((tester) async {
    await _runAsked(tester, decks(), request, worker);
    isDone = true;
  });
  tearDownAll(
    () => say(
      FilmProgress.endOf(worker),
      wrong ?? (isDone ? FilmProgress.succeeded : "Error: It could not begin."),
    ),
  );
  say(FilmProgress.startOf(worker), "");
}

extension on DeckRequest {
  /// The settings to play with, each with its first value.
  Overrides get tried => Overrides({
    for (final text in tries)
      if (TriedSetting.parse(text) case final tried)
        tried.cell: tried.values.first,
  });
}
