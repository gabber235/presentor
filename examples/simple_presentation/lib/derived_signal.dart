import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

final primaryOpacity = Signal(defaultOpacity, debugLabel: "primary_opacity");
final derivedOpacity = Signal(defaultOpacity, debugLabel: "derived_opacity");

class DerivedSignal extends Slide {
  const DerivedSignal();

  @override
  String get id => "DerivedSignal";
  @override
  Widget build(BuildContext context) => const DerivedSignalWidget();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("derive", (ref) sync* {
      ref.derive(derivedOpacity, (signals) {
        final value = signals.read(primaryOpacity);
        return 1.0 - value;
      });
    });
    yield* ref.stage("fade", (ref) sync* {
      yield* ref(
        primaryOpacity(1, 1.seconds, curve: Curves.linear).to(0).to(1),
      );
    });
  }
}

class DerivedSignalWidget extends ConsumerWidget {
  const DerivedSignalWidget({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SizedBox(
      width: double.infinity,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SignaledOpacity(
            signal: primaryOpacity,
            child: Container(width: 200, height: 200, color: Colors.blue),
          ),
          SignaledOpacity(
            signal: derivedOpacity,
            child: Container(width: 200, height: 200, color: Colors.red),
          ),
        ],
      ),
    );
  }
}
