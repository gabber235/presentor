import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

const _staggers = 10;
final translations = Matrix4Signal.list(
  _staggers,
  label: "staggered_transform",
);

class Staggered extends Slide {
  const Staggered();

  @override
  String get id => "Staggered";
  @override
  Widget build(BuildContext context) => const StaggeredWidget();

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("start", (ref) sync* {});
    yield* ref.stage("rise", (ref) sync* {
      yield* ref.stagger(
        translations.map(
          (translation) => translation
              .translate(500.ms, y: -200)
              .translateTo(y: 200, duration: 1000.ms)
              .translateTo(y: 0, duration: 500.ms),
        ),
      );
      yield* ref.stagger(
        translations.map(
          (translation) => translation
              .scale(0.8, 200.ms)
              .scaleTo(1.2)
              .scaleTo(0.95)
              .scaleTo(1),
        ),
        stagger: 20.ms,
      );
    });
  }
}

class StaggeredWidget extends ConsumerWidget {
  const StaggeredWidget({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SizedBox(
      height: double.infinity,
      child: Row(
        spacing: 30,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < _staggers; i++)
            SignaledTransform(
              signal: translations[i],
              child: Container(width: 100, height: 100, color: Colors.blue),
            ),
        ],
      ),
    );
  }
}
