import "package:material_ui/material_ui.dart";
import "package:matrix4_transform/matrix4_transform.dart";
import "package:presentor/presentor.dart";
import "package:simple_presentation/derived_signal.dart";
import "package:simple_presentation/graph.dart";
import "package:simple_presentation/interactive_viewer.dart";
import "package:simple_presentation/item_list.dart";
import "package:simple_presentation/loop.dart";
import "package:simple_presentation/managed_stack.dart";
import "package:simple_presentation/page_view.dart";
import "package:simple_presentation/picture_frame.dart";
import "package:simple_presentation/slide_transitions.dart";
import "package:simple_presentation/stack.dart";
import "package:simple_presentation/staggered.dart";
import "package:simple_presentation/text.dart";

/// Where to record rehearsals, from `--dart-define=REHEARSALS=<file>`.
// ignore: do_not_use_environment
const _rehearsals = String.fromEnvironment("REHEARSALS");

void main() {
  Deck(
    title: "Simple Presentation",
    theme: buildTheme(Brightness.dark),
    designSize: const Size(1920, 1080),
    plannedDuration: const Duration(minutes: 10),
    rehearsals: switch (_rehearsals) {
      "" => null,
      final path => RehearsalFile(path),
    },
    slides: [
      const GraphDemo(),
      const ManagedStackDemo(),
      const PictureFrameDemo(),
      const AnimatedPageViewDemo(),
      const InteractiveViewerExample(),
      const AnimatedStack(),
      const ItemListDemo(),
      const AnimatedText(),
      const MovingBoxes(),
      const DerivedSignal(),
      const Loop(),
      const Staggered(),
      const SlideTransitionsDemo(),
    ],
  ).run();
}

final opacity = Signal(defaultOpacity, debugLabel: "main_opacity");
final transform = Matrix4Signal(debugLabel: "main_transform");

class MovingBoxes extends Slide {
  const MovingBoxes();

  @override
  String get id => "MovingBoxes";
  @override
  Widget build(BuildContext context) => const AnimatedBoxesWidget();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("start", (ref) sync* {});

    yield* ref.stage("left", (ref) sync* {
      yield* ref(transform.translate(x: -200, 1.seconds));
    });

    yield* ref.stage("down", (ref) sync* {
      yield* ref(transform.translate(y: 200, 1.seconds));
    });

    yield* ref.stage("up_right", (ref) sync* {
      yield* ref(transform.translate(x: 400, y: -200, 1.seconds));
    });

    yield* ref.all([
      opacity(0.5, 1.seconds).to(1.0),
      transform
          .transform(Matrix4Transform().left(-200).scale(0.5), 1000.ms)
          .to(Matrix4Transform().up(-20).scale(1.0).matrix4),
    ]);
  }
}

class AnimatedBoxesWidget extends StatelessWidget {
  const AnimatedBoxesWidget({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SignaledTransform(
            signal: transform,
            child: SignaledOpacity(
              signal: opacity,
              child: Container(width: 200, height: 200, color: Colors.blue),
            ),
          ),
        ],
      ),
    );
  }
}
