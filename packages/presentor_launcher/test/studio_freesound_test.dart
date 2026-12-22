import "dart:async";
import "dart:convert";
import "dart:io";
import "dart:math";
import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:path/path.dart" as p;
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_freesound.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_studio/testing.dart";

/// A transport that reaches no network: it answers a search with [results]
/// and a preview with a short tone, and remembers what it was asked.
class _Transport implements FreesoundTransport {
  _Transport({this.apiKey = "made-up-key"});

  @override
  final String? apiKey;

  List<Object?> results = [];
  final asked = <({Uri uri, Map<String, String> headers, int maxBytes})>[];
  final discarded = <String>[];

  /// The temporary files written and not discarded yet.
  final live = <String>{};

  /// The most temporary files there were at once.
  int mostLive = 0;

  /// When set, a preview download ends only once it completes.
  Completer<void>? holding;
  final _folder = Directory.systemTemp.createTempSync("freesound_test");

  @override
  Future<Uint8List> get(
    Uri uri, {
    required int maxBytes,
    Map<String, String> headers = const {},
  }) async {
    asked.add((uri: uri, headers: headers, maxBytes: maxBytes));
    if (uri.path.startsWith("/apiv2/")) {
      return utf8.encode(jsonEncode({"count": 1, "results": results}));
    }
    await holding?.future;
    return wavOf([
      for (var i = 0; i < 9600; i++) (sin(i / 8) * 8000).round(),
    ], rate: 48000);
  }

  @override
  Future<String> writeTemp(String name, List<int> bytes) async {
    final file = File(p.join(_folder.path, name))..writeAsBytesSync(bytes);
    live.add(file.path);
    mostLive = max(mostLive, live.length);
    return file.path;
  }

  @override
  Future<void> discard(String path) async {
    discarded.add(path);
    live.remove(path);
    File(path).deleteSync();
  }

  void delete() => _folder.deleteSync(recursive: true);
}

/// A transport whose search answer is no JSON.
class _OddAnswer extends _Transport {
  @override
  Future<Uint8List> get(
    Uri uri, {
    required int maxBytes,
    Map<String, String> headers = const {},
  }) async => utf8.encode("<html>busy</html>");
}

Map<String, Object?> _result({
  int id = 42,
  String? name,
  String license = "http://creativecommons.org/publicdomain/zero/1.0/",
  String preview = "https://cdn.freesound.org/previews/0/42_1-hq.mp3",
  num duration = 0.2,
}) => {
  "id": id,
  "name": name ?? "Door  slam${String.fromCharCode(0x202E)}\n",
  "username": "maker",
  "license": license,
  "duration": duration,
  "previews": {"preview-hq-mp3": preview},
};

Future<StudioSound> _read(String path) async =>
    File(path).measuredWav(name: p.basenameWithoutExtension(path));

class _Store extends _Transport implements FreesoundKeyStore {
  _Store({super.apiKey});
  String? saved;
  bool locked = false;
  @override
  Future<String?> readKey() async => saved;
  @override
  Future<void> saveKey(String value) async {
    if (locked) throw StateError(value);
    saved = value;
  }

  @override
  Future<void> removeKey() async {
    saved = null;
  }
}

void main() {
  late _Transport transport;
  late Freesound freesound;

  setUp(() {
    transport = _Transport();
    freesound = Freesound(transport, _read);
  });
  tearDown(() => transport.delete());

  test("a search asks Freesound's API for CC0 sounds with the key in a "
      "header", () async {
    transport.results = [_result()];
    final hits = await freesound.search("  door  ");

    final asked = transport.asked.single;
    expect(
      "${asked.uri.scheme}://${asked.uri.host}${asked.uri.path}",
      "https://freesound.org/apiv2/search/",
      reason: "a search should go to Freesound's API over HTTPS",
    );
    expect(
      asked.uri.queryParameters,
      containsPair("filter", 'license:"Creative Commons 0"'),
      reason: "a search should ask for CC0 sounds only",
    );
    expect(
      asked.uri.queryParameters["query"],
      "door",
      reason: "a search should send the trimmed words",
    );
    expect(
      asked.uri.query.contains("made-up-key"),
      isFalse,
      reason: "the key should never be part of an address",
    );
    expect(asked.headers, {
      "Authorization": "Token made-up-key",
    }, reason: "the key should travel in the authorization header");
    expect(
      asked.maxBytes,
      Freesound.searchBytes,
      reason: "a search answer should be capped",
    );
    expect(
      hits.single.name,
      "Door slam",
      reason: "a name should lose its control characters and extra spaces",
    );
    expect(
      hits.single.source,
      "https://freesound.org/s/42/",
      reason: "the source should be built from the id alone",
    );
  });

  test("a result that is not CC0, not on Freesound's hosts or not sound is "
      "left out", () async {
    transport.results = [
      _result(id: 1, license: "https://creativecommons.org/licenses/by/4.0/"),
      _result(id: 2, preview: "https://evil.example/previews/2-hq.mp3"),
      _result(id: 3, preview: "http://cdn.freesound.org/previews/3-hq.mp3"),
      _result(id: 4, preview: "https://key@cdn.freesound.org/4-hq.mp3"),
      _result(id: 5, preview: "https://cdn.freesound.org:8443/5-hq.mp3"),
      _result(id: 6, duration: 0),
      "not a sound",
      _result(
        id: 7,
        license: "https://creativecommons.org/publicdomain/zero/1.0/",
      ),
    ];

    expect(
      [for (final hit in await freesound.search("door")) hit.id],
      [7],
      reason: "only the CC0 sound with an allowed HTTPS preview should stay",
    );
  });

  test("a search without a key fails before asking anything", () async {
    final keyless = _Transport(apiKey: null);
    addTearDown(keyless.delete);
    await expectLater(
      Freesound(keyless, _read).search("door"),
      throwsA(isA<FreesoundFailure>()),
      reason: "a search without a key should fail in words",
    );
    expect(
      keyless.asked,
      isEmpty,
      reason: "without a key nothing should be asked of Freesound",
    );
  });

  test("an answer that is no JSON fails in words", () async {
    final odd = _OddAnswer();
    addTearDown(odd.delete);
    await expectLater(
      Freesound(odd, _read).search("door"),
      throwsA(isA<FreesoundFailure>()),
      reason: "an answer that is no JSON should fail in words, not crash",
    );
  });

  test("a download sends no key and gives a measured, credited sound in a "
      "temporary file", () async {
    transport.results = [_result()];
    final hit = (await freesound.search("door")).single;
    final path = await freesound.download(hit);
    final sound = await freesound.measure(hit, path);

    final asked = transport.asked.last;
    expect(
      asked.uri,
      hit.preview,
      reason: "the download should fetch the high quality MP3 preview",
    );
    expect(
      asked.headers,
      isEmpty,
      reason: "the key should never be sent with a media download",
    );
    expect(
      asked.maxBytes,
      Freesound.previewBytes,
      reason: "a preview should be capped",
    );
    expect(
      File(path).existsSync(),
      isTrue,
      reason: "the audio should wait in a temporary file to be saved",
    );
    expect(
      [sound.name, sound.source, sound.license, sound.author],
      ["Door slam", "https://freesound.org/s/42/", "CC0-1.0", "maker"],
      reason: "the sound should carry its name and its credits",
    );
    expect(
      sound.length,
      200.ms,
      reason: "the sound should be measured from its audio",
    );
  });

  test("a failed measure names a missing ffmpeg and repeats no path", () async {
    transport.results = [_result()];
    final hit = (await freesound.search("door")).single;
    Future<StudioSound> failing(String path) async =>
        throw const FormatException(
          "Cannot run /Users/someone/bin/ffprobe. Install ffmpeg to import mp3 "
          "audio.",
        );

    await expectLater(
      Freesound(transport, failing).measure(hit, "unused.mp3"),
      throwsA(
        isA<FreesoundFailure>().having(
          (failure) => failure.message,
          "message",
          allOf(contains("ffmpeg"), isNot(contains("/Users"))),
        ),
      ),
      reason: "a missing ffmpeg should be named without the machine's paths",
    );
  });

  test("the desktop transport leaves no folder when a file cannot be "
      "written", () async {
    Set<String> folders() => {
      for (final entry in Directory.systemTemp.listSync())
        if (p.basename(entry.path).startsWith("presentor_freesound"))
          entry.path,
    };
    final before = folders();
    await expectLater(
      platformFreesound.writeTemp("", const [1, 2, 3]),
      throwsA(isA<FileSystemException>()),
      reason: "a file without a name cannot be written",
    );
    expect(
      folders().difference(before),
      isEmpty,
      reason: "a failed write should take its temporary folder with it",
    );
  });

  test("the desktop transport refuses anything but HTTPS", () async {
    await expectLater(
      platformFreesound.get(Uri.parse("http://localhost/"), maxBytes: 1),
      throwsA(isA<FreesoundFailure>()),
      reason: "a plain HTTP address should fail before any connection",
    );
  });

  group("the dialog", () {
    late List<({StudioSound sound, String path, bool there})> saves;
    StudioSound? closedWith;

    late List<({String path, Duration length})> played;
    late int stops;

    Future<void> open(
      WidgetTester tester,
      _Transport transport, {
      bool listens = true,
    }) async {
      played = [];
      stops = 0;
      saves = [];
      closedWith = null;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                closedWith = await showFreesound(
                  context,
                  freesound: Freesound(transport, _read),
                  onSave: (sound, path) async {
                    saves.add((
                      sound: sound,
                      path: path,
                      there: File(path).existsSync(),
                    ));
                    return true;
                  },
                  player: !listens
                      ? null
                      : (
                          play: (path, length) async =>
                              played.add((path: path, length: length)),
                          stop: () async => stops++,
                        ),
                );
              },
              child: const Text("open"),
            ),
          ),
        ),
      );
      await tester.tap(find.text("open"));
      await tester.pumpAndSettle();
    }

    testWidgets("saved credentials override the environment until removed", (
      tester,
    ) async {
      final store = _Store(apiKey: "environment")..saved = "previous";
      addTearDown(store.delete);
      await open(tester, store);
      Future<void> press(String label) async {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      await press("Replace");
      final field = find.byKey(const ValueKey("freesound:key"));
      expect(
        tester.widget<TextField>(field).obscureText,
        isTrue,
        reason: "The editor must mask credentials",
      );
      await tester.enterText(field, "replacement");
      await press("Save key");
      expect(
        store.saved,
        "replacement",
        reason: "The replacement persists locally",
      );
      expect(store.asked, isEmpty, reason: "Saving never sends a request");
      Future<void> search(String key) async {
        await tester.enterText(
          find.byKey(const ValueKey("freesound:query")),
          "door",
        );
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pumpAndSettle();
        expect(
          store.asked.last.headers["Authorization"],
          "Token $key",
          reason: "Search uses the selected credential",
        );
      }

      await search("replacement");
      await press("Remove");
      await press("Remove key");
      expect(
        store.saved,
        isNull,
        reason: "Confirmation deletes the shared credential",
      );
      await search("environment");
    });

    testWidgets("a key of the environment reads as ready, with a search "
        "field that has room for its text", (tester) async {
      final store = _Store(apiKey: "environment");
      addTearDown(store.delete);
      await open(tester, store);

      expect(
        find.text("API key ready, loaded from your environment"),
        findsOneWidget,
        reason: "a key that was found should not look like one to add",
      );
      expect(
        find.text("Add key"),
        findsNothing,
        reason: "nothing should ask for a key that is already there",
      );
      expect(
        tester.getSize(find.byKey(const ValueKey("freesound:query"))).height,
        greaterThanOrEqualTo(44),
        reason: "the deck's theme should not squash the search field",
      );
    });

    testWidgets("a suggestion searches for its words", (tester) async {
      transport.results = [_result()];
      await open(tester, transport);
      expect(
        transport.asked,
        isEmpty,
        reason: "showing suggestions should send nothing",
      );
      await tester.tap(find.text("whoosh"));
      await tester.pumpAndSettle();
      expect(
        transport.asked.single.uri.queryParameters["query"],
        "whoosh",
        reason: "a pressed suggestion should be what is searched for",
      );
      expect(
        find.text("Door slam"),
        findsOneWidget,
        reason: "a suggestion should list what it found",
      );
    });

    testWidgets("a locked store never echoes a key in the error", (
      tester,
    ) async {
      final store = _Store(apiKey: null)..locked = true;
      addTearDown(store.delete);
      await open(tester, store);
      await tester.enterText(
        find.byKey(const ValueKey("freesound:key")),
        "disposable",
      );
      await tester.tap(find.text("Save key"));
      await tester.pumpAndSettle();
      expect(
        find.textContaining("Could not save the key"),
        findsOneWidget,
        reason: "Failure should be visible",
      );
      expect(
        find.byWidgetPredicate(
          (w) => w is Text && (w.data ?? "").contains("disposable"),
        ),
        findsNothing,
        reason: "Errors may contain secrets",
      );
      expect(store.asked, isEmpty, reason: "A failed write stays offline");
    });

    testWidgets("asks nothing until a search is submitted, and says what a "
        "search sends", (tester) async {
      await open(tester, transport);
      await tester.enterText(
        find.byKey(const ValueKey("freesound:query")),
        "door",
      );
      await tester.pump();

      expect(
        transport.asked,
        isEmpty,
        reason: "typing should send nothing: only a submit searches",
      );
      final about = tester.widget<Text>(
        find.byKey(const ValueKey("freesound:about")),
      );
      expect(
        about.data,
        allOf(contains("API key"), contains("non-commercial"), contains("MP3")),
        reason:
            "the dialog should say what is sent, the API's terms and what "
            "is saved",
      );
    });

    testWidgets("saves a result through onSave, then deletes its temporary "
        "file and closes with the sound", (tester) async {
      transport.results = [_result()];
      await open(tester, transport);
      await tester.enterText(
        find.byKey(const ValueKey("freesound:query")),
        "door",
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(
        find.text("Door slam"),
        findsOneWidget,
        reason: "a submitted search should list what it found",
      );

      await tester.tap(find.byKey(const ValueKey("freesound:save:42")));
      await tester.pumpAndSettle();

      expect(
        saves.single.there,
        isTrue,
        reason: "the temporary file should exist while onSave runs",
      );
      expect(transport.discarded, [
        saves.single.path,
      ], reason: "the temporary file should be deleted once onSave is done");
      expect(
        closedWith?.hash,
        saves.single.sound.hash,
        reason: "the dialog should close with the saved sound",
      );
    });

    testWidgets("without a key explains the setup and the local import, and "
        "offers no search", (tester) async {
      final keyless = _Transport(apiKey: null);
      addTearDown(keyless.delete);
      await open(tester, keyless);

      expect(
        find.byKey(const ValueKey("freesound:query")),
        findsNothing,
        reason: "without a key there should be nothing to search with",
      );
      final about = tester.widget<Text>(
        find.byKey(const ValueKey("freesound:about")),
      );
      expect(
        about.data,
        allOf(contains("FREESOUND_API_KEY"), contains("import")),
        reason: "the dialog should name the variable and the local import",
      );
      expect(
        keyless.asked,
        isEmpty,
        reason: "without a key nothing should be asked of Freesound",
      );
    });

    Future<void> search(WidgetTester tester) async {
      await tester.enterText(
        find.byKey(const ValueKey("freesound:query")),
        "door",
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
    }

    Finder play(int id) => find.byKey(ValueKey("freesound:play:$id"));

    Iterable<Uri> previews() => [
      for (final ask in transport.asked)
        if (!ask.uri.path.startsWith("/apiv2/")) ask.uri,
    ];

    testWidgets("downloads a preview only when its play button is pressed, "
        "plays at most eight seconds and saves from the same file", (
      tester,
    ) async {
      transport.results = [_result(duration: 30)];
      await open(tester, transport);
      await search(tester);
      expect(
        previews(),
        isEmpty,
        reason: "listing results should download no preview",
      );

      await tester.tap(play(42));
      await tester.pumpAndSettle();
      expect(
        played.single.length,
        freesoundListen,
        reason: "a long sound should play for eight seconds at most",
      );
      expect(
        File(played.single.path).existsSync(),
        isTrue,
        reason: "the preview should play from its temporary file",
      );

      await tester.pump(freesoundListen);
      await tester.pump();
      expect(stops, 1, reason: "the audio should be let go after it played");
      expect(
        tester.widget<IconButton>(play(42)).tooltip,
        startsWith("Listen"),
        reason: "the button should offer to play again once it ended",
      );

      await tester.tap(find.byKey(const ValueKey("freesound:save:42")));
      await tester.pumpAndSettle();
      expect(
        previews(),
        hasLength(1),
        reason: "a save should use the preview already downloaded",
      );
      expect(
        saves.single.path,
        played.single.path,
        reason: "the saved file should be the one that was heard",
      );
      expect(
        transport.live,
        isEmpty,
        reason: "the temporary file should be deleted once it is saved",
      );
    });

    testWidgets("playing another result stops the first and keeps one "
        "temporary file, and closing deletes it", (tester) async {
      transport.results = [
        _result(duration: 30),
        _result(id: 43, duration: 30),
      ];
      await open(tester, transport);
      await search(tester);
      await tester.tap(play(42));
      await tester.pumpAndSettle();
      await tester.tap(play(43));
      await tester.pumpAndSettle();

      expect(stops, 1, reason: "the first sound should stop for the second");
      expect(
        [for (final one in played) p.basename(one.path)],
        ["freesound_42.mp3", "freesound_43.mp3"],
        reason: "each press should play its own result",
      );
      expect(
        transport.mostLive,
        1,
        reason: "there should never be two downloaded previews at once",
      );

      await tester.tap(play(43));
      await tester.pumpAndSettle();
      expect(stops, 2, reason: "the same button should stop what plays");
      expect(played, hasLength(2), reason: "a stop should start nothing");

      await tester.tap(find.byKey(const ValueKey("freesound:close")));
      await tester.pumpAndSettle();
      expect(
        transport.live,
        isEmpty,
        reason: "closing should delete the downloaded preview",
      );
    });

    testWidgets("closing while a preview downloads plays nothing and leaves "
        "no file", (tester) async {
      transport.results = [_result()];
      await open(tester, transport);
      await search(tester);
      transport.holding = Completer();
      await tester.tap(play(42));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey("freesound:close")));
      await tester.pumpAndSettle();

      transport.holding!.complete();
      await tester.pumpAndSettle();
      expect(
        played,
        isEmpty,
        reason: "a download that ends after closing should play nothing",
      );
      expect(
        transport.live,
        isEmpty,
        reason: "a download that ends after closing should leave no file",
      );
      expect(
        tester.takeException(),
        isNull,
        reason: "a late download should not touch the closed dialog",
      );
    });

    testWidgets("without a player offers no play button", (tester) async {
      transport.results = [_result()];
      await open(tester, transport, listens: false);
      await search(tester);

      expect(
        play(42),
        findsNothing,
        reason: "a studio that cannot play a file should offer no button",
      );
      expect(
        find.byKey(const ValueKey("freesound:save:42")),
        findsOneWidget,
        reason: "a result should still be saved without a player",
      );
    });
  });
}
