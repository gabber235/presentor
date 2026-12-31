import "dart:async";

import "package:flutter/scheduler.dart";
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/src/light.dart";
import "package:presentor_3d/src/render/bodies.dart";
import "package:presentor_3d/src/render/engine.dart";
import "package:presentor_3d/src/render/space_view.dart";
import "package:presentor_3d/src/render/warm_up.dart";
import "package:presentor_3d/src/shape.dart";
import "package:presentor_3d/src/shot.dart";
import "package:presentor_3d/src/solid.dart";
import "package:presentor_3d/src/space.dart";
import "package:presentor_3d/src/spot.dart";

/// Gets a deck ready for the [Space]s in it from its first slide on, for a
/// deck that opens with ordinary slides.
///
/// A space gets ready by itself while its slide shows it flat. This does the
/// long part of that earlier: it loads the engine and has the graphics card
/// build its programs, a piece at a time while nothing on the slide moves.
/// The first space may then come at any moment.
///
/// ```dart
/// final engines = Deck(
///   title: "Engines",
///   extensions: const [Spaces()],
///   slides: [...],
/// );
/// ```
class Spaces extends PresentationExtension {
  /// Creates the extension.
  const Spaces();

  @override
  Widget build(
    BuildContext context, {
    required Presentor presentor,
    required String? title,
    required Widget child,
  }) => _Preparation(presentor, child);
}

class _Preparation extends StatefulWidget {
  const _Preparation(this.presentor, this.child);

  final Presentor presentor;
  final Widget child;

  @override
  State<_Preparation> createState() => _PreparationState();
}

class _PreparationState extends State<_Preparation> {
  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted || DrawnFor.of(context) != DrawnFor.audience) return;
      unawaited(_prepare());
    });
  }

  /// A space that comes tells itself what is wrong, so nothing is said here.
  Future<void> _prepare() async {
    final SpaceScene scene;
    try {
      scene = SpaceScene(await Engine.load(), () {});
    } on Object {
      return;
    }
    try {
      const page = Size(1920, 1080);
      scene.follow(
        _stances,
        const Shot.page().resolve(page, (_) => null),
        Light.lerp(Light.page, const Light(), .001),
        (_) => null,
        dotsPerUnit: 1,
        page: page,
      );
      await scene.warmUp(Breath(widget.presentor).call);
    } finally {
      scene.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

const _any = Surface(Color(0xffffffff));

/// One of each kind of surface the engine has a program for.
final _stances = [
  for (final (shape, presence) in <(Shape, double)>[
    (const Shape.box(300, 200, 50, surface: _any), 1),
    (const Shape.sheet(300, 200, surface: _any), 1),
    (const Shape.box(300, 200, 50, surface: _any), .5),
    (const Shape.sheet(300, 200, surface: _any), .5),
  ])
    Stance(
      solid: Solid("any", const Spot(960, 540), (_) => shape),
      toSpace: const Spot(960, 540).toParent,
      onPage: const Spot(960, 540).onPage,
      presence: presence,
      shape: shape,
      isFlat: false,
    ),
];
