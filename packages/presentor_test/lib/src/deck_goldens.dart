import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/src/picture_name.dart";
import "package:presentor_test/src/take.dart";

/// Golden screenshot tests for the slides of a [Deck].
extension DeckGoldens on Deck {
  /// Adds a golden test for every slide of this deck, which compares the
  /// slide at its last stage, or at every stage when [stages] is set, with a
  /// PNG in [directory], relative to the test file.
  ///
  /// Every image is named after the number of the slide, the slide's id
  /// ([Slide.id], its class name unless it has an id of its own) and the
  /// stage, such as `04_problem_gap_slide_2.png` ([PictureName.pictureName]).
  /// Slides are drawn light; with [dark] each slide is also drawn dark at its
  /// last stage, named like `04_problem_gap_slide_dark.png`. Slides are shown with
  /// [buildSlide] at [canvasSize], drawn at [scale] to keep the files small,
  /// with their images loaded and everything on them ready ([GettingReady]),
  /// live content ([LiveOnly]) replaced by its
  /// placeholder, the clock fixed at [now], or at [Take.now], and [random]
  /// seeded, as [DeckStills.repeatable] does, so every run draws the same
  /// image.
  ///
  /// A slide has one test for all its stages. With [apart] each stage has a test
  /// of its own, such as `slide 4 (ProblemGapSlide) stage 2`, so that machines
  /// can share pictures that take minutes each.
  ///
  /// Slides whose id is a key of [skip] get a skipped test that names the
  /// reason, for slides that differ on every run. A layout overflow does not
  /// fail the test, since the image shows it and lint reports it as an
  /// `overflow` problem.
  ///
  /// Run `flutter test --update-goldens` to write the images.
  void testGoldens({
    required String directory,
    bool stages = false,
    bool apart = false,
    double scale = 0.5,
    bool dark = true,
    Map<String, String> skip = const {},
    DateTime? now,
  }) {
    final fixedNow = now ?? Take.now;
    final play = stages && apart
        ? Playthrough(slides, overrides: playedOverrides)
        : null;
    for (final (index, slide) in slides.indexed) {
      final id = slide.id;
      final name = pictureName(index);
      final reason = skip[id];
      final skipped = reason == null ? "" : ": $reason";
      final stageCount = reason == null && play != null
          ? repeatable(index, now: fixedNow, () => play.stageCount(index))
          : null;
      if (stageCount == null) {
        testWidgets(
          "$title slide ${index + 1} ($id)$skipped",
          skip: reason != null,
          timeout: _timeout,
          (tester) => tester.compareGoldens(
            this,
            index,
            "$directory/$name",
            now: fixedNow,
            stages: stages,
            scale: scale,
          ),
        );
      }
      for (var stage = 0; stage < (stageCount ?? 0); stage++) {
        testWidgets(
          "$title slide ${index + 1} ($id) stage $stage",
          timeout: _timeout,
          (tester) => tester.compareStage(
            this,
            index,
            "$directory/${name}_$stage.png",
            now: fixedNow,
            stage: stage,
            stageCount: stageCount!,
            scale: scale,
          ),
        );
      }
      if (!dark) continue;
      testWidgets(
        "$title slide ${index + 1} ($id) dark$skipped",
        skip: reason != null,
        timeout: _timeout,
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

/// How long the pictures of one slide may take: every one with 3D takes minutes
/// where no graphics card draws it.
const _timeout = Timeout(Duration(minutes: 40));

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
      isPictured: !stages,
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

  /// Compares slide [index] of [deck] at [stage] with [path], and its number of
  /// stages with [stageCount], so that none goes without a picture.
  Future<void> compareStage(
    Deck deck,
    int index,
    String path, {
    required DateTime now,
    required int stage,
    required int stageCount,
    required double scale,
  }) async {
    view
      ..physicalSize = deck.canvasSize * scale
      ..devicePixelRatio = 1;
    addTearDown(view.reset);

    final shown = await showSlide(deck, index, now: now, stage: stage);
    expect(
      shown ?? 1,
      stageCount,
      reason: "Every stage of the slide should have a test",
    );
    await expectLater(find.byKey(stillKey), matchesGoldenFile(path));
  }

  /// Shows slide [index] of [deck] at [stage], or at its last stage, in
  /// [brightness], once it settled and its images loaded, with the same
  /// random choices every time. Returns the stage count the slide reported.
  /// Without [isPictured] it only comes for that count, and what takes long to
  /// get ready is left as it is.
  Future<int?> showSlide(
    Deck deck,
    int index, {
    required DateTime now,
    int? stage,
    Brightness brightness = Brightness.light,
    bool isPictured = true,
  }) => deck.repeatable(
    index,
    now: now,
    () => _showSlide(
      deck,
      index,
      stage: stage,
      brightness: brightness,
      isPictured: isPictured,
    ),
  );

  Future<int?> _showSlide(
    Deck deck,
    int index, {
    required Brightness brightness,
    required bool isPictured,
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
    if (isPictured) await waitUntilReady(renderObject(find.byKey(stillKey)));
    return stageCount;
  }
}
