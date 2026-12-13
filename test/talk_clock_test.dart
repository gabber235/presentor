import "package:clock/clock.dart";
import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

class _Plain extends Slide {
  const _Plain({this.id = "_Plain"});

  @override
  final String id;

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Performer> animation(AnimationRef ref) => const [];
}

void main() {
  late DateTime now;
  late Presentor presentor;
  TalkClock talkClock() => presentor.talkClock;

  void wait(Duration time) => now = now.add(time);

  setUp(() {
    now = DateTime(2026, 11, 16, 20);
    presentor = Presentor(
      signals: Signals(),
      slides: const [
        _Plain(id: "opening"),
        _Plain(id: "middle"),
        _Plain(id: "closing"),
      ],
      clock: Clock(() => now),
    );
  });
  tearDown(() => presentor.dispose());

  test("waits for the presenter to move on before counting", () {
    wait(const Duration(minutes: 3));
    expect(talkClock().state, TalkClockState.waiting);
    expect(
      talkClock().elapsed,
      Duration.zero,
      reason: "Opening the deck and waiting for the audience is not the talk",
    );

    presentor.nextSlide();
    wait(const Duration(seconds: 10));
    expect(talkClock().elapsed, const Duration(seconds: 10));
    expect(talkClock().startedAt, const PresentationPosition(1, 0));
  });

  test("a pause stops the talk, slide and step time", () {
    presentor.nextSlide();
    wait(const Duration(seconds: 10));
    talkClock().pause();
    wait(const Duration(minutes: 2));
    expect(
      [talkClock().elapsed, talkClock().slideTime, talkClock().stepTime],
      everyElement(const Duration(seconds: 10)),
      reason: "Time away from the talk should not count anywhere",
    );

    talkClock().resume();
    wait(const Duration(seconds: 5));
    expect(talkClock().elapsed, const Duration(seconds: 15));
  });

  test("slide and step time count from when they were shown", () {
    presentor.nextSlide();
    wait(const Duration(seconds: 10));
    presentor.nextSlide();
    wait(const Duration(seconds: 4));
    expect(talkClock().slideTime, const Duration(seconds: 4));
    expect(talkClock().stepTime, const Duration(seconds: 4));
    expect(talkClock().elapsed, const Duration(seconds: 14));
  });

  test("tells how long each counted step took", () {
    final ended = <(PresentationPosition, Duration)>[];
    talkClock().onStepEnded((step, time) => ended.add((step, time)));

    wait(const Duration(seconds: 30));
    presentor.nextSlide();
    wait(const Duration(seconds: 12));
    presentor.nextSlide();
    expect(ended, [
      (const PresentationPosition(1, 0), const Duration(seconds: 12)),
    ], reason: "The step before the clock started was not counted");
  });

  test("a restart waits for the next move again", () {
    presentor.nextSlide();
    wait(const Duration(seconds: 10));
    talkClock().restart();
    wait(const Duration(seconds: 10));
    expect(talkClock().state, TalkClockState.waiting);
    expect(talkClock().elapsed, Duration.zero);

    presentor.nextSlide();
    wait(const Duration(seconds: 3));
    expect(talkClock().elapsed, const Duration(seconds: 3));
  });
}
