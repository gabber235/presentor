import "dart:async";
import "dart:convert";
import "dart:developer";
import "dart:io";

import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:path/path.dart" as p;
import "package:presentor/presentor.dart";
import "package:presentor_cli/presentor_cli.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_test/src/card_binding.dart";
import "package:presentor_test/src/deck/deck_check.dart";
import "package:presentor_test/src/deck/deck_film.dart";
import "package:presentor_test/src/deck/deck_handout.dart";
import "package:presentor_test/src/deck/deck_inspect.dart";
import "package:presentor_test/src/deck/deck_script.dart";
import "package:presentor_test/src/deck/deck_session.dart";
import "package:presentor_test/src/deck/deck_shoot.dart";
import "package:presentor_test/src/fonts.dart";
import "package:presentor_test/src/shared_work.dart";
import "package:presentor_timing/host.dart";

/// The Flutter side of the `deck` command: renders and inspects the slides
/// of [decks] headless, as one request asks, and writes what it found into
/// the request's output folder.
///
/// The command line front, `presentor deck`, writes the request as JSON to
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
  Future<ToolReport?> reportOf(Deck deck, String? studioFile) => DeckSession(
    tester,
    deck
        .withStudio(studioOf(studioFile))
        .copyWith(secrets: request.reveal ? false : null),
    request,
    out,
    work,
  ).run();
  final ToolReport? report;
  if (request.deck == null && request.command.playsEveryTalk) {
    final reports = {
      for (final MapEntry(key: id, value: deck) in decks.entries)
        id: (await reportOf(deck, request.studioFiles?[id]))!,
    };
    report = ToolReport(
      [
        for (final MapEntry(key: id, value: report) in reports.entries)
          "$id\n${report.text}",
      ].join("\n\n"),
      {
        "talks": {
          for (final MapEntry(key: id, value: report) in reports.entries)
            id: report.json,
        },
      },
    );
  } else {
    final deck =
        decks[request.deck!] ??
        (throw ArgumentError(
          'No deck "${request.deck}"; known decks: ${decks.keys.join(", ")}',
        ));
    report = await reportOf(
      deck,
      request.take == null ? request.studioFile : null,
    );
  }
  if (report == null) return;
  File("${out.path}/report.txt").writeAsStringSync("${report.text}\n");
  File(
    "${out.path}/report.json",
  ).writeAsStringSync(const JsonEncoder.withIndent("  ").convert(report.json));
}

/// A deck made of whatever a sketch file declares as its `sketch`: a [Deck],
/// a [Slide] or a list of slides, for `deck <command> --sketch <file>`.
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
      DeckCommand.list => list(),
      DeckCommand.shoot => await shoot(),
      DeckCommand.lint => await lint(),
      DeckCommand.check => await check(),
      DeckCommand.probe => await probe(),
      DeckCommand.script => await script(),
      DeckCommand.handout => await handout(),
      DeckCommand.timeline => timeline(),
      DeckCommand.film => await filmLoop(),
    };
    return report == null ? null : withUnreached(report);
  }
}

/// [runDeckTool] in an app, where Flutter draws on the graphics card. Once this
/// [worker] is done it says in the folder of the run how it ended
/// ([FilmProgress.endOf]).
///
/// When nothing went wrong it stays, and does the runs that it gets after this
/// one ([FilmProgress.next]), so they need no time to load the code.
///
/// Call it from the `main` of an app.
void runDeckToolOnCard(
  Map<String, Deck> decks, {
  required String request,
  int worker = 0,
}) {
  CardBinding();
  var (now, me) = (request, worker);
  final runs = StreamController<(String, int)>();
  final next = StreamIterator(runs.stream);
  registerExtension(FilmProgress.next, (_, asked) async {
    if (runs.isClosed) {
      return ServiceExtensionResponse.error(
        ServiceExtensionResponse.extensionError,
        "This app draws no more",
      );
    }
    runs.add((asked["request"]!, int.parse(asked["worker"]!)));
    return ServiceExtensionResponse.result("{}");
  });
  void end({required bool succeeded}) {
    final end = p.join(
      File(now).parent.path,
      FilmProgress.shared,
      FilmProgress.endOf(me),
    );
    File(end).replaceWithString(succeeded ? "succeeded" : "failed");
  }

  var succeeded = false;
  final report = reportTestException;
  reportTestException = (details, description) {
    succeeded = false;
    report(details, description);
  };
  _declare((tester) async {
    final tell = FlutterError.onError;
    var isClean = true;
    FlutterError.onError = (details) {
      isClean = false;
      tell?.call(details);
    };
    try {
      while (true) {
        await _runAsked(tester, decks, now, me);
        await tester.pumpWidget(const SizedBox());
        if (!isClean) break;
        end(succeeded: true);
        await tester.runAsync(next.moveNext);
        (now, me) = next.current;
      }
    } finally {
      FlutterError.onError = tell;
      runs.close().ignore();
    }
    succeeded = true;
  });
  tearDownAll(() => end(succeeded: succeeded));
}
