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
void testPlays(String id, Deck deck) => testWidgets(
  "plays every slide of $id and bundles its images",
  (tester) async {
    final assets = <String>{};
    for (var slide = 0; slide < deck.slides.length; slide++) {
      assets.addAll(await tester._play(id, deck, slide));
    }
    await tester._expectBundled(id, assets);
  },
);

/// Adds a test for each slide of [deck], the talk [id], that plays every stage
/// of it as an audience sees it, goes on to the next slide, and looks up every
/// image it showed. [onStage] looks at each stage once it has played a second,
/// also at the first one of the next slide, in a window of [size].
void testPlaysOfSlides(
  String id,
  Deck deck, {
  required Future<void> Function(WidgetTester tester) onStage,
  required Timeout timeout,
  required Size size,
}) {
  for (final (index, slide) in deck.slides.indexed) {
    testWidgets(
      "plays slide ${index + 1} (${slide.id}) of $id and bundles its images",
      timeout: timeout,
      (tester) async {
        final assets = await tester._play(
          id,
          deck,
          index,
          size: size,
          onStage: onStage,
        );
        await tester._expectBundled(id, assets);
      },
    );
  }
}

extension on WidgetTester {
  /// Plays slide [index] of [deck] until the talk goes on to the next one, and
  /// gives the images it showed.
  Future<Set<String>> _play(
    String id,
    Deck deck,
    int index, {
    Future<void> Function(WidgetTester tester)? onStage,
    Size size = const Size(1920, 1080),
  }) async {
    view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(view.reset);

    // Inside its deck, so the slide starts from the world the slides
    // before it left, as it does when the presenter jumps to it.
    final slide = deck.slides[index];
    await pumpWidget(
      MaterialApp(
        theme: deck.effectiveTheme,
        home: Presentation(
          key: ObjectKey(slide),
          slides: deck.slides,
          initialSlide: index,
        ),
      ),
    );
    final assets = <String>{};
    for (
      var stage = 0;
      stage < _stagesPerSlide && presentor.currentSlideIndex == index;
      stage++
    ) {
      await playFrames(60);
      await onStage?.call(this);
      expect(
        takeException(),
        isNull,
        reason: "${slide.runtimeType} of $id should play stage $stage",
      );
      assets.addAll(assetImages);
      await sendKeyEvent(LogicalKeyboardKey.arrowRight);
    }
    final hasNext = presentor.currentSlideIndex < deck.slides.length;
    await playFrames(hasNext ? 60 : 1);
    if (hasNext) await onStage?.call(this);
    expect(
      takeException(),
      isNull,
      reason: "${slide.runtimeType} of $id should go on to what comes next",
    );
    return assets;
  }

  Future<void> _expectBundled(String id, Set<String> assets) async {
    final missing = <String>[];
    await runAsync(() async {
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
  }
}
