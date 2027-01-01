import "dart:async";
import "dart:convert";
import "dart:io";
import "dart:ui" as ui;

import "package:flutter/services.dart";
import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/launcher_app.dart";
import "package:presentor_launcher/src/opening/folder_picture_io.dart";
import "package:presentor_launcher/src/opening/opening.dart";
import "package:presentor_launcher/src/opening/stored_picture.dart";
import "package:presentor_launcher/src/run_launcher.dart";

Future<ui.Image> _picture() {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(
    const Rect.fromLTWH(0, 0, 8, 8),
    Paint()..color = const Color(0xff208040),
  );
  return recorder.endRecording().toImage(8, 8);
}

/// A picture whose file is in [bytes], and whose reads wait for [gates].
class _Stored extends StoredPicture {
  _Stored(this.bytes, [super.stamp = "app"]);

  Uint8List? bytes;
  final gates = <Completer<void>>[];
  bool waits = false;
  int reads = 0;
  int writes = 0;

  @override
  bool get keeps => true;

  @override
  Future<bool> isAsBuilt = Future.value(true);

  @override
  Future<Uint8List?> read() async {
    reads++;
    final bytes = this.bytes;
    if (waits) await (gates..add(Completer())).last.future;
    return bytes;
  }

  @override
  Future<void> write(Uint8List bytes) async {
    writes++;
    this.bytes = bytes;
  }
}

class _Assets extends CachingAssetBundle {
  _Assets(this.files);

  final Map<String, Uint8List> files;

  @override
  Future<ByteData> load(String key) async => switch (files[key]) {
    final file? => ByteData.sublistView(file),
    null => throw FlutterError("No asset $key"),
  };
}

class _Front extends Slide {
  const _Front();

  @override
  String get id => "front";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("is up", (ref) => []);
  }

  @override
  Widget build(BuildContext context) => const SizedBox();
}

void main() {
  late Uint8List file;
  setUpAll(() async {
    final image = await _picture();
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    file = KeptPicture(
      stamp: "app",
      look: "front",
      png: Uint8List.sublistView(png!),
    ).toBytes();
  });

  testWidgets("a picture that was read ahead is there at once", (tester) async {
    await tester.runAsync(() async {
      final stored = _Stored(file);
      await stored.load();
      expect(stored.find("back"), isNull, reason: "It shows something else");
      final found = stored.find("front");
      expect(found, isA<ui.Image>(), reason: "The first frame should have it");
      if (found case final ui.Image image) image.dispose();
      expect(stored.reads, 1, reason: "It is read once");
      final again = await stored.find("front");
      expect(again, isNotNull, reason: "The talk may open again");
      again!.dispose();
    });
  });

  testWidgets("a file that is not of this app gives no picture", (
    tester,
  ) async {
    await tester.runAsync(() async {
      for (final (what, stored) in [
        ("nothing was kept", _Stored(null)),
        ("the app was built from something else", _Stored(file, "new")),
        ("the file is no picture", _Stored(utf8.encode("{}\n"))),
        ("the file is cut off", _Stored(Uint8List.sublistView(file, 0, 60))),
        ("newer code runs", _Stored(file)..isAsBuilt = Future.value(false)),
      ]) {
        expect(await stored.find("front"), isNull, reason: what);
      }
    });
  });

  testWidgets("a read that ends after the code changed gives nothing", (
    tester,
  ) async {
    await tester.runAsync(() async {
      final stored = _Stored(file)..waits = true;
      final pending = Future<ui.Image?>.value(stored.find("front"));
      await Future<void>.delayed(1.ms);
      stored.stop();
      expect(await stored.find("front"), isNull, reason: "The code changed");
      stored.gates.single.complete();
      expect(await pending, isNull, reason: "It is of the code before");
      expect(await stored.find("front"), isNull, reason: "Nor does it return");
      stored.keep("front", await _picture());
      await Future<void>.delayed(50.ms);
      expect(stored.writes, 0, reason: "No stamp stands for this code");
    });
  });

  testWidgets("an older read leaves a newer one alone", (tester) async {
    await tester.runAsync(() async {
      final stored = _Stored(file)..waits = true;
      final older = Future<ui.Image?>.value(stored.find("front"));
      await Future<void>.delayed(1.ms);
      stored.release();
      final newer = Future<ui.Image?>.value(stored.find("front"));
      await Future<void>.delayed(1.ms);
      stored.gates.first.complete();
      expect(await older, isNull, reason: "Nobody waits for it any more");
      stored.gates.last.complete();
      final found = await newer;
      expect(found, isNotNull, reason: "This is the one that counts");
      found!.dispose();
    });
  });

  testWidgets("what it keeps comes back the next time", (tester) async {
    await tester.runAsync(() async {
      final stored = _Stored(null);
      expect(await stored.find("front"), isNull, reason: "Nothing was kept");
      stored.keep("front", await _picture());
      for (var wait = 0; wait < 100 && stored.writes == 0; wait++) {
        await Future<void>.delayed(10.ms);
      }
      final next = _Stored(stored.bytes);
      expect(await next.find("front"), isNotNull, reason: "It is of this app");
    });
  });

  testWidgets("an app finds the picture among its assets", (tester) async {
    await tester.runAsync(() async {
      const name = "presentor_first_pictures/talk.picture";
      final bundle = _Assets({
        name: file,
        "AssetManifest.bin": Uint8List.sublistView(
          const StandardMessageCodec().encodeMessage({
            name: [
              {"asset": name},
            ],
          })!,
        ),
      });
      final found = BundledPicture("talk", "app", bundle: bundle);
      expect(await found.find("front"), isNotNull, reason: "It is in the app");
      expect(found.keeps, isFalse, reason: "Nothing is drawn for no use");
      final none = BundledPicture("plain", "app", bundle: bundle);
      expect(await none.find("front"), isNull, reason: "The build made none");
    });
  });

  test("only the talks that are named have a picture", () {
    expect(firstPicturesFromDefine(""), isEmpty, reason: "None has 3D");
    final define = jsonEncode({"room": "a"});
    expect(firstPicturesFromDefine(define), {
      "room": isA<BundledPicture>(),
    }, reason: "A built app carries it");
    expect(firstPicturesFromDefine(define, root: "/talks"), {
      "room": isA<FolderPicture>(),
    }, reason: "The launcher keeps it in the talks folder");
  });

  test("only an app that opens with its picture reads it ahead", () {
    Future<void> Function()? opens(
      Deck deck, {
      String talk = "room",
      PresentationPosition start = PresentationPosition.start,
    }) => launcherOf(
      {"room": deck},
      talk: talk,
      pictures: {"room": _Stored(file)},
      start: start,
    ).opens;
    const deck = Deck(title: "Talk", slides: [_Front(), _Front()]);
    expect(opens(deck), isNotNull, reason: "The first frame has it");
    for (final (why, read) in [
      ("starts later", opens(deck, start: const PresentationPosition(1, 0))),
      ("keeps secrets", opens(deck.copyWith(secrets: true))),
      ("is still to be picked", opens(deck, talk: "")),
    ]) {
      expect(read, isNull, reason: "Nobody will see it: the talk $why");
    }
  });

  testWidgets("a talk that opens without 3D reads no picture", (tester) async {
    const deck = Deck(title: "Talk", slides: [_Front()]);
    final stored = _Stored(file);
    await tester.pumpWidget(
      TalkApp(deck: deck, picture: stored, themeMemory: ThemeModeMemory.none),
    );
    expect(stored.reads, 0, reason: "No 3D of its opening asked for it");
  });

  testWidgets("an app whose files have changed finds and keeps nothing", (
    tester,
  ) async {
    final root = Directory.systemTemp.createTempSync("stored_picture");
    addTearDown(() => root.deleteSync(recursive: true));
    final kept = File("${root.path}/build/first_pictures/talk.picture")
      ..createSync(recursive: true)
      ..writeAsBytesSync(file);
    await tester.runAsync(() async {
      final picture = FolderPicture(root.path, "talk", "app");
      expect(
        await picture.find("front"),
        isNull,
        reason: "What it was built from is not there",
      );
      picture.keep("back", await _picture());
      await Future<void>.delayed(100.ms);
      expect(
        kept.readAsBytesSync(),
        file,
        reason: "It may show something else by now",
      );
    });
  });

  for (final isOne in [true, false]) {
    testWidgets(
      "a reload ends the picture of ${isOne ? "the talk" : "every talk"}",
      (tester) async {
        const deck = Deck(title: "Talk", slides: [_Front()]);
        final stored = _Stored(file);
        await tester.pumpWidget(
          isOne
              ? TalkApp(
                  deck: deck,
                  picture: stored,
                  themeMemory: ThemeModeMemory.none,
                )
              : LauncherApp(
                  talks: const {"talk": deck},
                  pictures: {deck: stored},
                  themeMemory: ThemeModeMemory.none,
                ),
        );
        expect(stored.find("front"), isNotNull, reason: "Setup: it looks");
        unawaited(tester.binding.reassembleApplication());
        await tester.pump();
        expect(
          stored.find("front"),
          isNull,
          reason: "The running code is not that of the picture",
        );
      },
    );
  }
}
