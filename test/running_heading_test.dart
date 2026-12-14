import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

/// A titled slide whose body is one card that follows the title in turn.
class _Titled extends Slide {
  _Titled(this.heading, {String? id}) : id = id ?? heading;

  @override
  final String id;

  @override
  final String heading;

  late final card = TransitionProperties.hidden(debugLabel: "$heading card");

  @override
  Widget build(BuildContext context) => SlideFrame.titled(
    child: Align(
      alignment: Alignment.topLeft,
      child: Transition(
        properties: card,
        child: Inspect(
          name: "$heading body",
          child: const SizedBox(width: 600, height: 300),
        ),
      ),
    ),
  );

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {
      yield* ref(runningHeading.play([card].enter(Entrance.block)));
    });
  }
}

/// A titled slide whose body is a script of its own: a stagger.
class _Scripted extends _Titled {
  _Scripted(super.heading);

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {
      yield* runningHeading.introduce(ref, ref.stagger([card.fadeIn(400.ms)]));
    });
  }
}

/// A titled slide whose page comes at once, and whose script starts with
/// the title.
class _Cut extends _Titled {
  _Cut(super.heading);

  @override
  Turn turn(AnimationRef ref) => const Turn.cut();
}

/// A slide without a heading: a statement on an empty page.
class _Untitled extends Slide {
  @override
  String get id => "_Untitled";

  @override
  Widget build(BuildContext context) =>
      const Center(child: Text("Maar er is een probleem!"));

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {});
  }
}

/// A slide without a heading whose page comes at once, without a turn,
/// such as a poster that opens a talk.
class _Poster extends Slide {
  @override
  String get id => "_Poster";

  @override
  Widget build(BuildContext context) => const Center(child: Text("Talk 2"));

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {});
  }
}

const _first = "IPv4: What is it?";
const _second = "IPv4: What does it do?";
const _long =
    "A heading so long that it runs over two lines when the slide "
    "types it, so that the row grows taller";

final _slides = <Slide>[
  _Titled(_first),
  _Titled(_second),
  _Untitled(),
  _Titled("Solution: More bits!"),
  _Titled(_long),
  _Titled(_first, id: "first_again"),
  _Scripted("A script"),
  _Poster(),
  _Titled("After the poster"),
];

Deck _deck() =>
    Deck(title: "Titles", slides: _slides, designSize: const Size(1920, 1080));

const _step = Duration(milliseconds: 20);

/// The letters of the running heading in [frame], left to right.
List<Shape> _letters(Frame frame) =>
    frame.textWithin("title").toList()
      ..sort((a, b) => a.bounds.left.compareTo(b.bounds.left));

void main() {
  setUpAll(loadAppFonts);

  testWidgets("a retype keeps the kept letters, the mark and the tiles where "
      "they are while the page turns under the title", (tester) async {
    final take = await tester.take(_deck(), 1);
    await take.seek(stage: 0);
    final start = take.frame();
    final mark = start.named("heading mark").single.bounds;
    final tiles = start.named("heading tiles").single.bounds;
    final kept = _letters(start).first;
    expect(kept.label, contains("IPv4"));

    var turned = false;
    for (var time = _step; time <= RunningHeading.retype; time += _step) {
      await take.seek(stage: 0, time: time);
      final frame = take.frame();
      expect(
        (
          frame.named("heading mark").single.bounds,
          frame.named("heading tiles").single.bounds,
        ),
        (mark, tiles),
        reason: "The mark and the tiles keep their place at $time",
      );
      expect(
        _letters(frame).first.bounds.left,
        moreOrLessEquals(kept.bounds.left),
        reason: "The kept start of the heading stays put at $time",
      );
      final page = frame.shapes.where((shape) => shape.page == 1);
      if (page.isNotEmpty && time < 600.ms) turned = true;
    }
    expect(turned, isTrue, reason: "The page slides in under the title");
    await take.seek(stage: 0, time: 3.seconds);
    expect(take.read(runningHeading.letters.typing).text, _second);
  });

  testWidgets("left to right: the mark flips first, the text retypes a "
      "little later, and the tiles flip one by one well after it", (
    tester,
  ) async {
    final take = await tester.take(_deck(), 1);
    final starts = <String, Duration>{};
    void note(String part, bool moved, Duration time) {
      if (moved) starts.putIfAbsent(part, () => time);
    }

    for (
      var time = Duration.zero;
      time <= RunningHeading.retype;
      time += _step
    ) {
      await take.seek(stage: 0, time: time);
      bool turning(Signal<double> flip) =>
          take.read(flip) > 0 && take.read(flip) < 1;
      note("mark", turning(runningHeading.markFlip), time);
      note(
        "text",
        take.read(runningHeading.letters.typing).progress > 0 &&
            take.read(runningHeading.letters.typing).text == _second,
        time,
      );
      for (final (i, flip) in runningHeading.tileFlips.indexed) {
        note("tile $i", turning(flip), time);
      }
    }
    final order = ["mark", "text", "tile 0", "tile 1", "tile 2"];
    expect(starts.keys, containsAll(order));
    final times = [for (final part in order) starts[part]!];
    expect(
      times,
      orderedEquals([...times]..sort()),
      reason: "The parts start left to right: $starts",
    );
    final stagger = starts["text"]! - starts["mark"]!;
    final delay = starts["tile 0"]! - starts["text"]!;
    expect(
      delay,
      greaterThan(stagger * 2),
      reason:
          "The tiles wait longer after the text than the text after "
          "the mark",
    );
  });

  testWidgets("a slide without a heading erases the title during the turn", (
    tester,
  ) async {
    final take = await tester.take(_deck(), 2);
    await take.seek(stage: 0, time: 100.ms);
    expect(
      _letters(take.frame()),
      isNotEmpty,
      reason: "The title is still there as the turn starts",
    );
    await take.seek(stage: 0, time: 600.ms);
    expect(
      take.read(Cast.onStage).contains(runningHeading),
      isFalse,
      reason: "The title has left once the page has turned",
    );
    expect(take.frame().named("running heading"), isEmpty);
  });

  testWidgets("a slide without a heading and without a turn takes the title "
      "off stage with the page before, and the next title types in anew", (
    tester,
  ) async {
    final poster = await tester.take(_deck(), 7);
    await poster.seek(stage: 0);
    expect(
      poster.read(Cast.onStage).contains(runningHeading),
      isFalse,
      reason: "Nothing is left of the title on the poster",
    );
    final next = await tester.take(_deck(), 8);
    await next.seek(stage: 0, time: 700.ms);
    expect(
      next.read(runningHeading.letters.typing).from,
      "",
      reason: "The heading types in from nothing, not from the old title",
    );
  });

  testWidgets("a slide whose page comes at once shows its own heading when "
      "its script starts with the title", (tester) async {
    final deck = Deck(
      title: "Titles",
      slides: [_Titled(_first), _Cut(_second)],
      designSize: const Size(1920, 1080),
    );
    final take = await tester.take(deck, 1);
    await take.seek(stage: 0, time: 3.seconds);
    expect(take.read(runningHeading.letters.typing).text, _second);
  });

  testWidgets("after an untitled slide the title types in once the page is "
      "there, the mark first and the tiles last", (tester) async {
    final take = await tester.take(_deck(), 3);
    await take.seek(stage: 0, time: 550.ms);
    expect(
      take.read(Cast.onStage).contains(runningHeading),
      isFalse,
      reason: "The title waits for the page",
    );
    await take.seek(stage: 0, time: 700.ms);
    expect(take.read(runningHeading.mark.opacity), greaterThan(0));
    expect(take.read(runningHeading.tiles.opacity), 0);
    await take.seek(stage: 0, time: 600.ms + RunningHeading.readable);
    expect(take.read(runningHeading.tiles.opacity), 1);
    expect(
      take.read(runningHeading.letters.typing).text,
      "Solution: More bits!",
    );
  });

  testWidgets("a title that wraps keeps its first line and its body in place "
      "and never overflows its row while it retypes", (tester) async {
    for (final slide in [4, 5]) {
      final take = await tester.take(_deck(), slide);
      await take.seek(stage: 0, time: 3.seconds);
      final rest = take.frame();
      final heading = (_slides[slide] as _Titled).heading;
      final body = rest.named("$heading body").single.bounds;
      final first = _letters(rest).first.bounds;
      for (var time = Duration.zero; time <= 3.seconds; time += 50.ms) {
        await take.seek(stage: 0, time: time);
        final frame = take.frame();
        final row = frame.named("running heading").single.bounds;
        for (final letter in _letters(frame)) {
          expect(
            row.inflate(1).contains(letter.bounds.topLeft) &&
                row.inflate(1).contains(letter.bounds.bottomRight),
            isTrue,
            reason:
                "${letter.label} stays inside the title's row at $time "
                "of slide ${slide + 1}",
          );
        }
        expect(
          frame.shapes.where((shape) => shape.kind == ShapeKind.overflow),
          isEmpty,
        );
        if (time >= 600.ms) {
          expect(
            _letters(frame).first.bounds.top,
            moreOrLessEquals(first.top),
            reason: "The first line stays put at $time of slide ${slide + 1}",
          );
          // Once the body shows, the room above it never changes.
          final card = (_slides[slide] as _Titled).card;
          if (take.read(card.opacity) > 0) {
            expect(
              take.read(runningHeading.letters.typing).progress,
              1,
              reason: "The body comes only once the title reads",
            );
          }
          if (take.read(card.opacity) == 1 &&
              take.read(card.arrival).progress == 1) {
            expect(frame.named("$heading body").single.bounds, body);
          }
        }
      }
    }
  });

  testWidgets("a title before a script of its own settles once the script "
      "has ended", (tester) async {
    final take = await tester.take(_deck(), 6);
    await take.seek(stage: 0, time: 5.seconds);
    expect(
      take.read(runningHeading.ink.progress),
      LetterRunProgress.done,
      reason: "The title is washed back to ink in full",
    );
    expect(take.read(runningHeading.highlight.amount), 0);
  });

  test("jumping to a slide shows what playing up to it shows", () {
    const hold = Duration(seconds: 1);
    final slides = _deck().slides;
    final play = Playthrough(slides, pacing: const StagePacing.afterRest(hold));
    final played = Presentor(
      signals: Signals(),
      slides: slides,
      playthrough: play,
    );
    addTearDown(played.dispose);
    for (var slide = 0; slide < slides.length; slide++) {
      final steps = play.steps(slide);
      for (final (stage, step) in steps.indexed) {
        final pressAt = played.elapsed + step.duration + hold;
        while (played.elapsed < pressAt) {
          final next = Animator.frameAfter(played.elapsed);
          played.tick(next < pressAt ? next : pressAt);
        }
        final jumped =
            Presentor(signals: Signals(), slides: slides, playthrough: play)
              ..jumpTo(
                PresentationPosition(slide, stage),
                time: step.duration + hold,
              );
        addTearDown(jumped.dispose);
        for (final signal in [
          runningHeading.letters.typing,
          runningHeading.face,
          runningHeading.markFlip,
          runningHeading.ink.progress,
          runningHeading.mark.opacity,
          runningHeading.tiles.opacity,
          Cast.onStage,
        ]) {
          expect(
            jumped.signals.read(signal),
            played.signals.read(signal),
            reason: "${signal.debugLabel} at slide ${slide + 1}",
          );
        }
        if (slide < slides.length - 1 || stage < steps.length - 1) {
          played.nextStage();
        }
      }
    }
  });
}
