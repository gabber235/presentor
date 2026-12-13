import "package:material_ui/material_ui.dart";
import "package:matrix4_transform/matrix4_transform.dart";
import "package:presentor/presentor.dart";

final pictureFrameProperties = PictureFrameProperties.from(3);

class PictureFrameDemo extends Slide {
  const PictureFrameDemo();

  @override
  String get id => "PictureFrameDemo";

  @override
  Widget build(BuildContext context) => const PictureFrameWidget();

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("start", (ref) sync* {});

    yield* ref.stage("second_frame", (ref) sync* {
      yield* ref.all([
        pictureFrameProperties(1, 1800.ms),
        pictureFrameProperties.interactiveViewers[1]
            .transform(
              Matrix4Transform().scale(1.2).rotate(0.05),
              800.ms,
              curve: Curves.easeOutCubic,
            )
            .delayed(1600.ms),
      ]);
    });

    yield* ref.stage("rounded", (ref) sync* {
      yield* ref(pictureFrameProperties(2, 1800.ms, maxOuterRadius: 32.0));
    });

    yield* ref.stage("back", (ref) sync* {
      yield* ref(
        pictureFrameProperties(0, 3000.ms, curve: Curves.easeInOutQuart),
      );
    });
  }
}

class PictureFrameWidget extends StatelessWidget {
  const PictureFrameWidget({super.key});

  @override
  Widget build(BuildContext context) {
    return PictureFrame(
      properties: pictureFrameProperties,
      spacing: 4,
      children: [
        _buildPage(
          color: Colors.blue,
          number: 1,
          title: "First Page",
          description: "Interactive viewer with animated border transitions",
        ),
        _buildPage(
          color: Colors.green,
          number: 2,
          title: "Second Page",
          description: "Smoothly animated between pages with zoom support",
        ),
        _buildPage(
          color: Colors.orange,
          number: 3,
          title: "Third Page",
          description: "Works with your animation framework perfectly",
        ),
      ],
    );
  }

  Widget _buildPage({
    required Color color,
    required int number,
    required String title,
    required String description,
  }) {
    return DecoratedBox(
      decoration: BoxDecoration(color: color),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              number.toString(),
              style: const TextStyle(
                fontSize: 120,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              title,
              style: const TextStyle(
                fontSize: 36,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 48.0),
              child: Text(
                description,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 20, color: Colors.white70),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
