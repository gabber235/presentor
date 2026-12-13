import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

final _title = TransitionProperties(
  opacity: Signal.constant(0.0),
  transform: Matrix4Signal.transformed(y: -20),
  debugLabel: "slide_title",
);

final _subtitle = TransitionProperties(
  opacity: Signal.constant(0.0),
  transform: Matrix4Signal.transformed(y: 20),
  debugLabel: "slide_subtitle",
);

final _leftBox = TransitionProperties(
  opacity: Signal.constant(0.0),
  transform: Matrix4Signal.transformed(x: -30),
  debugLabel: "slide_left_box",
);

final _rightBox = TransitionProperties(
  opacity: Signal.constant(0.0),
  transform: Matrix4Signal.transformed(x: 30),
  debugLabel: "slide_right_box",
);

final _centerBox = TransitionProperties.hidden(debugLabel: "slide_center_box");

class SlideTransitionsDemo extends Slide {
  const SlideTransitionsDemo();

  @override
  String get id => "SlideTransitionsDemo";

  @override
  Widget build(BuildContext context) => const SlideTransitionsWidget();

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("start", (ref) sync* {});

    yield* ref.stage("titles", (ref) sync* {
      yield* ref(_title.slideIn(400.ms, from: Edge.top, distance: 20));
      yield* ref.waitFor(200.ms);

      yield* ref(_subtitle.slideIn(400.ms, from: Edge.bottom, distance: 20));
    });

    yield* ref.stage("side_boxes", (ref) sync* {
      yield* ref.stagger([
        _leftBox.slideIn(300.ms, from: Edge.left, distance: 30),
        _rightBox.slideIn(300.ms, from: Edge.right, distance: 30),
      ]);
    });

    yield* ref.stage("center_box", (ref) sync* {
      yield* ref(_centerBox.slideIn(500.ms, from: Edge.bottom, distance: 40));
    });

    yield* ref.stage("slide_out", (ref) sync* {
      yield* ref.all([
        _leftBox.slideOut(300.ms, to: Edge.left, distance: 50),
        _rightBox.slideOut(300.ms, to: Edge.right, distance: 50),
        _centerBox.slideOut(300.ms, to: Edge.top, distance: 50),
      ]);
    });
  }
}

class SlideTransitionsWidget extends StatelessWidget {
  const SlideTransitionsWidget({super.key});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 40,
        children: [
          Transition(
            properties: _title,
            child: Text(
              "Slide Transitions",
              style: TextStyle(
                fontSize: 48,
                fontWeight: FontWeight.w800,
                color: colorScheme.primary,
              ),
            ),
          ),
          Transition(
            properties: _subtitle,
            child: Text(
              "Easy opacity + transform animations",
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w400,
                color: colorScheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 40,
            children: [
              Transition(
                properties: _leftBox,
                child: _ColoredBox(color: colorScheme.tertiary, label: "Left"),
              ),
              Transition(
                properties: _centerBox,
                child: _ColoredBox(color: colorScheme.primary, label: "Center"),
              ),
              Transition(
                properties: _rightBox,
                child: _ColoredBox(
                  color: colorScheme.secondary,
                  label: "Right",
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ColoredBox extends StatelessWidget {
  const _ColoredBox({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 120,
      height: 120,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(12),
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
