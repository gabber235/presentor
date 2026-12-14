import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:starlink/queue/aqm_charts.dart";
import "package:starlink/starlink.dart";

final _slides = starlinkDeck.slides;

/// Positions all through the deck, in the order a click through reaches
/// them: early scenes, the long reconfiguration scene and the scenes that
/// carry its queue on.
const _targets = [
  PresentationPosition(1, 2),
  PresentationPosition(4, 3),
  PresentationPosition(7, 5),
  PresentationPosition(9),
  PresentationPosition(9, 4),
  PresentationPosition(10, 2),
  PresentationPosition(11, 6),
  PresentationPosition(12, 2),
];

/// The value of every signal in [signals], with values that have no
/// equality of their own put as what they hold.
Map<Signal, Object?> _world(Signals signals) => {
  for (final MapEntry(:key, :value) in signals.debugValues.entries)
    key: value is Trace ? value.points : value,
};

/// [world] as a matcher: every number within a microsecond's worth, since
/// a press that finds its stage still moving plays that frame on the
/// animation's own clock, so the presentation's ticks after it fall a
/// frame later on the talk's frame grid, whose frames last 16666 or 16667
/// microseconds, and a clock ends a microsecond apart.
Map<Signal, Object?> _near(Map<Signal, Object?> world) => {
  for (final MapEntry(:key, :value) in world.entries) key: _nearValue(value),
};

/// [value] as a matcher of numbers within a microsecond's worth ([_near]).
Object? _nearValue(Object? value) => switch (value) {
  final double number => closeTo(number, 1e-5),
  final List<Object?> values => [for (final item in values) _nearValue(item)],
  _ => value,
};

/// Where a presenter who clicks through a deck from its start stands at a
/// stage once it came to rest: the world, the world one frame on without
/// time passing, how long the stage took and what was said in it.
typedef _Rest = ({
  Map<Signal, Object?> world,
  Map<Signal, Object?> nextFrame,
  Duration stageTime,
  List<String> notes,
});

/// Clicks through [slides] from the start, frame by frame, pressing next
/// the moment every stage comes to rest, and keeps where it stands at each
/// of [targets]. The deck's play gives the world only for its first
/// chapter, so everything after is played live.
Map<PresentationPosition, _Rest> _clickThrough(
  List<Slide> slides,
  List<PresentationPosition> targets,
) {
  final presentor = Presentor(signals: Signals(), slides: slides);
  addTearDown(presentor.dispose);
  final rests = <PresentationPosition, _Rest>{};
  var elapsed = Duration.zero;
  presentor.tick(elapsed);
  while (rests.length < targets.length) {
    final animator = presentor.animationRef.animator;
    for (var frame = 0; !animator.waitsForInput; frame++) {
      expect(frame, lessThan(36000), reason: "Every stage comes to rest");
      elapsed = Animator.frameAfter(elapsed);
      presentor.tick(elapsed);
    }
    final position = presentor.position.value;
    if (targets.contains(position)) {
      final world = _world(presentor.signals);
      presentor.tick(elapsed);
      rests[position] = (
        world: world,
        nextFrame: _world(presentor.signals),
        stageTime: presentor.stageTime,
        notes: animator.notesAt(position.stage),
      );
    }
    presentor.nextStage();
  }
  return rests;
}

void main() {
  test("opening the deck at a late stage shows what clicking through to it "
      "shows", () {
    final clicked = _clickThrough(_slides, _targets);
    for (final target in _targets) {
      final rest = clicked[target]!;
      final opened = Presentor(
        signals: Signals(),
        slides: _slides,
        start: target,
      );
      addTearDown(opened.dispose);
      expect(
        _world(opened.signals),
        equals(_near(rest.world)),
        reason: "Opening at $target should show the world clicking to it does",
      );
      final step = opened.playthrough.steps(target.slide)[target.stage];
      expect(
        Animator.frameOf(step.duration),
        Animator.frameOf(rest.stageTime),
        reason:
            "The stage at $target should take as many frames as clicked "
            "through",
      );
      expect(
        step.notes.map((note) => note.text),
        containsAllInOrder(rest.notes),
        reason: "The stage at $target should say what it says clicked through",
      );

      opened.tick(Duration.zero);
      expect(
        _world(opened.signals),
        equals(_near(rest.nextFrame)),
        reason:
            "The first frame after opening at $target should show what the "
            "next frame of clicking through shows",
      );
      expect(
        opened.animationRef.animator.notesAt(target.stage),
        rest.notes,
        reason:
            "The presenter should read the notes at $target it reads "
            "clicked through",
      );
    }
  });

  test("opening the same deck again shares its play", () {
    final first = Presentor(
      signals: Signals(),
      slides: _slides,
      start: const PresentationPosition(9, 3),
    );
    addTearDown(first.dispose);
    final again = Presentor(
      signals: Signals(),
      slides: _slides,
      start: const PresentationPosition(12),
    );
    addTearDown(again.dispose);
    expect(
      again.playthrough,
      same(first.playthrough),
      reason:
          "A second presenter on the same slides should not play the "
          "deck through again",
    );
  });
}
