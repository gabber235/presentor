import "dart:async";
import "dart:convert";
import "dart:io";
import "dart:ui" as ui;

import "package:flutter/services.dart";
import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/opening/folder_pictures_io.dart";
import "package:presentor_launcher/src/opening/opening.dart";
import "package:presentor_launcher/src/opening/stored_pictures.dart";

const _first = FirstLook("front/0", "room", "{}");
const _second = FirstLook("front/1", "room", "{}");
const _third = FirstLook("back/0", "room", "{}");

Future<ui.Image> _picture() {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(
    const Rect.fromLTWH(0, 0, 8, 8),
    Paint()..color = const Color(0xff208040),
  );
  return recorder.endRecording().toImage(8, 8);
}

class _Stored extends StoredPictures {
  _Stored(this.files, this.png);

  Map<String, String> files;
  final Uint8List png;
  final written = <String>[];
  int reads = 0;

  @override
  Future<Map<String, String>> readFiles() async => files;

  @override
  Future<Uint8List> read(String file) async {
    reads++;
    if (file == "gone") throw const FileSystemException("It is gone");
    return png;
  }

  @override
  Future<void> write(String look, Uint8List png) async => written.add(look);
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

void main() {
  late Uint8List png;
  setUpAll(() async {
    final image = await _picture();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    png = Uint8List.sublistView(bytes!);
  });

  testWidgets("what may come next is there at once", (tester) async {
    await tester.runAsync(() async {
      final stored = _Stored({
        "$_first": "1",
        "$_second": "2",
        "$_third": "gone",
      }, png)..expect({"front/0", "front/1"});
      final found = stored.find(_first);
      expect(found, isA<Future<Object?>>(), reason: "It still has to load");
      expect(await found, isNotNull, reason: "It was kept");
      await Future<void>.delayed(20.ms);
      expect(
        stored.find(_second),
        isA<ui.Image>(),
        reason: "The next stage was made ready ahead",
      );
      expect(stored.reads, 2, reason: "Each is read once");

      stored.expect({"back/0"});
      await Future<void>.delayed(20.ms);
      expect(
        await stored.find(_third),
        isNull,
        reason: "A picture that cannot be read is none",
      );
      expect(
        stored.find(_first),
        isA<Future<Object?>>(),
        reason: "What is behind was let go",
      );
    });
  });

  testWidgets("a picture that is no longer true is let go", (tester) async {
    await tester.runAsync(() async {
      final stored = _Stored({"$_first": "1"}, png)..expect({"front/0"});
      expect(await stored.find(_first), isNotNull, reason: "It was kept");
      stored
        ..files = const {}
        ..forget();
      expect(await stored.find(_first), isNull, reason: "The code changed");
    });
  });

  testWidgets("it says when it is known what the talk opens with", (
    tester,
  ) async {
    await tester.runAsync(() async {
      final stored = _Stored({"$_first": "1"}, png);
      var isKnown = false;
      unawaited(stored.opened.then((_) => isKnown = true));
      stored.expect({"front/0"});
      await Future<void>.delayed(1.ms);
      expect(isKnown, isFalse, reason: "Nothing was asked for yet");
      await stored.find(_first);
      await Future<void>.delayed(Duration.zero);
      expect(isKnown, isTrue, reason: "The picture can be shown");
    });

    final plain = _Stored(const {}, png);
    var isKnown = false;
    unawaited(plain.opened.then((_) => isKnown = true));
    plain.expect({"front/0"});
    for (var frame = 0; frame < 8; frame++) {
      await tester.pump(16.ms);
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    }
    expect(isKnown, isTrue, reason: "No drawing asks for a picture here");
  });

  testWidgets("it keeps what is new as a PNG", (tester) async {
    await tester.runAsync(() async {
      final picture = await _picture();
      final stored = _Stored(const {}, png)..keep(_first, picture);
      for (var wait = 0; wait < 100 && stored.written.isEmpty; wait++) {
        await Future<void>.delayed(10.ms);
      }
      expect(stored.written, ["$_first"], reason: "It is for the next time");
    });
  });

  testWidgets("an app finds the pictures among its assets", (tester) async {
    await tester.runAsync(() async {
      final bundle = _Assets({
        "presentor_first_pictures/talk/pictures.json": utf8.encode(
          jsonEncode({
            "stamp": "a",
            "files": {"$_first": "0.png"},
          }),
        ),
        "presentor_first_pictures/talk/0.png": png,
      });
      final fresh = BundledPictures("talk", stamp: "a", bundle: bundle);
      expect(await fresh.find(_first), isNotNull, reason: "It is in the app");
      expect(await fresh.find(_second), isNull, reason: "That is not");
      final old = BundledPictures("talk", stamp: "b", bundle: bundle);
      expect(await old.find(_first), isNull, reason: "It is of another build");
      final none = BundledPictures("plain", stamp: "a", bundle: bundle);
      expect(await none.find(_first), isNull, reason: "It has no pictures");
    });
  });

  test("only the talks that are named have pictures", () {
    expect(firstPicturesFromDefine(""), isEmpty, reason: "None has 3D");
    final define = jsonEncode({"room": "a"});
    expect(firstPicturesFromDefine(define), {
      "room": isA<BundledPictures>(),
    }, reason: "A built app carries them");
    expect(firstPicturesFromDefine(define, root: "/talks"), {
      "room": isA<FolderPictures>(),
    }, reason: "The launcher keeps them in the talks folder");
  });

  testWidgets("an app whose sources have changed finds and keeps nothing", (
    tester,
  ) async {
    final root = Directory.systemTemp.createTempSync("stored_pictures");
    addTearDown(() => root.deleteSync(recursive: true));
    await tester.runAsync(() async {
      final pictures = FolderPictures(root.path, "talk", stamp: "a");
      expect(await pictures.readFiles(), isEmpty, reason: "No sources here");
      await pictures.write("$_first", png);
      expect(
        Directory("${root.path}/build").existsSync(),
        isFalse,
        reason: "It may show something else by now",
      );
    });
  });
}
