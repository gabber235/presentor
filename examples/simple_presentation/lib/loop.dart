import "dart:math";

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

final transform = Matrix4Signal(debugLabel: "loop_transform");

class Loop extends Slide {
  const Loop();

  @override
  String get id => "Loop";
  @override
  Widget build(BuildContext context) => const LoopWidget();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    late final LoopPerformerFactory looper;
    yield* ref.stage("start", (ref) sync* {});
    yield* ref.stage("wobble", (ref) sync* {
      yield* ref.loop(
        "wobble",
        () => transform
            .scale(0.8, 200.ms)
            .scaleTo(1.2)
            .scaleTo(0.95)
            .scaleTo(1)
            .rotateTo(pi),
        times: 3,
      );
    });
    yield* ref.stage("circle", (ref) sync* {
      yield* ref(transform.translate(1.seconds, x: -200, y: 200));
      looper = ref.loop(
        "circle",
        () => transform
            .translate(1.seconds, x: -200, y: -200)
            .translateTo(x: 200, y: -200)
            .translateTo(x: 200, y: 200)
            .translateTo(x: -200, y: 200),
      );
      yield looper;
    });
    ref.cancel(looper);
    yield* ref(transform.translate(x: 0, y: 0, 1.seconds));
  }
}

class LoopWidget extends ConsumerWidget {
  const LoopWidget({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Center(
      child: SignaledTransform(
        signal: transform,
        child: Container(width: 200, height: 200, color: Colors.blue),
      ),
    );
  }
}
