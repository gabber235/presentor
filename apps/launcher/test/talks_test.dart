// Plays every talk, so CI runs it when core or the launcher changes and
// every night, not for a change to one talk.
@Tags(["guard"])
library;

import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:launcher/talks.g.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/presentor_launcher.dart";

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

void main() {
  for (final MapEntry(key: id, value: deck) in talks.entries) {
    testWidgets("plays every slide of $id and bundles its images", (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1920, 1080);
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
          stage < _stagesPerSlide &&
              tester.presentor.currentSlideIndex == index;
          stage++
        ) {
          await tester.playFrames(60);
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
    });
  }

  for (final MapEntry(key: id, value: deck) in talks.entries) {
    testWidgets("renders a still of every slide of $id in the picker", (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(LauncherApp(talks: {id: deck}));
      for (var frame = 0; frame < 10; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        tester.takeException(),
        isNull,
        reason: "Every slide of $id should settle and be captured as a still",
      );
    });
  }
}
