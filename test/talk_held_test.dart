import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

final _door = Signal.constant(0.0, debugLabel: "door");

/// What takes its time, as far as the talk knows.
class _Scene extends BoxActor {
  _Scene() : super("scene", Place.fill, _nothing);

  static Widget _nothing(BuildContext context) => const SizedBox();

  @override
  bool get takesTime => true;
}

final _scene = _Scene();

class _Plain extends Slide {
  const _Plain([this.id = "plain"]);

  @override
  final String id;

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("words", (ref) => [_door.flow(0, 1.frames)]);
  }
}

class _Room extends Slide {
  const _Room();

  @override
  String get id => "room";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage(
      "opens",
      (ref) => [
        [_scene.enter(), _door.flow(100, 2.seconds)].all(),
      ],
    );
    yield ref.stage("closes", (ref) => [_door.flow(0, 2.seconds)]);
    yield ref.stage("rests", (ref) => []);
  }
}

/// A talk that is shown live, whose scene gets ready when a test says so.
class _Show {
  _Show([List<Slide> slides = const [_Room()]])
    : presentor = Presentor(signals: Signals(), slides: slides) {
    addTearDown(presentor.dispose);
    presentor
      ..watch()
      ..listen((event) {
        if (event case PresentationCue(:final cue)) {
          final late = presentor.elapsed - cue.at;
          told.add(cue.key);
          expect(late, lessThan(17.ms), reason: "It sounds with its picture");
        }
      });
  }

  final Presentor presentor;
  final told = <String>[];
  bool isReady = false;
  int _frames = 0;

  double get door => presentor.signals.read(_door);
  int get stage => presentor.position.value.stage;
  int get slide => presentor.position.value.slide;

  /// The view of the scene says that it is not ready, as one does in the frame
  /// after the scene came.
  void build() => presentor.holdWhile(() => !isReady);

  void play(Duration time) {
    final until = _frames + time.inMicroseconds * 60 ~/ 1000000;
    while (_frames < until) {
      presentor.tick(Duration(microseconds: ++_frames * 1000000 ~/ 60));
    }
  }
}

void main() {
  setUp(Playthrough.forgetShared);

  test("a talk waits for a scene for as long as it takes", () {
    final show = _Show()
      ..build()
      ..play(40.seconds);
    expect(show.door, 0, reason: "Nobody could see the door open");
    expect(show.told, isEmpty, reason: "Nor should it be heard");
    expect(
      show.presentor.visitTime,
      Duration.zero,
      reason: "A countdown on the slide would run out unseen",
    );

    show
      ..isReady = true
      ..play(1.seconds);
    expect(show.door, closeTo(50, 2), reason: "It plays from its start");
    expect(show.told.first, "room/opens", reason: "It starts with its sound");
  });

  test("a press during the wait skips nothing and is not lost", () {
    final show = _Show()
      ..build()
      ..play(1.seconds);
    show.presentor
      ..nextStage()
      ..nextStage()
      ..nextStage();
    show.play(1.seconds);
    expect(show.stage, 0, reason: "The scene is still not there");

    show
      ..isReady = true
      ..play(1.seconds);
    expect(show.stage, 0, reason: "The door is still opening");
    expect(show.door, closeTo(50, 2), reason: "It opens at its own pace");
    show.play(1500.ms);
    expect(show.stage, 1, reason: "The press counts once it is open");
    show.play(10.seconds);
    expect(show.stage, 1, reason: "Three impatient presses are one");
  });

  test("a press after the wait takes the place of the one before", () {
    final show = _Show()
      ..build()
      ..play(1.seconds);
    show.presentor.nextStage();
    show
      ..isReady = true
      ..play(1.seconds);
    show.presentor.nextStage();
    expect(show.stage, 1, reason: "The door moves on to where it goes next");
    show.play(10.seconds);
    expect(show.stage, 1, reason: "The press before is used up with it");
  });

  test("leaving during the wait forgets the press", () {
    final show = _Show(const [_Room(), _Plain()])
      ..build()
      ..play(1.seconds);
    show.presentor.nextStage();
    show.presentor.jumpTo(const PresentationPosition(1));
    expect(show.slide, 1, reason: "Choosing a slide goes at once");
    show
      ..isReady = true
      ..play(10.seconds);
    expect(show.stage, 0, reason: "The press was for another slide");
  });

  test("a later slide waits for its scene before anything is told", () {
    final show = _Show(const [_Plain(), _Room()])..play(1.seconds);
    show.told.clear();
    show.presentor.nextStage();
    expect(show.slide, 1, reason: "The slide with the scene comes");
    expect(show.told, isEmpty, reason: "Its view had no frame yet");
    show
      ..play(16.ms)
      ..build()
      ..play(10.seconds);
    expect(show.told, isEmpty, reason: "The scene is not ready");
    expect(show.door, 0, reason: "So the door stays shut");

    show
      ..isReady = true
      ..play(1.seconds);
    expect(show.told.first, "room/opens", reason: "They start together");
    expect(show.door, closeTo(50, 2), reason: "From the start of the move");
  });

  test("a scene that is there at once costs two frames", () {
    final show = _Show(const [_Plain(), _Room()])..play(1.seconds);
    show.told.clear();
    show.presentor.nextStage();
    show.play(1.seconds + 34.ms);
    expect(show.door, closeTo(50, 2), reason: "It hardly waits");
    expect(show.told.first, "room/opens", reason: "With its sound");
  });

  test("a slide without a scene is told at the press", () {
    final show = _Show(const [_Plain("first"), _Plain()])..play(1.seconds);
    show.told.clear();
    show.presentor.nextStage();
    expect(show.told, ["plain/words"], reason: "There is nothing to wait for");
  });
}
