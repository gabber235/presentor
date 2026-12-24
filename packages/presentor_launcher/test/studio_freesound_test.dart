import "dart:async";
import "dart:convert";
import "dart:io";
import "dart:math";
import "dart:ui" as ui;

import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:path/path.dart" as p;
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_freesound.dart";
import "package:presentor_launcher/src/studio/studio_freesound_preview.dart";
import "package:presentor_launcher/src/studio/studio_freesound_results.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio/studio_sound_ideas.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_studio/testing.dart";

final _tone = wavOf([
  for (var i = 0; i < 9600; i++) (sin(i / 8) * 8000).round(),
], rate: 48000);

/// A transport that reaches no network: it answers a search with [results]
/// and a preview with a short tone, and remembers what it was asked.
class _Transport implements FreesoundTransport {
  _Transport({this.apiKey = "made-up-key"});

  @override
  final String? apiKey;

  List<Object?> results = [];

  /// What it answers to a query or a sound to be like, over [results].
  final answers = <String, List<Object?>>{};

  /// The queries and sounds it was asked for.
  List<String> get searched => [
    for (final ask in asked)
      if (ask.uri.path.startsWith("/apiv2/")) _about(ask.uri),
  ];

  static String _about(Uri uri) => switch (uri.queryParameters) {
    {"similar_to": final id} => "like $id",
    final asks => "${asks["query"]}",
  };
  final asked = <({Uri uri, Map<String, String> headers, int maxBytes})>[];
  final discarded = <String>[];

  /// The temporary files written and not discarded yet.
  final live = <String>{};

  /// The most temporary files there were at once.
  int mostLive = 0;

  /// The picture of a waveform it answers with.
  Uint8List? picture;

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
      return utf8.encode(
        jsonEncode({"count": 1, "results": answers[_about(uri)] ?? results}),
      );
    }
    if (picture case final picture? when uri.path.endsWith(".png")) {
      return picture;
    }
    await holding?.future;
    return _tone;
  }

  /// When set, a preview comes in through it, and one from later on through
  /// [ahead], or else as a single byte.
  StreamController<Uint8List>? coming;
  StreamController<Uint8List>? ahead;

  /// The first bytes the previews were asked from.
  final opened = <int>[];

  @override
  Future<({int? size, Stream<Uint8List> bytes})> open(
    Uri uri, {
    required int maxBytes,
    int from = 0,
  }) async {
    opened.add(from);
    if (coming case final coming?) {
      asked.add((uri: uri, headers: const {}, maxBytes: maxBytes));
      return (
        size: 1000,
        bytes: from == 0
            ? coming.stream
            : ahead?.stream ?? Stream.value(Uint8List(1)),
      );
    }
    final all = await get(uri, maxBytes: maxBytes);
    return (size: all.length, bytes: Stream.value(all.sublist(from)));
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
  String? wave,
  num? rating,
  int? votes,
  int? saves,
  num? loudness,
}) => {
  "loudness": ?loudness,
  "avg_rating": ?rating,
  "num_ratings": ?votes,
  "num_downloads": ?saves,
  "id": id,
  "name": name ?? "Door  slam${String.fromCharCode(0x202E)}\n",
  "username": "maker",
  "license": license,
  "duration": duration,
  "previews": {"preview-hq-mp3": preview},
  if (wave != null) "images": {"waveform_l": wave},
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

const TalkAround alone = (lead: Duration.zero, tail: Duration.zero);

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

  test("results come best first by match, rating and downloads", () async {
    transport.results = [
      _result(id: 1),
      _result(id: 2, rating: 5, votes: 1, saves: 3),
      _result(id: 3, rating: 4.4, votes: 1676, saves: 211304),
      _result(id: 4, rating: 2.1, votes: 40, saves: 90000),
      _result(id: 5, rating: 3, votes: -2),
    ];
    expect(
      [for (final hit in await freesound.search("whoosh")) hit.id],
      [3, 2, 1, 5],
      reason:
          "a sound many liked should come first, one high rating should count "
          "for little, and one many disliked should be gone",
    );
  });

  test("an answer of a language model is read as names of sounds", () {
    expect(
      soundIdeasIn("1. Whoosh, riser\n- pop, whoosh, C4!, a b c d e, Thud."),
      ["whoosh", "riser", "pop", "thud"],
      reason: "only plain names should be searched for, once each",
    );
  });

  group("words that find little", () {
    FreesoundFinder finderWith(SoundIdeas? ideas) {
      final finder = FreesoundFinder(
        freesound,
        onAdd: (_, _) async {},
        ideas: ideas,
      );
      addTearDown(finder.dispose);
      return finder;
    }

    List<int> ids(FreesoundFinder finder) => [
      for (final hit in finder.hits) hit.id,
    ];

    setUp(() {
      transport.answers.addAll({
        "queue fills up": [],
        "bubble": [_result(id: 1), _result(id: 2)],
        "riser": [_result(id: 3), _result(id: 1)],
        "gravity": [],
        "like 3": [_result(id: 3), _result(id: 9)],
      });
    });

    test("are searched for as the sounds they call for", () async {
      final finder = finderWith((_) async => ["bubble", "riser", "gravity"]);
      await finder.search("queue fills up");
      expect(ids(finder), [
        1,
        3,
        2,
      ], reason: "each idea should give its best before its second best");
      expect(finder.ideas, [
        "bubble",
        "riser",
      ], reason: "an idea that finds nothing should not be offered");
      final asks = transport.asked.length;
      await finder.choose("riser");
      expect(ids(finder), [
        3,
        1,
      ], reason: "a chosen idea should show only what it found");
      await finder.choose(null);
      expect(
        (ids(finder).length, transport.asked.length),
        (3, asks),
        reason: "narrowing should ask Freesound nothing again",
      );
    });

    test("are searched for word by word where nothing names sounds", () async {
      final finder = finderWith(null);
      await finder.search("queue fills up");
      expect(transport.searched, [
        "queue fills up",
        "queue",
        "fills",
      ], reason: "a machine without a language model should still find sounds");
    });

    test("stop at the words that were typed last", () async {
      final slow = Completer<List<String>>();
      final finder = finderWith(
        (words) => words == "door" ? Future.value([]) : slow.future,
      );
      final first = finder.search("queue fills up");
      await finder.search("door");
      slow.complete(["bubble"]);
      await first;
      expect(
        (finder.words, transport.searched.contains("bubble")),
        ("door", false),
        reason: "late ideas should not take over a newer search",
      );
    });

    test("a result leads to the sounds like it, and back", () async {
      final finder = finderWith((_) async => ["bubble", "riser"]);
      await finder.search("queue fills up");
      await finder.like(finder.hits[1]);
      expect(
        [transport.searched.last, ids(finder)],
        ["like 3", isNot(contains(3))],
        reason: "the sounds like it should show without itself",
      );
      expect(ids(finder), [9], reason: "Freesound names what is alike");
      await finder.like(null);
      expect(ids(finder), [
        1,
        3,
        2,
      ], reason: "closing it should show the search again");
    });
  });

  test("a search with plenty of results only offers its ideas", () async {
    transport.results = [for (var id = 1; id < 20; id++) _result(id: id)];
    final finder = FreesoundFinder(
      freesound,
      onAdd: (_, _) async {},
      ideas: (_) async => ["whoosh", "swish"],
    );
    addTearDown(finder.dispose);
    await finder.search("whoosh");
    expect(
      [transport.searched.length, finder.ideas],
      [
        1,
        ["swish"],
      ],
      reason: "a good word should be searched for alone",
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
    final path = await freesound.download(FreesoundPreview(transport, hit));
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

  testWidgets("the picture of a waveform is read as how loud its parts are", (
    tester,
  ) async {
    final picture = await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      for (final (x, height) in [2.0, 22.0, 12.0].indexed) {
        canvas.drawRect(
          Rect.fromLTWH(x.toDouble(), (40 - height) / 2, 1, height),
          Paint()..color = const Color(0xFF5DD447),
        );
      }
      final image = await recorder.endRecording().toImage(3, 40);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      return bytes!.buffer.asUint8List();
    });
    transport
      ..picture = picture
      ..results = [
        _result(wave: "https://cdn.freesound.org/displays/42_wave_M.png"),
        _result(id: 43, wave: "https://evil.example/43.png"),
      ];
    final hits = await freesound.search("door");
    expect(await tester.runAsync(() => freesound.wave(hits.first)), [
      0,
      1,
      .5,
    ], reason: "each column should be as loud as it is high");
    final asked = transport.asked.length;
    expect(
      await freesound.wave(hits.last),
      isNull,
      reason: "a picture elsewhere should not be read",
    );
    expect(
      transport.asked,
      hasLength(asked),
      reason: "nothing should be asked of another host",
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

  group("the search in the browser", () {
    late List<({StudioSound sound, String path, bool there})> adds;
    late List<({String path, Duration from, Duration length})> played;
    late List<({int first, Duration length, double? loudness})> streamed;
    late int stops;
    late FreesoundFinder finder;

    Future<void> open(
      WidgetTester tester,
      _Transport transport, {
      bool listens = true,
      String query = "door",
      StateError? refusing,
      Widget Function(Widget child)? around,
    }) async {
      played = [];
      streamed = [];
      stops = 0;
      adds = [];
      finder = FreesoundFinder(
        Freesound(transport, _read),
        onAdd: (sound, path) async {
          if (refusing != null) throw refusing;
          adds.add((sound: sound, path: path, there: File(path).existsSync()));
        },
        player: !listens
            ? null
            : (
                play: (path, from, length, _) async {
                  played.add((path: path, from: from, length: length));
                  return alone;
                },
                stream: (bytes, length, sound) async {
                  final pieces = StreamIterator(bytes);
                  if (!await pieces.moveNext()) return alone;
                  streamed.add((
                    first: pieces.current.length,
                    length: length,
                    loudness: sound?.loudness,
                  ));
                  unawaited(pieces.cancel());
                  return alone;
                },
                stop: () async => stops++,
                peaks: (path, count) async => List.filled(count, 0.5),
              ),
      );
      final results = SizedBox(
        width: 240,
        child: SingleChildScrollView(
          child: FreesoundResults(
            finder: finder,
            query: query,
            onSearch: finder.search,
            onAdd: finder.add,
            added: (_) => null,
            onListen: finder.listen,
            onJump: (hit, from) => finder.listen(hit, from: from),
          ),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: Scaffold(body: around?.call(results) ?? results),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> press(WidgetTester tester, String key) async {
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }

    Future<void> search(WidgetTester tester) async {
      unawaited(finder.search("door"));
      await tester.pumpAndSettle();
    }

    /// Presses play or stop and waits for the audio, not for the end of it.
    Future<void> listen(WidgetTester tester, int id) async {
      await tester.tap(find.byKey(ValueKey("freesound:play:$id")));
      for (var frame = 0; frame < 5; frame++) {
        await tester.pump(16.ms);
      }
    }

    Finder play(int id) => find.byKey(ValueKey("freesound:play:$id"));

    Iterable<Uri> previews() => [
      for (final ask in transport.asked)
        if (!ask.uri.path.startsWith("/apiv2/")) ask.uri,
    ];

    testWidgets("saved credentials override the environment until removed", (
      tester,
    ) async {
      final store = _Store(apiKey: "environment")..saved = "previous";
      addTearDown(store.delete);
      await open(tester, store);
      await press(tester, "freesound:options");
      await press(tester, "freesound:key:edit");
      final field = find.byKey(const ValueKey("freesound:key"));
      expect(
        tester.widget<TextField>(field).obscureText,
        isTrue,
        reason: "The editor must mask credentials",
      );
      await tester.enterText(field, "replacement");
      await tester.tap(find.text("Save key"));
      await tester.pumpAndSettle();
      expect(
        store.saved,
        "replacement",
        reason: "The replacement persists locally",
      );
      expect(store.asked, isEmpty, reason: "Saving never sends a request");
      await search(tester);
      expect(
        store.asked.last.headers["Authorization"],
        "Token replacement",
        reason: "Search uses the saved credential",
      );

      await press(tester, "freesound:options");
      await press(tester, "freesound:key:edit");
      await tester.tap(find.text("Remove key"));
      await tester.pumpAndSettle();
      expect(store.saved, isNull, reason: "Removing deletes the credential");
      await search(tester);
      expect(
        store.asked.last.headers["Authorization"],
        "Token environment",
        reason: "Without a saved key the environment's is used again",
      );
      finder.dispose();
    });

    testWidgets("Enter saves the key and goes no further", (tester) async {
      final store = _Store(apiKey: null);
      addTearDown(store.delete);
      var enters = 0;
      await open(
        tester,
        store,
        around: (child) => CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.enter): () => enters++,
          },
          child: child,
        ),
      );
      await tester.enterText(
        find.byKey(const ValueKey("freesound:key")),
        "typed",
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(
        (store.saved, enters),
        ("typed", 0),
        reason: "what is around the search should not take Enter for its own",
      );
      finder.dispose();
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
      finder.dispose();
    });

    testWidgets("a key of the environment asks for nothing", (tester) async {
      final store = _Store(apiKey: "environment");
      addTearDown(store.delete);
      await open(tester, store);
      expect(
        find.byKey(const ValueKey("freesound:key")),
        findsNothing,
        reason: "a key that is there should not be asked for",
      );
      expect(
        store.asked,
        isEmpty,
        reason: "nothing should be sent before a search",
      );
      await press(tester, "freesound:options");
      await press(tester, "freesound:key:edit");
      expect(
        find.textContaining("is sent to freesound.org"),
        findsOneWidget,
        reason: "what a search sends should be there to read beside the key",
      );
      finder.dispose();
    });

    testWidgets("without a key says where to get one and searches nothing", (
      tester,
    ) async {
      final keyless = _Transport(apiKey: null);
      addTearDown(keyless.delete);
      await open(tester, keyless);
      await search(tester);
      expect(
        keyless.asked,
        isEmpty,
        reason: "without a key nothing should be asked of Freesound",
      );
      expect(
        find.textContaining("freesound.org/apiv2/apply"),
        findsOneWidget,
        reason: "the way to a key should be named",
      );
      expect(
        find.textContaining("is sent to freesound.org"),
        findsOneWidget,
        reason: "what a search sends should be told before a key is saved",
      );
      finder.dispose();
    });

    testWidgets("a suggestion searches for its words", (tester) async {
      await open(tester, transport, query: "");
      await tester.tap(find.text("whoosh"));
      await tester.pumpAndSettle();
      expect(
        transport.asked.single.uri.queryParameters["query"],
        "whoosh",
        reason: "a pressed suggestion should be what is searched for",
      );
      finder.dispose();
    });

    testWidgets("a length limit searches again for shorter sounds", (
      tester,
    ) async {
      await open(tester, transport);
      await search(tester);
      await press(tester, "freesound:options");
      await press(tester, "freesound:length:hit");
      expect(
        transport.asked.last.uri.queryParameters["filter"],
        'license:"Creative Commons 0" duration:[0 TO 2]',
        reason: "a limit should ask Freesound for CC0 sounds of that length",
      );
      expect(
        finder.words,
        transport.asked.last.uri.queryParameters["query"],
        reason: "a limit should keep the words of the search",
      );
      finder.dispose();
    });

    testWidgets("adds a result with its temporary file, then deletes it", (
      tester,
    ) async {
      transport.results = [_result()];
      await open(tester, transport);
      await search(tester);
      expect(
        find.text("Door slam"),
        findsOneWidget,
        reason: "a search should list what it found",
      );
      await press(tester, "freesound:add:42");
      expect(
        adds.single.there,
        isTrue,
        reason: "the temporary file should exist while it is added",
      );
      expect(transport.discarded, [
        adds.single.path,
      ], reason: "the temporary file should be deleted once it is added");
      finder.dispose();
    });

    testWidgets("a sound that could not be added says so and leaves no file", (
      tester,
    ) async {
      transport.results = [_result()];
      await open(tester, transport, refusing: StateError("locked"));
      await search(tester);
      await press(tester, "freesound:add:42");
      expect(
        find.text("The sound could not be added"),
        findsOneWidget,
        reason: "a failed add should be visible",
      );
      expect(
        transport.live,
        isEmpty,
        reason: "a failed add should leave no temporary file",
      );
      finder.dispose();
    });

    testWidgets("downloads a preview only when its play button is pressed, "
        "plays all of it and adds from the same file", (tester) async {
      transport.results = [_result(duration: 30)];
      await open(tester, transport);
      await search(tester);
      expect(
        previews(),
        isEmpty,
        reason: "listing results should download no preview",
      );

      await listen(tester, 42);
      expect(
        played.single.length,
        30.seconds,
        reason: "a long sound should play to its end",
      );
      await tester.pump(30.seconds);
      await tester.pump();
      expect(stops, 1, reason: "the audio should be let go after it played");
      expect(
        finder.listening,
        isNull,
        reason: "the button should offer to play again once it ended",
      );

      await press(tester, "freesound:add:42");
      expect(
        previews(),
        hasLength(1),
        reason: "an add should use the preview already downloaded",
      );
      expect(
        adds.single.path,
        played.single.path,
        reason: "the added file should be the one that was heard",
      );
      finder.dispose();
    });

    testWidgets("playing another result stops the first and keeps one "
        "temporary file, and closing deletes it", (tester) async {
      transport.results = [
        _result(duration: 30),
        _result(id: 43, duration: 30),
      ];
      await open(tester, transport);
      await search(tester);
      await listen(tester, 42);
      await listen(tester, 43);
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

      await listen(tester, 43);
      expect(stops, 2, reason: "the same button should stop what plays");
      expect(played, hasLength(2), reason: "a stop should start nothing");

      await tester.pumpWidget(const SizedBox());
      finder.dispose();
      await tester.pumpAndSettle();
      expect(
        transport.live,
        isEmpty,
        reason: "closing should delete the downloaded preview",
      );
    });

    testWidgets("a press on the waveform plays on from there", (tester) async {
      transport.results = [_result(duration: 30)];
      await open(tester, transport);
      await search(tester);
      await listen(tester, 42);
      final wave = find.byKey(const ValueKey("freesound:wave:42"));
      Future<void> jump(double part) async {
        final box = tester.getRect(wave);
        await tester.tapAt(box.centerLeft + Offset(box.width * part, 0));
        for (var frame = 0; frame < 5; frame++) {
          await tester.pump(16.ms);
        }
      }

      await jump(.5);
      expect(played.last, (
        path: played.first.path,
        from: 15.seconds,
        length: 15.seconds,
      ), reason: "half way the waveform should play on from half way");
      expect(
        finder.heard,
        42,
        reason: "a jump should keep the result playing, not stop it",
      );
      await tester.pump(7.seconds);
      await jump(.9);
      expect(
        played.last.length.inMilliseconds,
        closeTo(3000, 1),
        reason: "a jump near the end should play what is left",
      );
      await tester.pump(2.seconds);
      expect(
        finder.heard,
        42,
        reason: "the end of the earlier start should not end the jump",
      );
      expect(
        previews(),
        hasLength(1),
        reason: "a jump should use the preview already downloaded",
      );
      await tester.pump(1100.ms);
      expect(
        finder.listening,
        isNull,
        reason: "the preview should end when its sound does",
      );
      await tester.pumpWidget(const SizedBox());
      finder.dispose();
      await tester.pumpAndSettle();
    });

    testWidgets("a long result is heard while it still comes in, jumps ahead "
        "of what is in, and is added once it is whole", (tester) async {
      transport.results = [_result(duration: 100, loudness: -24)];
      final coming = transport.coming = StreamController();
      await open(tester, transport);
      await search(tester);
      await listen(tester, 42);
      expect(
        [finder.listening, finder.heard],
        [42, null],
        reason: "nothing should be said to sound before a byte is in",
      );
      coming.add(Uint8List.sublistView(_tone, 0, 200));
      await tester.pump();
      await tester.pump();
      expect(
        [finder.heard, streamed.single.first, played],
        [42, 200, isEmpty],
        reason: "the first bytes should be heard without the rest",
      );
      expect(
        streamed.single.loudness,
        -20,
        reason: "it should be levelled by what Freesound says of it",
      );

      finder.listen(finder.hits.single, from: 10.seconds);
      await tester.pump();
      await tester.pump();
      expect(
        [streamed.last.first, transport.opened],
        [
          100,
          [0],
        ],
        reason: "a jump to what is in should ask for nothing",
      );
      finder.listen(finder.hits.single, from: 80.seconds);
      await tester.pump();
      await tester.pump();
      expect(
        [streamed.last.first, transport.opened],
        [
          1,
          [0, 800],
        ],
        reason: "a jump ahead should ask for the part from there on",
      );

      unawaited(finder.add(finder.hits.single));
      await tester.pump();
      expect(adds, isEmpty, reason: "half a sound should not be added");
      coming.add(Uint8List.sublistView(_tone, 200));
      unawaited(coming.close());
      await tester.pumpAndSettle();
      expect(
        [adds.length, transport.opened.length],
        [1, 2],
        reason: "an add should wait for the preview that is coming in",
      );
      finder.dispose();
    });

    testWidgets("another result does not wait for a long one to come in", (
      tester,
    ) async {
      transport.results = [
        _result(duration: 100, loudness: -24),
        _result(id: 43),
      ];
      final coming = transport.coming = StreamController();
      await open(tester, transport);
      await search(tester);
      await listen(tester, 42);
      coming.add(Uint8List(200));
      await tester.pump();
      transport.coming = null;
      await listen(tester, 43);
      expect(
        [finder.heard, coming.hasListener],
        [43, false],
        reason: "the long one should stop coming in for the next",
      );
      finder.dispose();
      await tester.pumpAndSettle();
    });

    testWidgets("a press on stop does not wait for a long one that stalls", (
      tester,
    ) async {
      transport.results = [_result(duration: 100, loudness: -24)];
      final coming = transport.coming = StreamController();
      await open(tester, transport);
      await search(tester);
      await listen(tester, 42);
      await listen(tester, 42);
      expect(
        [finder.listening, finder.problem, stops],
        [null, null, 1],
        reason: "the stop should be heard while no byte is in",
      );
      coming.add(Uint8List(200));
      await tester.pumpAndSettle();
      expect(
        [streamed, finder.heard],
        [isEmpty, null],
        reason: "bytes that come in after the stop should not sound",
      );
      await listen(tester, 42);
      expect(
        [finder.heard, transport.opened],
        [
          42,
          [0],
        ],
        reason: "what came in should be there for the next press",
      );
      finder.dispose();
      await tester.pumpAndSettle();
    });

    testWidgets("closing lets go of a part that is fetched by itself", (
      tester,
    ) async {
      transport.results = [_result(duration: 100, loudness: -24)];
      final coming = transport.coming = StreamController();
      final ahead = transport.ahead = StreamController();
      await open(tester, transport);
      await search(tester);
      await listen(tester, 42);
      coming.add(Uint8List(200));
      await tester.pump();
      finder.listen(finder.hits.single, from: 80.seconds);
      await tester.pump();
      await tester.pump();
      expect(
        ahead.hasListener,
        isTrue,
        reason: "the part from there on should be fetched",
      );
      finder.dispose();
      await tester.pump();
      expect(
        [coming.hasListener, ahead.hasListener],
        [false, false],
        reason: "nothing should come in once the search is closed",
      );
    });

    testWidgets("a preview that breaks off says so and can be tried again", (
      tester,
    ) async {
      transport.results = [_result(duration: 100, loudness: -24)];
      final broken = transport.coming = StreamController();
      await open(tester, transport);
      await search(tester);
      await listen(tester, 42);
      broken.addError(const SocketException("gone"));
      await tester.pump();
      await tester.pump();
      expect(
        [finder.problem, finder.listening],
        ["Freesound could not be reached", null],
        reason: "a failure before any sound should be told",
      );
      final again = transport.coming = StreamController();
      await listen(tester, 42);
      again.add(Uint8List(200));
      await tester.pump();
      await tester.pump();
      expect(finder.heard, 42, reason: "a second press should fetch it anew");
      finder.dispose();
      await tester.pumpAndSettle();
    });

    testWidgets("closing while a preview downloads plays nothing and leaves "
        "no file", (tester) async {
      transport.results = [_result()];
      await open(tester, transport);
      await search(tester);
      transport.holding = Completer();
      await tester.tap(play(42));
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      finder.dispose();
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
        find.byKey(const ValueKey("freesound:add:42")),
        findsOneWidget,
        reason: "a result should still be added without a player",
      );
      finder.dispose();
    });
  });
}
