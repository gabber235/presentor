import "dart:io";

import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/handout_export.dart";

import "sample_slides.dart";

/// A deck on a small canvas, so the test writes small images.
const _deck = Deck(
  title: "Handout lesson",
  designSize: Size(320, 180),
  slides: [TextSlide("intro"), ThreeStageSlide(), BrokenSlide()],
);

extension on WidgetTester {
  Future<void> exportHandout({
    Future<ProcessResult> Function(String, List<String>) run = Process.run,
    VoidCallback? onClosed,
  }) async {
    final folder = (await runAsync(
      () => Directory.systemTemp.createTemp("handout"),
    ))!;
    addTearDown(() => runAsync(() => folder.delete(recursive: true)));
    view
      ..physicalSize = const Size(1280, 800)
      ..devicePixelRatio = 1;
    addTearDown(view.reset);
    await pumpWidget(
      MaterialApp(
        home: Material(
          color: Colors.black,
          child: HandoutExport(
            runProcess: run,
            deck: _deck,
            folder: folder,
            scale: 1,
            onClosed: onClosed ?? () {},
          ),
        ),
      ),
    );
  }

  /// Pumps frames, with real time in between for file writes and isolates,
  /// until [finder] finds something.
  Future<void> waitFor(Finder finder) async {
    final waited = Stopwatch()..start();
    while (waited.elapsed < 30.seconds) {
      if (finder.evaluate().isNotEmpty) return;
      await runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await pump(const Duration(milliseconds: 16));
    }
    fail("Gave up waiting for $finder");
  }
}

void main() {
  for (final (named, environment) in [
    ("no home folder", <String, String>{}),
    ("an empty one", {"HOME": ""}),
  ]) {
    test("a handout has a real folder to go to with $named", () {
      expect(
        _deck.handoutFolderIn(environment).path,
        "${Directory.systemTemp.path}/Handout lesson handout",
        reason: "It should not go to a folder called null or to the root",
      );
    });
  }

  for (final missing in [true, false]) {
    testWidgets("failed handout reveal keeps the path (missing: $missing)", (
      tester,
    ) async {
      await tester.exportHandout(
        run: (command, args) async {
          if (missing) throw ProcessException(command, args);
          return ProcessResult(1, 2, "", "");
        },
      );
      await tester.waitFor(find.text("Handout saved"));
      await tester.tap(find.textContaining(RegExp("Open folder|Show in")));
      await tester.pump();
      expect(
        find.text("Could not open the folder."),
        findsOneWidget,
        reason: "The opener failed",
      );
      expect(
        find.textContaining("one PDF in"),
        findsOneWidget,
        reason: "The handout was saved and its path is still needed",
      );
    });
  }

  testWidgets("Escape leads back, also while it is being made", (tester) async {
    var closed = 0;
    await tester.exportHandout(onClosed: () => closed++);
    await tester.waitFor(find.text("Exporting the handout"));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(closed, 1, reason: "It should work like the cancel button");
    await tester.waitFor(find.text("Handout saved"));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(closed, 2, reason: "It should work like the way back");
  });

  testWidgets("both saved handout actions fit the small picker", (
    tester,
  ) async {
    await tester.exportHandout();
    await tester.waitFor(find.text("Handout saved"));
    tester.view.physicalSize = const Size(640 * .58, 360);
    await tester.pump();
    expect(
      tester.takeException(),
      isNull,
      reason: "The buttons must fit next to the picker list",
    );
    expect(
      find.text("Back to the deck").hitTestable(),
      findsOneWidget,
      reason: "The way back must stay in reach",
    );
  });

  testWidgets("shows each page while it renders, with where it is", (
    tester,
  ) async {
    await tester.exportHandout();
    await tester.waitFor(find.text("Slide 2 of 3, stage 2 of 3"));

    expect(
      find.text("Exporting the handout"),
      findsOneWidget,
      reason: "The export should say what it is doing",
    );
    await tester.waitFor(find.text("Back to the deck"));
  });

  testWidgets("says how many break points it saved and which are missing", (
    tester,
  ) async {
    await tester.exportHandout();
    await tester.waitFor(find.text("Back to the deck"));

    expect(
      find.textContaining("5 pages"),
      findsOneWidget,
      reason: "One page per break point: 1 + 3 + 1",
    );
    expect(
      find.textContaining("Slide 3 shows live content"),
      findsOneWidget,
      reason: "A slide that cannot be captured should be named",
    );
  });
}
