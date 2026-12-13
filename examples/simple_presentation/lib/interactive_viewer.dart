import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

final _viewerSignal = Matrix4Signal();

class InteractiveViewerExample extends Slide {
  const InteractiveViewerExample();

  @override
  String get id => "InteractiveViewerExample";

  @override
  Widget build(BuildContext context) {
    return SignaledInteractiveViewer(
      signal: _viewerSignal,
      child: Center(
        child: Container(
          width: 300,
          height: 300,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Colors.blue, Colors.purple],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.3),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: const Center(
            child: Text(
              "Interactive Content",
              style: TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("start", (ref) sync* {});
    yield* ref.stage("zoom_in", (ref) sync* {
      yield* ref(_viewerSignal.scale(1.5, 800.milliseconds));
    });

    yield* ref.stage("pan", (ref) sync* {
      yield* ref(_viewerSignal.translate(600.milliseconds, x: 100, y: 50));
    });

    yield* ref.stage("bounce", (ref) sync* {
      yield* ref(
        _viewerSignal
            .scale(2.0, 500.milliseconds)
            .scaleTo(1.0, duration: 500.milliseconds),
      );
    });

    yield* ref(_viewerSignal(Matrix4.identity(), 1.seconds));
  }
}
