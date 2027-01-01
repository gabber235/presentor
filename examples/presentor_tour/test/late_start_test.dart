import "package:flutter_test/flutter_test.dart";
import "package:presentor/engine.dart";
import "package:presentor/presentor.dart";
import "package:presentor_tour/presentor_tour.dart";

final _slides = presentorTourDeck.slides;

/// Every stage of every scene after the first stage, where the deck opens
/// without a jump.
final _targets = [
  for (final (slide, _) in _slides.indexed)
    for (
      var stage = 0;
      stage < Playthrough.shared(_slides).stageCount(slide);
      stage++
    )
      if (slide > 0 || stage > 0) PresentationPosition(slide, stage),
];

/// The value of every signal in [signals].
Map<Signal, Object?> _world(Signals signals) => signals.debugValues;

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
      elapsed = elapsed.frameAfter;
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
  test("opening the tour at any stage shows what clicking through to it "
      "shows", () {
    expect(
      _targets,
      hasLength(greaterThan(_slides.length)),
      reason: "Setup: the tour should have scenes of several stages",
    );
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
        equals(rest.world),
        reason: "Opening at $target should show the world clicking to it does",
      );
      final step = opened.playthrough.steps(target.slide)[target.stage];
      expect(
        step.duration,
        rest.stageTime,
        reason: "The stage at $target should take as long as clicked through",
      );
      expect(
        step.notes.map((note) => note.text),
        containsAllInOrder(rest.notes),
        reason: "The stage at $target should say what it says clicked through",
      );

      opened.tick(Duration.zero);
      expect(
        _world(opened.signals),
        equals(rest.nextFrame),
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
      start: const PresentationPosition(3, 1),
    );
    addTearDown(first.dispose);
    final again = Presentor(
      signals: Signals(),
      slides: _slides,
      start: const PresentationPosition(7),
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
