import "package:presentor/presentor.dart";
import "package:starlink/queue/queue_director.dart";

/// The world a scene starts from when the scene before it left the queue of
/// [stage] full and at rest with every packet of [flow], for a test that
/// plays a later scene by itself.
Signals afterAFullQueue(QueueStage stage, {int flow = 0}) =>
    Signals()..patchAll(Playthrough([_FullQueue(stage, flow)]).worldAt(1));

class _FullQueue extends Slide {
  const _FullQueue(this.stage, this.flow);

  @override
  String get id => "_FullQueue";

  final QueueStage stage;
  final int flow;

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    QueueDirector(ref, stage).fill(stage.capacity, flow: flow);
  }
}
