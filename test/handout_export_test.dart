import "dart:convert";
import "dart:io";

import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

final _step = Signal.constant("unset", debugLabel: "handout step");

/// Shows "one", "two" and "three" at its three stages, and leaves those
/// named in [skipped] out of handouts.
class _ThreeStageSlide extends Slide {
  const _ThreeStageSlide({this.skipped = const {}});

  final Set<String> skipped;

  @override
  String get id => "_ThreeStageSlide";

  @override
  Widget build(BuildContext context) => Center(child: SignaledText(_step));

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    for (final label in ["one", "two", "three"]) {
      yield ref.stage(label, (ref) sync* {
        if (skipped.contains(label)) ref.skipInHandout();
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

/// Fails to build at each of its two stages.
class _BrokenSlide extends Slide {
  const _BrokenSlide();

  @override
  String get id => "_BrokenSlide";

  @override
  Widget build(BuildContext context) => throw const FormatException("broken");

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {});
    yield ref.stage("two", (ref) sync* {});
  }
}

/// Hosts a platform view, like a slide with a web page.
class _WebSlide extends Slide {
  const _WebSlide();

  @override
  String get id => "_WebSlide";

  @override
  Widget build(BuildContext context) => PlatformViewLink(
    viewType: "web",
    surfaceFactory: (context, controller) => const SizedBox.expand(),
    onCreatePlatformView: (params) => _FakeView(params.id),
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {});
  }
}

class _FakeView extends PlatformViewController {
  _FakeView(this.viewId);

  @override
  final int viewId;

  @override
  Future<void> clearFocus() async {}

  @override
  Future<void> dispatchPointerEvent(PointerEvent event) async {}

  @override
  Future<void> dispose() async {}
}

/// A deck on a small canvas, so the test writes small images.
Deck _deck(
  List<Slide> slides, {
  bool credit = true,
  Size size = const Size(320, 180),
}) => Deck(
  title: "Handout lesson",
  designSize: size,
  slides: slides,
  credit: credit,
);

extension on WidgetTester {
  /// Renders the handout of [deck] into a fresh folder and waits until it
  /// is saved. Each frame, [onFrame] gets the break point being rendered.
  Future<SavedHandout> renderHandout(
    Deck deck, {
    double pixelRatio = 1,
    ValueChanged<HandoutProgress>? onFrame,
  }) async {
    final folder = (await runAsync(
      () => Directory.systemTemp.createTemp("handout"),
    ))!;
    addTearDown(() => runAsync(() => folder.delete(recursive: true)));
    SavedHandout? saved;
    Object? failed;
    HandoutProgress? rendering;
    await pumpWidget(
      MaterialApp(
        home: HandoutRenderer(
          deck: deck,
          folder: folder,
          pixelRatio: pixelRatio,
          builder: (context, progress, page) {
            rendering = progress;
            return page;
          },
          onSaved: (handout) => saved = handout,
          onFailed: (error) => failed = error,
        ),
      ),
    );
    for (var frame = 0; frame < 400 && saved == null; frame++) {
      if (failed != null) fail("The handout failed: $failed");
      await runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await pump(const Duration(milliseconds: 16));
      if (rendering case final progress? when saved == null) {
        onFrame?.call(progress);
      }
    }
    return saved ?? (throw TestFailure("Gave up waiting for the handout"));
  }

  Future<String> pdfText(SavedHandout handout) async =>
      latin1.decode((await runAsync(handout.pdf.readAsBytes))!);

  Future<Size> imageSize(File png) async {
    final bytes = (await runAsync(png.readAsBytes))!;
    final data = ByteData.sublistView(bytes);
    // A PNG's header chunk holds its width and height from byte 16.
    return Size(data.getUint32(16).toDouble(), data.getUint32(20).toDouble());
  }
}

extension on SavedHandout {
  List<String> get pageNames => [
    for (final page in pages) page.uri.pathSegments.last,
  ];
}

void main() {
  testWidgets("a three stage slide gives three pages, one per break point", (
    tester,
  ) async {
    final handout = await tester.renderHandout(
      _deck(const [_TextSlide("intro"), _ThreeStageSlide()]),
    );

    expect(
      handout.pageNames,
      equals([
        "slide_01_1.png",
        "slide_02_1.png",
        "slide_02_2.png",
        "slide_02_3.png",
      ]),
      reason: "Every stage at rest should get a page, in order",
    );
    expect(
      await tester.pdfText(handout),
      contains("/Count 4"),
      reason: "The PDF should have a page per break point",
    );
    expect(
      handout.pdf.uri.pathSegments.last,
      "Handout lesson handout.pdf",
      reason: "The PDF is named after the deck",
    );
    expect(
      await tester.imageSize(handout.pages.first),
      const Size(320, 180),
      reason: "A page is as large as the deck's canvas",
    );
  });

  testWidgets("a stage that leaves itself out gets no page", (tester) async {
    final handout = await tester.renderHandout(
      _deck(const [
        _TextSlide("intro"),
        _ThreeStageSlide(skipped: {"three"}),
      ]),
    );

    expect(
      handout.pageNames,
      equals(["slide_01_1.png", "slide_02_1.png", "slide_02_2.png"]),
      reason: "The handout should end on the last stage that stays in it",
    );
    expect(
      await tester.pdfText(handout),
      contains("/Count 3"),
      reason: "The PDF should have no page for the stage left out",
    );
  });

  testWidgets("a first stage left out keeps the pages after it", (
    tester,
  ) async {
    final handout = await tester.renderHandout(
      _deck(const [
        _TextSlide("intro"),
        _ThreeStageSlide(skipped: {"one"}),
      ]),
    );

    expect(
      handout.pageNames,
      equals(["slide_01_1.png", "slide_02_2.png", "slide_02_3.png"]),
      reason: "Only the stage left out should lose its page",
    );
  });

  testWidgets("pixelRatio scales every page", (tester) async {
    final handout = await tester.renderHandout(
      _deck(const [_TextSlide("intro")]),
      pixelRatio: 0.5,
    );

    expect(await tester.imageSize(handout.pages.single), const Size(160, 90));
  });

  testWidgets("live content and broken slides get pages that say so", (
    tester,
  ) async {
    final handout = await tester.renderHandout(
      _deck(const [_TextSlide("intro"), _BrokenSlide(), _WebSlide()]),
    );

    expect(
      handout.placeholders,
      equals([1, 2]),
      reason:
          "A slide that cannot build and one with a web view cannot be "
          "captured, and the handout should name both",
    );
    expect(
      handout.pageNames,
      equals(["slide_01_1.png", "slide_02_1.png", "slide_03_1.png"]),
      reason: "A slide that cannot be captured gets one placeholder page",
    );
    expect(
      tester.takeException(),
      isNull,
      reason: "A slide with a native view must not break the export",
    );
  });

  group("credit", () {
    /// Renders the handout of [deck] and returns, per slide, the most
    /// credit lines seen on one of its pages.
    Future<Map<int, int>> creditsPerSlide(
      WidgetTester tester,
      Deck deck,
    ) async {
      final credits = <int, int>{};
      await tester.renderHandout(
        deck,
        pixelRatio: 320 / deck.canvasSize.width,
        onFrame: (progress) {
          final shown = find.text(PresentorCredit.text).evaluate().length;
          credits.update(
            progress.slide,
            (seen) => seen > shown ? seen : shown,
            ifAbsent: () => shown,
          );
        },
      );
      return credits;
    }

    testWidgets("the last page carries the credit", (tester) async {
      final credits = await creditsPerSlide(
        tester,
        _deck(const [_TextSlide("intro"), _TextSlide("end")]),
      );

      expect(
        credits,
        equals({0: 0, 1: 1}),
        reason: "Only the pages of the last slide should carry the credit",
      );
    });

    testWidgets("a closing slide shows the credit once", (tester) async {
      final credits = await creditsPerSlide(
        tester,
        _deck([
          const _TextSlide("intro"),
          ClosingSlide(id: "ClosingSlide", title: "Thank you"),
        ], size: const Size(1920, 1080)),
      );

      expect(
        credits,
        equals({0: 0, 1: 1}),
        reason:
            "A closing slide shows the credit itself, so the handout should "
            "not add a second one",
      );
    });

    testWidgets("Deck.credit false removes it", (tester) async {
      final credits = await creditsPerSlide(
        tester,
        _deck(
          [
            const _TextSlide("intro"),
            ClosingSlide(id: "ClosingSlide", title: "Thank you"),
          ],
          credit: false,
          size: const Size(1920, 1080),
        ),
      );

      expect(
        credits,
        equals({0: 0, 1: 0}),
        reason: "No page should carry the credit when the deck turns it off",
      );
    });

    testWidgets("Deck.credit false removes it from a plain last page", (
      tester,
    ) async {
      final credits = await creditsPerSlide(
        tester,
        _deck(const [_TextSlide("intro"), _TextSlide("end")], credit: false),
      );

      expect(
        credits,
        equals({0: 0, 1: 0}),
        reason: "No page should carry the credit when the deck turns it off",
      );
    });
  });
}
