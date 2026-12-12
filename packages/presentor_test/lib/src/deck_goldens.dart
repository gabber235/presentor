import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/src/take.dart";

/// Golden screenshot tests for the slides of a [Deck].
extension DeckGoldens on Deck {
  /// Adds a golden test for every slide of this deck, which compares the
  /// slide at its last stage, or at every stage when [stages] is set, with a
  /// PNG in [directory], relative to the test file.
  ///
  /// Every image is named after the slide index, the slide type and the
  /// stage, such as `03_problem_gap_slide_2.png`. Slides are drawn light;
  /// with [dark] each slide is also drawn dark at its last stage, named like
  /// `03_problem_gap_slide_dark.png`. Slides are shown with
  /// [buildSlide] at [canvasSize], drawn at [scale] to keep the files small,
  /// with their images loaded, live content ([LiveOnly]) replaced by its
  /// placeholder, the clock fixed at [now], or at [Take.now], and [random]
  /// seeded, as [DeckStills.repeatable] does, so every run draws the same
  /// image.
  ///
  /// Slides whose type is a key of [skip] get a skipped test that names the
  /// reason, for slides that differ on every run. A layout overflow does not
  /// fail the test, since the image shows it and lint reports it as an
  /// `overflow` problem.
  ///
  /// Run `flutter test --update-goldens` to write the images.
  void testGoldens({
    required String directory,
    bool stages = false,
    double scale = 0.5,
    bool dark = true,
    Map<Type, String> skip = const {},
    DateTime? now,
  }) {
    final fixedNow = now ?? Take.now;
    for (final (index, slide) in slides.indexed) {
      final type = slide.runtimeType;
      final name = "${index.toString().padLeft(2, "0")}_${type.snakeCase}";
      final reason = skip[type];
      final skipped = reason == null ? "" : ": $reason";
      testWidgets(
        "$title slide $index ($type)$skipped",
        skip: reason != null,
        (tester) => tester.compareGoldens(
          this,
          index,
          "$directory/$name",
          now: fixedNow,
          stages: stages,
          scale: scale,
        ),
      );
      if (!dark) continue;
      testWidgets(
        "$title slide $index ($type) dark$skipped",
        skip: reason != null,
        (tester) => tester.compareGoldens(
          this,
          index,
          "$directory/${name}_dark",
          now: fixedNow,
          stages: false,
          scale: scale,
          brightness: Brightness.dark,
        ),
      );
    }
  }
}

extension on Type {
  String get snakeCase => toString()
      .replaceAllMapped(
        RegExp("(?<=[a-z0-9])([A-Z])|(?<=[A-Z])([A-Z])(?=[a-z])"),
        (match) => "_${match[0]}",
      )
      .toLowerCase();
}

extension on WidgetTester {
  /// Compares slide [index] of [deck] with `$path.png`, or with
  /// `${path}_<stage>.png` for every stage when [stages] is set.
  Future<void> compareGoldens(
    Deck deck,
    int index,
    String path, {
    required DateTime now,
    required bool stages,
    required double scale,
    Brightness brightness = Brightness.light,
  }) async {
    view
      ..physicalSize = deck.canvasSize * scale
      ..devicePixelRatio = 1;
    addTearDown(view.reset);

    final stageCount = await showSlide(
      deck,
      index,
      now: now,
      brightness: brightness,
    );
    final shown = stages
        ? List<int?>.generate(stageCount ?? 1, (stage) => stage)
        : const <int?>[null];
    for (final stage in shown) {
      if (stage != null) {
        await showSlide(
          deck,
          index,
          now: now,
          stage: stage,
          brightness: brightness,
        );
      }
      await expectLater(
        find.byKey(stillKey),
        matchesGoldenFile(stage == null ? "$path.png" : "${path}_$stage.png"),
      );
    }
  }

  /// Shows slide [index] of [deck] at [stage], or at its last stage, in
  /// [brightness], once it settled and its images loaded, with the same
  /// random choices every time. Returns the stage count the slide reported.
  Future<int?> showSlide(
    Deck deck,
    int index, {
    required DateTime now,
    int? stage,
    Brightness brightness = Brightness.light,
  }) => deck.repeatable(
    index,
    now: now,
    () => _showSlide(deck, index, stage: stage, brightness: brightness),
  );

  Future<int?> _showSlide(
    Deck deck,
    int index, {
    required Brightness brightness,
    int? stage,
  }) async {
    int? stageCount;
    var settled = false;
    await pumpWidget(
      deck.still(
        index,
        stage: stage,
        brightness: brightness,
        fit: true,
        onSettled: (count) {
          settled = true;
          stageCount = count;
        },
      ),
    );
    for (var frame = 0; frame < 10 && !settled; frame++) {
      await pump();
      takeOverflow();
    }
    await loadImages();
    await pump(const Duration(seconds: 5));
    takeOverflow();
    return stageCount;
  }
}
