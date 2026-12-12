import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:starlink/queue/queue_director.dart";
import "package:starlink/queue/queue_state.dart";
import "package:starlink/queue/reconfig_cast.dart";
import "package:starlink/starlink.dart";

/// Scenes 10 to 13 by their place in the deck: they play on one queue.
const _scene10 = 9;
const _scene12 = 11;
const _scene13 = 12;

extension on Presentor {
  QueueState get queue => signals.read(reconfigDownlink.queue);

  /// The packets the tiles of [stage] show, in order of number.
  List<int> shown(QueueStage stage) => [
    for (final sprite in stage.sprites)
      if (signals.read(sprite.packet) != 0 && signals.read(sprite.opacity) > 0)
        signals.read(sprite.packet),
  ]..sort();

  void playTo(Duration time) {
    while (elapsed < time) {
      final next = elapsed + 10.ms;
      tick(next < time ? next : time);
    }
  }
}

void main() {
  test("a jump to a later scene starts from the queue that playing up to it "
      "leaves", () {
    final play = Playthrough(starlinkDeck.slides);
    QueueState leftBefore(int scene) =>
        play.worldAt(scene)[reconfigDownlink.queue]!.value as QueueState;

    for (var scene = _scene10 + 1; scene <= _scene13; scene++) {
      final jumped = Presentor(
        signals: Signals(),
        slides: starlinkDeck.slides,
        start: PresentationPosition(scene),
      );
      addTearDown(jumped.dispose);

      // A jump shows the scene's first stage at rest, so the queue has moved
      // on from the start of the scene by what that stage did.
      final left = leftBefore(scene);
      expect(
        left.history,
        isNotEmpty,
        reason: "Setup: the scenes before should have sent packets",
      );
      expect(
        jumped.queue.history.take(left.history.length),
        left.history,
        reason:
            "Scene ${scene + 1} should carry on from everything the queue "
            "sent and dropped in the scenes played before it",
      );
      expect(
        jumped.queue.nextId,
        greaterThanOrEqualTo(left.nextId),
        reason:
            "The packets of scene ${scene + 1} should be numbered on from the "
            "scene before it, not from a queue made again",
      );
      jumped
        ..tick(Duration.zero)
        ..tick(1.ms);
      expect(
        jumped.shown(reconfigDownlink),
        containsAll([for (final packet in jumped.queue.packets) packet.id]),
        reason: "Every queued packet should have its tile after a jump",
      );
    }
  });

  test("going back a stage restores the queue of that stage", () {
    Presentor scene(PresentationPosition start) {
      final presentor = Presentor(
        signals: Signals(),
        slides: starlinkDeck.slides,
        start: start,
      );
      addTearDown(presentor.dispose);
      return presentor;
    }

    // Scene 12's third step keeps the queue full while the AQM drops, so
    // packets keep arriving through it.
    final presentor = scene(const PresentationPosition(_scene12, 2))
      ..tick(Duration.zero)
      ..playTo(20.seconds);
    final later = presentor.queue;
    presentor.previousStage();

    expect(presentor.position.value, const PresentationPosition(_scene12, 1));
    expect(
      presentor.queue,
      scene(const PresentationPosition(_scene12, 1)).queue,
      reason:
          "Going back should give the queue as the stage first had it, with "
          "nothing of the later stage left in it",
    );
    expect(
      presentor.queue.nextId,
      lessThan(later.nextId),
      reason: "Setup: the later stage should have moved the queue on",
    );
    presentor.tick(presentor.elapsed + 1.ms);
    expect(
      presentor.shown(reconfigDownlink),
      containsAll([for (final packet in presentor.queue.packets) packet.id]),
      reason: "Every queued packet should have its tile after going back",
    );
  });
}
