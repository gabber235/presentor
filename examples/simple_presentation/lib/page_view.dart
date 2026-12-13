import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

final pageSignal = Signal<double>.constant(0.0, debugLabel: "page_index");

class AnimatedPageViewDemo extends Slide {
  const AnimatedPageViewDemo();

  @override
  String get id => "AnimatedPageViewDemo";

  @override
  Widget build(BuildContext context) => const PageViewWidget();

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("first_page", (ref) sync* {});

    yield* ref.stage("second_page", (ref) sync* {
      yield* ref(pageSignal(1, 1300.milliseconds));
    });

    yield* ref.stage("bounce", (ref) sync* {
      yield* ref(
        pageSignal(1.5, 750.milliseconds, curve: ElasticOutCurve(0.9)),
      );
    });

    yield* ref.stage("third_page", (ref) sync* {
      yield* ref(pageSignal(2, 600.milliseconds));
    });
  }
}

class PageViewWidget extends StatelessWidget {
  const PageViewWidget({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(32.0),
          child: Text(
            "SignaledPageView Demo",
            style: Theme.of(context).textTheme.headlineMedium,
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: SignaledWipe(
              signal: pageSignal,
              outerBorderRadius: BorderRadius.circular(24),
              innerBorderRadius: BorderRadius.circular(12),
              spacing: 4,
              innerShadow: BoxShadow(
                color: Colors.black,
                blurRadius: 16,
                offset: Offset(0, 0),
              ),
              children: [
                _buildPage(
                  color: Colors.blue,
                  number: 1,
                  title: "First Page",
                  description: "This is the first page of the demo",
                ),
                _buildPage(
                  color: Colors.green,
                  number: 2,
                  title: "Second Page",
                  description: "Smoothly animated between pages",
                ),
                _buildPage(
                  color: Colors.orange,
                  number: 3,
                  title: "Third Page",
                  description: "Works with your animation framework",
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 32),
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
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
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
