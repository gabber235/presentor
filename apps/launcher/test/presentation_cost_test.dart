// Plays every talk, so CI runs it when core or the launcher changes and
// every night, not for a change to one talk.
@Tags(["guard"])
library;

import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:launcher/talks.g.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Every lesson back to back, as one long deck of real slides.
///
/// Every lesson is a deck of its own in the launcher, so its actors never
/// meet the next lesson. Here the lessons are one long deck, and a
/// [_Curtain] before each lesson clears the stage the way a new deck does.
final List<Slide> _allLessons = [
  for (final MapEntry(key: talk, value: deck) in talks.entries) ...[
    _Curtain(id: "curtain $talk"),
    ...deck.slides,
  ],
];

/// Takes every actor the lesson before left off stage, at once.
class _Curtain extends Slide {
  const _Curtain({required this.id});

  @override
  final String id;

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage(
      "curtain",
      (ref) => [ref.leaveOthers(const [], duration: Duration.zero)],
    );
  }
}

/// The last lesson of [_allLessons] on its own, from its curtain on, as
/// the launcher opens it as a deck of its own.
final List<Slide> _lastLesson = _allLessons.sublist(
  _allLessons.lastIndexWhere((slide) => slide is _Curtain),
);

extension on Playthrough {
  /// How long each stage of slide [index] plays, at most [maxStages], when
  /// it is played on its page from the world the slides before it left, in
  /// frames of [frame] or, without one, on the talk's frame grid as a
  /// presentation plays it.
  List<Duration> stageLengths(
    int index, {
    Duration? frame,
    int maxStages = 30,
  }) {
    final signals = Signals()..patchAll(worldAt(index));
    final presentor = Presentor(signals: signals, slides: [slides[index]]);
    final animator = animatorFor(index);
    final ref = AnimationRef(
      scope: "",
      signals: signals,
      presentor: presentor,
      animator: animator,
    );
    final lengths = <Duration>[];
    for (var stage = 0; stage < maxStages; stage++) {
      lengths.add(
        animator.finishStage(
          ref,
          frame: frame,
          limit: const Duration(seconds: 20),
        ),
      );
      if (!animator.nextStage(ref)) break;
    }
    presentor.dispose();
    return lengths;
  }
}

extension on WidgetTester {
  Presentor get presentor =>
      widget<PresentationData>(find.byType(PresentationData).first).presentor;

  int get elementCount => allElements.length;

  /// The slides the presentation has built.
  List<Slide> get builtSlides => [
    for (final element in find.byType(SlideSurface).evaluate())
      (element.widget as SlideSurface).slide,
  ];

  /// The elements outside the built slides: the presentation's own.
  ///
  /// What a slide builds depends on where its signals stand, which differs
  /// between opening a slide and arriving at it, so slides are compared by
  /// which are built and the rest by its size.
  int get elementsAroundSlides =>
      elementCount -
      find
          .descendant(
            of: find.byType(SlideSurface),
            matching: find.byWidgetPredicate((_) => true),
          )
          .evaluate()
          .length -
      builtSlides.length;

  Future<void> pumpPresentation(List<Slide> slides, {int? initialSlide}) async {
    await pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Presentation(
          key: UniqueKey(),
          slides: slides,
          initialSlide: initialSlide,
          positionMemory: PositionMemory.none,
        ),
      ),
    );
    await pump();
    await pump(const Duration(seconds: 1));
  }

  /// Presses next until the last slide shows, letting every stage play.
  Future<void> playToLastSlide() async {
    while (presentor.currentSlideIndex < presentor.slides.length - 1) {
      await sendKeyEvent(LogicalKeyboardKey.arrowRight);
      for (var frame = 0; frame < 30; frame++) {
        await pump(const Duration(milliseconds: 16));
      }
    }
    await pump(const Duration(seconds: 1));
  }

  /// Plays frames until none is asked for anymore, for at most [limit].
  Future<void> playUntilRested({
    Duration limit = const Duration(seconds: 30),
  }) async {
    for (var passed = Duration.zero; passed < limit; passed += 16.ms) {
      if (!binding.hasScheduledFrame) return;
      await pump(16.ms);
    }
  }

  /// Lets [time] pass in frames of 16 ms and counts the frames something
  /// asked for, such as a running ticker.
  Future<int> framesScheduledDuring(Duration time) async {
    var scheduled = 0;
    for (var passed = Duration.zero; passed < time; passed += 16.ms) {
      if (binding.hasScheduledFrame) scheduled++;
      await pump(16.ms);
    }
    return scheduled;
  }

  /// The average real time one frame of the presentation takes to pump.
  Future<Duration> timePerFrame({int frames = 120}) async {
    final stopwatch = Stopwatch()..start();
    for (var frame = 0; frame < frames; frame++) {
      await pump(const Duration(milliseconds: 16));
    }
    return stopwatch.elapsed ~/ frames;
  }
}

void main() {
  // Earlier lessons leave nothing behind: at the last slide, a long
  // presentation is as large as its last lesson on its own at the same
  // step, played through to that slide or resumed there. The last slide
  // may play on what earlier slides of its own lesson left on stage, so it
  // is measured inside that lesson, not alone.
  testWidgets("a long presentation costs no more than its last lesson", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final last = [_allLessons.last];
    await tester.pumpPresentation(_lastLesson, initialSlide: 0);
    await tester.playToLastSlide();
    final ofLast = tester.elementCount;
    final aroundLast = tester.elementsAroundSlides;
    await tester.pumpPresentation(
      _lastLesson,
      initialSlide: _lastLesson.length - 1,
    );
    final aroundLastResumed = tester.elementsAroundSlides;

    await tester.pumpPresentation(_allLessons, initialSlide: 0);
    await tester.playToLastSlide();
    final playedThrough = tester.elementCount;
    final builtAfterPlaying = tester.builtSlides;
    final aroundAfterPlaying = tester.elementsAroundSlides;
    final frame = await tester.timePerFrame();

    await tester.pumpPresentation(
      _allLessons,
      initialSlide: _allLessons.length - 1,
    );
    final resumed = tester.elementCount;
    final builtAfterResuming = tester.builtSlides;
    final aroundAfterResuming = tester.elementsAroundSlides;

    // Shown with `flutter test test/presentation_cost_test.dart`.
    debugPrint(
      "slides: ${_allLessons.length}, "
      "elements of the last lesson played through: $ofLast, "
      "after playing through: $playedThrough, "
      "after resuming at the last slide: $resumed, "
      "time per frame at the last slide: ${frame.inMicroseconds} us",
    );
    expect(
      builtAfterPlaying,
      last,
      reason: "Slides that were left behind should not stay built",
    );
    expect(
      aroundAfterPlaying,
      aroundLast,
      reason: "Earlier lessons should leave nothing on stage",
    );
    expect(
      builtAfterResuming,
      last,
      reason: "Starting late in a deck should not build the slides before",
    );
    expect(aroundAfterResuming, aroundLastResumed);
  });

  testWidgets("a long presentation asks for no frames while it waits", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // Slides that keep moving between clicks on purpose cannot rest.
    final resting = [
      for (final slide in _allLessons)
        if (!slide.movesWhileWaiting) slide,
    ];
    final restless = <String>[];
    for (final (index, slide) in resting.indexed) {
      await tester.pumpPresentation(resting, initialSlide: index);
      await tester.playUntilRested(limit: const Duration(seconds: 3));
      final frames = await tester.framesScheduledDuring(
        const Duration(seconds: 1),
      );
      if (frames > 0) restless.add("$index ${slide.runtimeType}: $frames");
    }

    await tester.pumpPresentation(resting, initialSlide: 0);
    await tester.playToLastSlide();
    await tester.playUntilRested();
    final atLastSlide = await tester.framesScheduledDuring(
      const Duration(seconds: 10),
    );

    debugPrint(
      "frames asked for in 10 s at the last slide: $atLastSlide, "
      "slides still asking for frames after 3 s: ${restless.length} of "
      "${resting.length} $restless",
    );
    expect(
      atLastSlide,
      0,
      reason: "A presentation waiting for the presenter should not draw",
    );
  });

  test(
    "every stage of a long deck lasts as long on the talk's frame grid as at 1000 fps",
    () {
      final frame = Animator.timeOf(1);
      var stages = 0;
      var worst = Duration.zero;
      var total = Duration.zero;
      final play = Playthrough.shared(_allLessons);
      for (var index = 0; index < _allLessons.length; index++) {
        final smooth = play.stageLengths(index, frame: 1.ms);
        final live = play.stageLengths(index);
        for (final (stage, length) in live.indexed) {
          if (stage >= smooth.length) break;
          final drift = length - smooth[stage];
          stages++;
          total += drift;
          if (drift > worst) worst = drift;
        }
      }

      debugPrint(
        "stages: $stages, total drift on the frame grid: ${total.inMilliseconds} ms, "
        "worst stage: ${worst.inMilliseconds} ms late",
      );
      // One frame of rounding, plus the frame a bare yield takes, such as the
      // background scroll IterationsSlide starts with `yield ref(...)`.
      expect(
        worst,
        lessThanOrEqualTo(frame * 2),
        reason: "Chained steps should not add a frame each",
      );
    },
  );
}
