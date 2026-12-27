import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/handout_export.dart";

final _step = Signal.constant("unset", debugLabel: "handout step");

/// Shows "one", "two" and "three" at its three stages.
class _ThreeStageSlide extends Slide {
  const _ThreeStageSlide();

  @override
  String get id => "_ThreeStageSlide";

  @override
  Widget build(BuildContext context) => Center(child: SignaledText(_step));

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    for (final label in ["one", "two", "three"]) {
      yield ref.stage(label, (ref) sync* {
        ref.set(_step, label);
      });
    }
  }
}

class _TextSlide extends Slide {
  const _TextSlide(this.text) : id = text;

  @override
  final String id;

  final String text;

  @override
  Widget build(BuildContext context) => Center(child: Text(text));

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {});
  }
}

class _BrokenSlide extends Slide {
  const _BrokenSlide();

  @override
  String get id => "_BrokenSlide";

  @override
  Widget build(BuildContext context) => throw const FormatException("broken");

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {});
  }
}

/// A deck on a small canvas, so the test writes small images.
const _deck = Deck(
  title: "Handout lesson",
  designSize: Size(320, 180),
  slides: [_TextSlide("intro"), _ThreeStageSlide(), _BrokenSlide()],
);

extension on WidgetTester {
  Future<void> exportHandout({
    Future<ProcessResult> Function(String, List<String>) run = Process.run,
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
            onClosed: () {},
          ),
        ),
      ),
    );
  }

  /// Pumps frames, with real time in between for file writes and isolates,
  /// until [finder] finds something.
  Future<void> waitFor(Finder finder) async {
    for (var frame = 0; frame < 400; frame++) {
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
