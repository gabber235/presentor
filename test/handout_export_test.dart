import "dart:convert";
import "dart:io";

import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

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

/// Keeps the scale of the picture that is made of it.
class _ScaleSlide extends Slide {
  const _ScaleSlide();

  static final seen = <double?>{};

  @override
  String get id => "_ScaleSlide";

  @override
  Widget build(BuildContext context) {
    seen.add(DrawingFor.scaleOf(context));
    return const SizedBox();
  }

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

/// Has something on it that cannot show what it should.
class _UndrawnSlide extends Slide {
  const _UndrawnSlide();

  @override
  String get id => "_UndrawnSlide";

  @override
  Widget build(BuildContext context) => const _Undrawn();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {});
    yield ref.stage("two", (ref) sync* {});
  }
}

class _Undrawn extends LeafRenderObjectWidget {
  const _Undrawn();

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderUndrawn();
}

class _RenderUndrawn extends RenderBox implements GettingReady {
  @override
  bool get isReady => true;

  @override
  String get waitsFor => "nothing";

  @override
  int get stepsLeft => 0;

  @override
  Object? get error => "There is no graphics card.";

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;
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

/// How an export ended: what it saved, or every failure it reported.
typedef _Outcome = ({SavedHandout? saved, List<Object> failures});

extension on WidgetTester {
  /// A fresh folder that is removed after the test.
  Future<Directory> handoutFolder() async {
    final folder = (await runAsync(
      () => Directory.systemTemp.createTemp("handout"),
    ))!;
    addTearDown(() => runAsync(() => folder.delete(recursive: true)));
    return folder;
  }

  /// Lets the files of an export be written and shows the next frame.
  Future<void> exportFrame() async {
    await runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
    await pump(const Duration(milliseconds: 16));
  }

  /// Renders the handout of [deck] into [folder] until it is saved or has
  /// failed, and for a few frames more, so a second report would be seen.
  /// Each frame, [onFrame] gets the break point being rendered.
  Future<_Outcome> exportHandout(
    Deck deck,
    Directory folder, {
    double pixelRatio = 1,
    ValueChanged<HandoutProgress>? onFrame,
  }) async {
    SavedHandout? saved;
    final failures = <Object>[];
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
          onFailed: (error, stack) => failures.add(error),
        ),
      ),
    );
    for (
      var frame = 0;
      frame < 400 && saved == null && failures.isEmpty;
      frame++
    ) {
      await exportFrame();
      if (rendering case final progress? when saved == null) {
        onFrame?.call(progress);
      }
    }
    for (var frame = 0; frame < 5; frame++) {
      await exportFrame();
    }
    return (saved: saved, failures: failures);
  }

  /// Renders the handout of [deck] into a fresh folder and waits until it
  /// is saved. Each frame, [onFrame] gets the break point being rendered.
  Future<SavedHandout> renderHandout(
    Deck deck, {
    double pixelRatio = 1,
    ValueChanged<HandoutProgress>? onFrame,
  }) async {
    final (:saved, :failures) = await exportHandout(
      deck,
      await handoutFolder(),
      pixelRatio: pixelRatio,
      onFrame: onFrame,
    );
    if (failures.isNotEmpty) fail("The handout failed: $failures");
    return saved ?? (throw TestFailure("Gave up waiting for the handout"));
  }

  /// The names of what is in [folder].
  Future<List<String>> namesIn(Directory folder) async => [
    for (final entry in (await runAsync(() => folder.list().toList()))!)
      entry.uri.pathSegments.lastWhere((segment) => segment.isNotEmpty),
  ]..sort();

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

/// Waits without a stage, which no slide may do.
class _UnstagedSlide extends Slide {
  const _UnstagedSlide();

  @override
  String get id => "_UnstagedSlide";

  @override
  Widget build(BuildContext context) => const Center(child: Text("Lost"));

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield wait(1.seconds);
  }
}

/// A folder as an earlier, longer handout and its owner left it: two pages,
/// the PDF, and a picture of the owner's own.
extension EarlierHandout on Directory {
  static const before = {
    "Handout lesson handout.pdf": [1],
    "notes.png": [2],
    "slide_01_1.png": [3],
    "slide_02_1.png": [4],
  };

  void fillAsBefore() {
    for (final MapEntry(key: name, value: bytes) in before.entries) {
      File("$path/$name").writeAsBytesSync(bytes);
    }
  }

  Map<String, List<int>> get content => {
    for (final file in listSync().whereType<File>())
      file.uri.pathSegments.last: file.readAsBytesSync(),
  };
}

void main() {
  testWidgets("an export leaves the files of the owner alone and removes "
      "only the pages the handout no longer has", (tester) async {
    final folder = await tester.handoutFolder();
    folder.fillAsBefore();

    final (:saved, :failures) = await tester.exportHandout(
      _deck([const _TextSlide("One")]),
      folder,
    );

    expect(failures, isEmpty, reason: "The export should succeed");
    expect(saved, isNotNull, reason: "The export should save a handout");
    expect(
      await tester.namesIn(folder),
      equals(["Handout lesson handout.pdf", "notes.png", "slide_01_1.png"]),
      reason:
          "The owner's notes.png should stay, the second page of the "
          "earlier handout should go, and nothing else should be left",
    );
    expect(
      folder.content["notes.png"],
      equals([2]),
      reason: "The owner's picture should be untouched",
    );
    expect(
      folder.content["slide_01_1.png"],
      isNot(equals([3])),
      reason: "The first page should be the new one",
    );
  });

  testWidgets("an export that is cancelled leaves the folder as it was", (
    tester,
  ) async {
    final folder = await tester.handoutFolder();
    folder.fillAsBefore();

    await tester.pumpWidget(
      MaterialApp(
        home: HandoutRenderer(
          deck: _deck([const _TextSlide("One")]),
          folder: folder,
          builder: (context, progress, page) => const SizedBox.shrink(),
          onSaved: (handout) {},
          onFailed: (error, stack) {},
        ),
      ),
    );
    for (var frame = 0; frame < 5; frame++) {
      await tester.exportFrame();
    }
    await tester.pumpWidget(const SizedBox.shrink());
    for (var frame = 0; frame < 5; frame++) {
      await tester.exportFrame();
    }

    expect(
      folder.content,
      equals(EarlierHandout.before),
      reason:
          "An export that never drew a page should not have removed or "
          "changed a file, and should leave nothing of its own behind",
    );
    expect(
      await tester.namesIn(folder),
      equals(EarlierHandout.before.keys.toList()),
      reason: "No folder of the cancelled export should be left either",
    );
  });

  testWidgets("a capture that fails ends the export with that one failure "
      "and leaves the folder as it was", (tester) async {
    final folder = await tester.handoutFolder();
    folder.fillAsBefore();

    final (:saved, :failures) = await tester.exportHandout(
      _deck([const _TextSlide("One")]),
      folder,
      pixelRatio: double.infinity,
    );

    expect(saved, isNull, reason: "A page that large cannot be saved");
    expect(
      failures,
      hasLength(1),
      reason: "The export should report the failed capture, and once",
    );
    expect(
      await tester.namesIn(folder),
      equals(EarlierHandout.before.keys.toList()),
      reason: "A failed export should leave the folder as it was",
    );
    expect(
      folder.content,
      equals(EarlierHandout.before),
      reason: "A failed export should not change the earlier handout",
    );
  });

  testWidgets("a slide whose script is invalid ends the export with one "
      "result", (tester) async {
    final (:saved, :failures) = await tester.exportHandout(
      _deck([const _TextSlide("One"), const _UnstagedSlide()]),
      await tester.handoutFolder(),
    );

    expect(
      [?saved, ...failures],
      hasLength(1),
      reason:
          "The export should end, saved or failed, and say so once: "
          "saved $saved, failures $failures",
    );
  });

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

  testWidgets("pixelRatio scales every page", (tester) async {
    final handout = await tester.renderHandout(
      _deck(const [_TextSlide("intro")]),
      pixelRatio: 0.5,
    );

    expect(
      await tester.imageSize(handout.pages.single),
      const Size(160, 90),
      reason: "A page should be half as large as the canvas",
    );
  });

  testWidgets("a drawing that makes pictures of its own is told pixelRatio", (
    tester,
  ) async {
    _ScaleSlide.seen.clear();
    await tester.renderHandout(_deck(const [_ScaleSlide()]), pixelRatio: 2);
    expect(_ScaleSlide.seen, {
      2.0,
    }, reason: "It would be soft in a page of twice the size otherwise");
  });

  testWidgets("live content and broken slides get pages that say so", (
    tester,
  ) async {
    final handout = await tester.renderHandout(
      _deck(const [
        _TextSlide("intro"),
        _BrokenSlide(),
        _WebSlide(),
        _UndrawnSlide(),
      ]),
    );

    expect(
      handout.placeholders,
      equals([1, 2, 3]),
      reason:
          "A slide that cannot build, one with a web view and one that "
          "cannot be drawn have no picture, and the handout should name them",
    );
    expect(
      handout.pageNames,
      equals([
        "slide_01_1.png",
        "slide_02_1.png",
        "slide_03_1.png",
        "slide_04_1.png",
      ]),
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
