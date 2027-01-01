import "dart:async";
import "dart:convert";
import "dart:io";
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_test/src/fonts.dart";

/// Makes the pictures that [talks] with 3D open with until that is ready
/// ([FirstPictures]), as `presentor build` asks in the JSON file at [request]:
/// `root`, the talks folder; `library`, the file of its sound library; and
/// `talks`, per id the `studio` file of the talk and the `stamp` of its
/// sources. It writes per id which looks the app needs to the file `report`
/// names, and why some have no picture.
///
/// Every picture is that of the talk as an audience opens it, in light and in
/// dark, for each stage where something comes that takes its time. What the
/// talks folder has already ([FirstPictureFolder]) is left as it is. After
/// [within] it makes no more: a computer draws them here without its graphics
/// card, which can take very long.
///
/// Call it from the `main` of a test file.
void runFirstPictures(
  Map<String, Deck> talks, {
  required String request,
  Duration within = const Duration(minutes: 10),
}) {
  setUpAll(loadAppFonts);
  testWidgets("first pictures", timeout: Timeout.none, (tester) async {
    final asked =
        jsonDecode(File(request).readAsStringSync()) as Map<String, Object?>;
    final library = StudioStore.read(
      asked["library"]! as String,
      (store) => store.library,
      schema: StudioSchema.library,
    );
    final root = asked["root"]! as String;
    final report = <String, Object?>{};
    final spent = Stopwatch()..start();
    for (final MapEntry(key: id, value: talk)
        in (asked["talks"]! as Map<String, Object?>).entries) {
      final {"studio": String studio, "stamp": String stamp} = (talk! as Map)
          .cast<String, String>();
      final layer = StudioStore.read(studio, (store) => store.layer);
      final made = await tester.makeFirstPictures(
        talks[id]!.withStudio(layer.withLibrary(library)),
        FirstPictureFolder.of(root, id),
        stamp: stamp,
        within: within - spent.elapsed,
      );
      report[id] = {
        "looks": made.looks.toList(),
        "made": made.made,
        "problems": made.problems,
      };
    }
    File(asked["report"]! as String).writeAsStringSync(jsonEncode(report));
  });
}

/// Which looks a talk opens with, how many pictures were [made] of them now,
/// and why some have none.
typedef MadeFirstPictures = ({
  Set<String> looks,
  int made,
  List<String> problems,
});

/// Makes the pictures a talk opens with.
extension FirstPicturesTester on WidgetTester {
  /// Makes the pictures [deck] opens with that [folder] does not have for the
  /// sources [stamp] stands for, as wide as [width] dots. What is not there
  /// after [within] is one of the problems.
  Future<MadeFirstPictures> makeFirstPictures(
    Deck deck,
    FirstPictureFolder folder, {
    required String stamp,
    double width = 2560,
    Duration within = const Duration(minutes: 10),
  }) async {
    final canvas = deck.canvasSize;
    view
      ..physicalSize = canvas
      ..devicePixelRatio = 1;
    addTearDown(view.reset);
    final play = Playthrough(deck.slides, overrides: deck.presentedOverrides);
    final making = _Making(folder, stamp, within);
    for (final brightness in Brightness.values) {
      for (final at in play._openings) {
        final moment = "${deck.slides[at.slide].id}/${at.stage}";
        try {
          await _show(deck, at, brightness, making, width / canvas.width);
        } on NotReady catch (error) {
          takeException();
          making.problems.add("$moment: $error");
        } on TimeoutException {
          making.problems.add("$moment: making it takes too long here");
        }
        await pumpWidget(const SizedBox());
      }
    }
    return (
      looks: making.looks,
      made: making.made,
      problems: making.problems.toSet().toList(),
    );
  }

  Future<void> _show(
    Deck deck,
    PresentationPosition at,
    Brightness brightness,
    _Making making,
    double scale,
  ) async {
    await pumpWidget(
      MaterialApp(
        theme: deck.themeFor(brightness),
        debugShowCheckedModeBanner: false,
        home: DrawingFor(
          DrawnFor.still,
          scale: scale,
          child: FirstPicturesScope(
            making,
            use: DrawnFor.still,
            child: Builder(builder: deck.build),
          ),
        ),
      ),
    );
    making
      ..hasAsked = false
      ..open.clear();
    widget<PresentationData>(
      find.byType(PresentationData).first,
    ).presentor.jumpTo(at, time: Duration.zero);
    await pump();
    final wait = ReadyWait(renderObject(find.byType(Presentation)));
    for (var left = _roundsAfter; left > 0;) {
      await runAsync(() async {
        await Future<void>.delayed(1.ms);
        await making.save();
      });
      await pump();
      if (making.hasAsked && making.open.isEmpty) return;
      if (making.isLate) throw TimeoutException(null);
      if (!making.hasAsked || !wait.goesOn()) left--;
    }
  }
}

/// How often it still looks for a picture that nothing asked for, or that
/// should have come once everything was ready.
const _roundsAfter = 20;

extension on Playthrough {
  /// The stages where something comes that takes its time
  /// ([Actor.takesTime]).
  List<PresentationPosition> get _openings {
    final openings = <PresentationPosition>[];
    var before = <Actor>{};
    for (var slide = 0; slide < slides.length; slide++) {
      for (var stage = 0; stage < stageCount(slide); stage++) {
        final world = Signals()..patchAll(worldAtEndOf(slide, stage));
        final now = {
          for (final actor in world.read(Cast.onStage).actors)
            if (actor.takesTime) actor,
        };
        if (!before.containsAll(now)) {
          openings.add(PresentationPosition(slide, stage));
        }
        before = now;
      }
    }
    return openings;
  }
}

class _Making implements FirstPictures {
  _Making(this.folder, this.stamp, this._within)
    : _kept = folder.filesFor(stamp).keys.toSet();

  final FirstPictureFolder folder;
  final String stamp;
  final Duration _within;
  final _spent = Stopwatch()..start();
  final Set<String> _kept;
  final _fresh = <String, ui.Image>{};

  /// What the talk opens with.
  final looks = <String>{};

  /// What is asked for at the stage shown and not there yet.
  final open = <String>{};
  final problems = <String>[];
  int made = 0;
  bool hasAsked = false;

  bool get isLate => _spent.elapsed >= _within;

  @override
  ui.Image? find(FirstLook look) {
    hasAsked = true;
    looks.add("$look");
    if (!_kept.contains("$look")) open.add("$look");
    return null;
  }

  @override
  void expect(Set<String> moments) => hasAsked = false;

  @override
  void keep(FirstLook look, ui.Image picture) => _fresh["$look"] = picture;

  Future<void> save() async {
    final fresh = {..._fresh};
    _fresh.clear();
    for (final MapEntry(key: look, value: picture) in fresh.entries) {
      final png = await picture.toByteData(format: ui.ImageByteFormat.png);
      picture.dispose();
      folder.keep(look, Uint8List.sublistView(png!), stamp: stamp);
      _kept.add(look);
      open.remove(look);
      made++;
    }
  }
}
