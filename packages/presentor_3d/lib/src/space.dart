import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/src/light.dart";
import "package:presentor_3d/src/render/space_view.dart";
import "package:presentor_3d/src/shot.dart";
import "package:presentor_3d/src/solid.dart";

/// A box of the slide with depth, in which [Solid]s stand: seen through a
/// [camera], lit by a [light], with any other actor among them at a point of
/// a solid.
///
/// It is a [BoxActor], so it fills the slide or sits in a card, moves and
/// carries on between slides. Nothing is drawn behind the solids, so what the
/// slide shows there stays in view.
///
/// ```dart
/// final room = Space("room");
///
/// yield [
///   room.look(Shot.of(unit, tilt: 65, turn: 20), 3.seconds),
///   room.shine(const Light(turn: -40), 2.seconds),
/// ].all();
/// ```
class Space extends BoxActor {
  /// A space called [name] that starts at [place], by default all of the
  /// slide, seen through [camera] in [light].
  Space(
    String name, {
    Place place = Place.fill,
    Shot camera = const Shot.page(),
    Light light = Light.page,
    super.parent,
    super.order,
  }) : camera = Signal.constant(camera, debugLabel: "$name camera"),
       light = Signal.constant(light, debugLabel: "$name light"),
       super(name, place, _nothing);

  /// What its camera shows.
  final Signal<Shot> camera;

  /// The light in it.
  final Signal<Light> light;

  /// Moves the camera to [shot] in [duration], out of the move it may still be
  /// in ([Signal.flow]): pressing next early makes it swing on to the next
  /// shot without a stop.
  Script look(
    Shot shot,
    Duration duration, {
    Curve curve = const FlowCurve(),
  }) => camera.flow(shot, duration, builder: Shot.tween, curve: curve);

  /// Changes the light to [light] in [duration].
  Script shine(
    Light light,
    Duration duration, {
    Curve curve = const FlowCurve(),
  }) => this.light.flow(light, duration, builder: Light.tween, curve: curve);

  static Widget _nothing(BuildContext context) => const SizedBox.shrink();

  @override
  Widget build(BuildContext context) => SpaceView(this);
}
