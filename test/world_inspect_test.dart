import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

final _camera = Signal.constant(
  const Rect.fromLTWH(0, 0, 800, 450),
  debugLabel: "camera",
);

final _card = BoxActor(
  "card",
  const Place.rect(Rect.fromLTWH(100, 50, 200, 100)),
  (context) => const ColoredBox(color: Color(0xFF336699)),
);

final _label = BoxActor(
  "label",
  const Place.rect(Rect.fromLTWH(20, 10, 100, 40)),
  (context) => const Text("Queue", style: TextStyle(fontSize: 20)),
  parent: _card,
);

/// A page that is a world of its own with a card and a label on it, seen
/// through a camera that zooms in to the top left quarter on the second
/// stage.
class _Scene extends Slide {
  const _Scene();

  @override
  String get id => "_Scene";

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => World(camera: _camera, actors: [_card]);

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {
      yield* ref.all([
        _card.presence(1, 200.ms),
        _label.fadeIn(duration: 200.ms),
      ]);
    });
    yield* ref.stage("two", (ref) sync* {
      yield* ref(_camera(const Rect.fromLTWH(0, 0, 400, 225), 200.ms));
    });
  }
}

void main() {
  testWidgets("a frame names every actor with its rect in canvas pixels", (
    tester,
  ) async {
    final take = await tester.take(
      Deck(
        title: "World",
        slides: const [_Scene()],
        designSize: const Size(800, 450),
      ),
      0,
    );
    await take.seek(stage: 0, time: 1.seconds);
    final frame = take.frame();

    expect(
      frame.named("card").single.bounds,
      const Rect.fromLTWH(100, 50, 200, 100),
    );
    expect(
      frame.named("label").single.bounds,
      const Rect.fromLTWH(120, 60, 100, 40),
      reason: "A child's rect should be placed from its parent's box",
    );
    expect(
      frame.within("label").map((shape) => shape.label),
      contains("Queue"),
      reason: "What an actor shows should be known to be inside it",
    );

    await take.seek(stage: 1, time: 1.seconds);
    expect(
      take.frame().named("card").single.bounds,
      const Rect.fromLTWH(200, 100, 400, 200),
      reason: "The camera should scale what the frame reports",
    );
  });

  testWidgets("a frame leaves out an actor the world does not show", (
    tester,
  ) async {
    final take = await tester.take(
      Deck(
        title: "World",
        slides: const [_Fades()],
        designSize: const Size(800, 450),
      ),
      0,
    );

    await take.seek(stage: 0, time: 1.seconds);
    expect(
      take.frame().named("ghost").single.opacity,
      closeTo(0.5, 0.01),
      reason: "A shape should be as opaque as the actor it is in is present",
    );
    expect(
      take.frame().within("ghost").map((shape) => shape.opacity),
      everyElement(closeTo(0.5, 0.01)),
    );

    await take.seek(stage: 1, time: 1.seconds);
    expect(
      take.frame().named("ghost"),
      isEmpty,
      reason: "An actor that is gone should not be reported as on screen",
    );
  });
}

final _ghost = BoxActor(
  "ghost",
  const Place.rect(Rect.fromLTWH(100, 50, 200, 100)),
  (context) => const Text("Boo", style: TextStyle(fontSize: 20)),
);

/// A ghost that is half there, then gone while it is still on stage.
class _Fades extends Slide {
  const _Fades();

  @override
  String get id => "_Fades";

  @override
  bool get hasFooter => false;

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {
      yield* ref(_ghost.fadeIn(duration: Duration.zero));
      ref.set(_ghost.presence, 0.5);
    });
    yield* ref.stage("two", (ref) sync* {
      ref.set(_ghost.presence, 0.0);
    });
  }
}
