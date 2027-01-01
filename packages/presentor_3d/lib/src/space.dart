import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/src/light.dart";
import "package:presentor_3d/src/render/space_view.dart";
import "package:presentor_3d/src/shot.dart";
import "package:presentor_3d/src/solid.dart";
import "package:presentor_3d/src/viewpoint.dart";

/// Draws what is behind the solids of a space on a canvas of the size of the
/// space, for a picture from [view].
typedef SpaceBackdrop = void Function(Canvas canvas, Viewpoint view);

/// A box of the slide with depth, in which [Solid]s stand: seen through a
/// [camera], lit by a [light], with any other actor among them at a point of
/// a solid.
///
/// It is a [BoxActor], so it fills the slide or sits in a card, moves and
/// carries on between slides. What the slide shows behind it stays in view.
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
  ///
  /// With [follows] the camera is worked out by a signal of its own, such as
  /// one that takes a [ShotPath], and [look] has nothing to move. With
  /// [shines] the light is, such as that of a day that breaks while a story
  /// goes on, and [shine] has nothing to change.
  Space(
    String name, {
    Place place = Place.fill,
    Shot camera = const Shot.page(),
    Signal<Shot>? follows,
    Light light = Light.page,
    Signal<Light>? shines,
    this.loads,
    this.behind,
    this.front,
    this.within,
    super.parent,
    super.order,
  }) : camera = follows ?? Signal.constant(camera, debugLabel: "$name camera"),
       light = shines ?? Signal.constant(light, debugLabel: "$name light"),
       super(name, place, _nothing);

  /// What its camera shows.
  final Signal<Shot> camera;

  /// The light in it.
  final Signal<Light> light;

  /// Reads what [behind] draws with, such as pictures and shaders. The space
  /// waits for it like for its own engine, and so does the clock of the talk.
  /// It may keep what it read for the next space: like the engine it runs
  /// outside the zone of the test that asks first.
  final Future<void> Function()? loads;

  /// Draws what is behind all solids, in the same picture as they are, from
  /// the signals it reads and from where the camera is: a sky, a sea, a town
  /// far away. Without it the slide shows there.
  ///
  /// ```dart
  /// behind: (read) {
  ///   final clouds = read(wind);
  ///   return (canvas, view) => canvas.drawSky(view, clouds);
  /// },
  /// ```
  final SpaceBackdrop Function(SignalReader read)? behind;

  /// Draws in front of all solids, in the same picture as they are, like
  /// [behind] does behind them: a name next to a thing, a line drawn on it.
  /// Nothing in the space can be in front of it.
  final SpaceBackdrop Function(SignalReader read)? front;

  /// Two corners of the box in which light goes from one thing to the next,
  /// each x, y and z of the slide. What stands outside gets the light of the
  /// sky as it is. The smaller the box, the finer that light. By default it
  /// holds the page and what stands on it.
  final ((double, double, double), (double, double, double))? within;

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

  @override
  bool get takesTime => true;

  static Widget _nothing(BuildContext context) => const SizedBox.shrink();

  @override
  Widget build(BuildContext context) => SpaceView(this);
}
