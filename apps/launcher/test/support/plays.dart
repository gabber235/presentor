import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

const _stagesPerSlide = 25;

extension on WidgetTester {
  Presentor get presentor =>
      widget<PresentationData>(find.byType(PresentationData).first).presentor;

  Future<void> playFrames(int frames) async {
    for (var frame = 0; frame < frames; frame++) {
      await pump(16.ms);
    }
  }

  Iterable<String> get assetImages sync* {
    for (final image in widgetList<Image>(find.byType(Image))) {
      final provider = image.image;
      if (provider is AssetImage) yield provider.keyName;
    }
  }
}

/// Adds a test that plays every stage of every slide of [deck], the talk
/// [id], as an audience sees it, and looks up every image it showed.
/// [onStage] looks at each stage once it has played a second, in a window of
/// [size].
void testPlays(
  String id,
  Deck deck, {
  Future<void> Function(WidgetTester tester)? onStage,
  Timeout? timeout,
  Size size = const Size(1920, 1080),
}) {
  testWidgets("plays every slide of $id and bundles its images", (
    tester,
  ) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final assets = <String>{};
    for (final slide in deck.slides) {
      // Inside its deck, so the slide starts from the world the slides
      // before it left, as it does when the presenter jumps to it.
      final index = deck.slides.indexOf(slide);
      await tester.pumpWidget(
        MaterialApp(
          theme: deck.effectiveTheme,
          home: Presentation(
            key: ObjectKey(slide),
            slides: deck.slides,
            initialSlide: index,
          ),
        ),
      );
      for (
        var stage = 0;
        stage < _stagesPerSlide && tester.presentor.currentSlideIndex == index;
        stage++
      ) {
        await tester.playFrames(60);
        await onStage?.call(tester);
        expect(
          tester.takeException(),
          isNull,
          reason: "${slide.runtimeType} of $id should play stage $stage",
        );
        assets.addAll(tester.assetImages);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      }
    }

    final missing = <String>[];
    await tester.runAsync(() async {
      for (final asset in assets) {
        try {
          await rootBundle.load(asset);
        } on FlutterError {
          missing.add(asset);
        }
      }
    });
    expect(
      missing,
      isEmpty,
      reason: "Every image $id shows should be bundled with the launcher",
    );
  }, timeout: timeout);
}
