import "dart:convert";
import "dart:io";
import "dart:ui" as ui;

import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_test/src/fonts.dart";
import "package:presentor_timing/host.dart";

/// Makes the picture that each of [talks] with 3D opens with until that is ready
/// ([FirstPicture]), as `presentor build` asks in the JSON file at [request]:
/// `root`, the talks folder; `library`, the file of its sound library; `until`,
/// when it has to be done; and `talks`, per id the `studio` file of the talk and
/// the `stamp` of the app. After each talk it writes to the file `report` names
/// what came of it, by id: whether it `has` a picture, and what is `said` of it.
///
/// A computer draws here without its graphics card, which can take very long.
///
/// Call it from the `main` of a test file.
void runFirstPictures(Map<String, Deck> talks, {required String request}) {
  final asked =
      jsonDecode(File(request).readAsStringSync()) as Map<String, Object?>;
  final left = DateTime.parse(
    asked["until"]! as String,
  ).difference(DateTime.now());
  setUpAll(loadAppFonts);
  testWidgets("first pictures", timeout: Timeout(left), (tester) async {
    final library = StudioStore.read(
      asked["library"]! as String,
      (store) => store.library,
      schema: StudioSchema.library,
    );
    final report = <String, Object?>{};
    for (final MapEntry(key: id, value: talk)
        in (asked["talks"]! as Map<String, Object?>).entries) {
      final {"studio": String studio, "stamp": String stamp} = (talk! as Map)
          .cast<String, String>();
      final layer = StudioStore.read(studio, (store) => store.layer);
      final made = await tester.makeFirstPicture(
        talks[id]!.withStudio(layer.withLibrary(library)),
        FirstPictureFile.of(asked["root"]! as String, id),
        stamp: stamp,
      );
      report[id] = {"has": made.has, "said": made.said};
      File(asked["report"]! as String).replaceWithString(jsonEncode(report));
    }
  });
}

/// Whether a talk has a picture to open with now, and a sentence for a person
/// to read on whether that is new or why there is none.
typedef MadeFirstPicture = ({bool has, String said});

/// Makes the picture a talk opens with.
extension FirstPictureTester on WidgetTester {
  /// Makes the picture [deck] opens with in light, as wide as [width] dots, for
  /// the app that [stamp] stands for. When [file] has it already, and it can be
  /// shown, that stays.
  Future<MadeFirstPicture> makeFirstPicture(
    Deck deck,
    FirstPictureFile file, {
    required String stamp,
    double width = 2560,
  }) async {
    if (!deck.opensAlike) {
      return (
        has: false,
        said:
            "The talk uses secrets, extensions or a builder, so it may open "
            "differently on another computer.",
      );
    }
    final canvas = deck.canvasSize;
    view
      ..physicalSize = canvas
      ..devicePixelRatio = 1;
    addTearDown(view.reset);
    final making = _Making(file, stamp);
    try {
      return await _show(deck, making, width / canvas.width);
    } on NotReady catch (error) {
      takeException();
      return (has: false, said: error.reason);
    } finally {
      await pumpWidget(const SizedBox());
    }
  }

  Future<MadeFirstPicture> _show(
    Deck deck,
    _Making making,
    double scale,
  ) async {
    await pumpWidget(
      MaterialApp(
        theme: deck.themeFor(Brightness.light),
        debugShowCheckedModeBanner: false,
        home: DrawingFor(
          DrawnFor.still,
          scale: scale,
          child: FirstPictureScope(
            making,
            use: DrawnFor.still,
            child: Builder(
              builder: (context) =>
                  deck.build(context, start: PresentationPosition.start),
            ),
          ),
        ),
      ),
    );
    await pump();
    final wait = ReadyWait(renderObject(find.byType(Presentation)));
    for (var left = _roundsAfter; left > 0;) {
      final made = await runAsync(() async {
        await Future<void>.delayed(1.ms);
        return making.end();
      });
      if (made != null) return (has: true, said: made);
      await pump();
      if (making.look == null || !wait.goesOn()) left--;
    }
    return (
      has: false,
      said:
          "Presentor can only make an opening picture if the talk starts with "
          "a single still 3D scene that looks the same on every screen.",
    );
  }
}

/// How often it still looks for a picture that nothing asked for, or that
/// should have come once everything was ready.
const _roundsAfter = 20;

class _Making implements FirstPicture {
  _Making(this.file, this.stamp);

  final FirstPictureFile file;
  final String stamp;

  /// What the talk opens with, once it asked.
  String? look;
  String? _checked;
  ui.Image? _fresh;

  @override
  bool get keeps => true;

  @override
  ui.Image? find(String look) {
    this.look = look;
    return null;
  }

  @override
  void keep(String look, ui.Image picture) => _fresh = picture;

  /// What came of it, or null while the talk still draws.
  Future<String?> end() async {
    final look = this.look;
    if (look == null) return null;
    if (_checked != look) {
      _checked = look;
      if (await _has(look)) return "It is up to date.";
    }
    final picture = _fresh;
    if (picture == null) return null;
    final png = await picture.toByteData(format: ui.ImageByteFormat.png);
    picture.dispose();
    file.write(
      KeptPicture(stamp: stamp, look: look, png: Uint8List.sublistView(png!)),
    );
    return "It is new.";
  }

  Future<bool> _has(String look) async {
    final kept = file.read();
    if (kept == null || kept.stamp != stamp || kept.look != look) return false;
    try {
      final codec = await ui.instantiateImageCodec(kept.png);
      (await codec.getNextFrame()).image.dispose();
      codec.dispose();
      return true;
    } on Object {
      return false;
    }
  }
}
