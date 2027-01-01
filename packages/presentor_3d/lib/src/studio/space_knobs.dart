import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/src/light.dart";
import "package:presentor_3d/src/shot.dart";
import "package:presentor_3d/src/solid.dart";
import "package:presentor_3d/src/space.dart";
import "package:presentor_3d/src/spot.dart";
import "package:presentor_3d/src/studio/handles.dart";
import "package:presentor_3d/src/studio/kinds.dart";
import "package:presentor_3d/src/studio/path_knob.dart";
import "package:presentor_3d/src/studio/space_handle.dart";

/// Places of a solid that Studio can change.
extension SolidKnobs on Solid {
  /// A place for this solid that is changed in Studio with fields, and by
  /// dragging on the slide: over the page, higher, and around.
  ///
  /// Read it where the solid goes there, and list it in [Slide.controls]. The
  /// slide shows what there is to drag in the stages that end with the solid
  /// at this place. For a solid whose place is worked out (`follows`), read it
  /// there as a change of that place ([Spot.changed]).
  ///
  /// ```dart
  /// final lifted = unit.spotKnob("lifted", const Spot(960, 360, z: 210));
  ///
  /// yield unit.to(ref.read(lifted), 1200.ms);
  /// ```
  Knob<Spot> spotKnob(String name, Spot fallback, {String? label}) =>
      _SpotKnob(this, name, fallback, label: label);
}

/// Shots and lights of a space that Studio can change.
extension SpaceKnobs on Space {
  /// A shot for the camera of this space that is changed in Studio with
  /// sliders, and on the slide by dragging the camera around, closer, and to
  /// what it looks at. What the shot is of stays with the code.
  ///
  /// Read it where the camera goes there, and list it in [Slide.controls].
  /// The slide shows what there is to drag in the stages that end with this
  /// shot.
  ///
  /// ```dart
  /// final low = room.shotKnob("low", Shot.of(unit, turn: 24, tilt: 58));
  ///
  /// yield room.look(ref.read(low), 4.seconds);
  /// ```
  ///
  /// A shot that is worked out from another one, such as by [Shot.shifted] or
  /// [Shot.relativeTo], has no numbers of its own. Give the one it is worked
  /// out from here, and work it out where the setting is read. Both go at the
  /// top of a file, where Dart makes each when it is first used:
  ///
  /// ```dart
  /// const behind = Shot.at(960, 540, height: 900, turn: 200, tilt: 70);
  ///
  /// final bumps = Signal.constant(0.0);
  ///
  /// final chase = air.shotKnob("chase", behind);
  ///
  /// final Space air = Space(
  ///   "air",
  ///   follows: Signal.derived(
  ///     (signals) => signals.read(chase).shifted(0, 0, signals.read(bumps)),
  ///     initialValue: behind,
  ///   ),
  /// );
  /// ```
  Knob<Shot> shotKnob(String name, Shot fallback, {String? label}) =>
      _ShotKnob(this, name, fallback, label: label);

  /// A light for this space that is changed in Studio with sliders, and by
  /// dragging its sun over the slide.
  ///
  /// Read it where the light goes there, and list it in [Slide.controls]. The
  /// slide shows the sun in the stages that end with this light, and wherever
  /// the light is worked out from it (`shines`).
  ///
  /// ```dart
  /// final evening = room.lightKnob("evening", const Light(tilt: 75));
  ///
  /// yield room.shine(ref.read(evening), 2.seconds);
  /// ```
  Knob<Light> lightKnob(String name, Light fallback, {String? label}) =>
      _LightKnob(this, name, fallback, label: label);

  /// What Studio changes of [path], which the camera of this space goes along,
  /// in one line of its settings and on the slide.
  ///
  /// Where the playhead is, the picture is looked around, moved and brought
  /// closer by dragging, which changes the shot of the path there is most of in
  /// it. The settings show the way of the camera from above, and the timeline
  /// a block for every way it goes, to change when it begins and ends.
  ///
  /// A path that is worked out anew as the slide goes on has the same shots at
  /// every moment, so give it here as it is at any of them. What its shots are
  /// called is taken from it, and when they begin only while the slide does not
  /// show this path.
  ///
  /// Read it where the path is, and list it in [Deck.controls] or
  /// [Slide.controls]. The space and its setting need each other, so both go at
  /// the top of a file, where Dart makes each when it is first used:
  ///
  /// ```dart
  /// final seconds = Signal.constant(0.0);
  ///
  /// final flight = ShotPath(const Shot.at(960, 540, height: 900), const [
  ///   ShotLeg(0, 6, Shot.at(500, 300, height: 200, tilt: 40), id: "door"),
  /// ]);
  ///
  /// final camera = room.pathKnob("camera", flight);
  ///
  /// final Space room = Space(
  ///   "room",
  ///   follows: Signal.derived(
  ///     (signals) => flight
  ///         .edited(signals.read(camera))
  ///         .at(signals.read(seconds)),
  ///     initialValue: flight.from,
  ///   ),
  /// );
  /// ```
  Knob<PathEdits> pathKnob(String name, ShotPath path, {String? label}) =>
      PathKnob(this, name, path, label: label);
}

extension on BuildContext {
  /// Whether [signal] is worked out from [knob] on the slide around here.
  bool isFollowing(Signal<Object?> signal, Knob<Object> knob) =>
      Presentation.signalsOf(this).isFollowing(signal, knob);
}

class _SpotKnob extends Knob<Spot> {
  _SpotKnob(this.solid, super.name, super.fallback, {super.label})
    : super(kind: const SpotKind());

  final Solid solid;

  @override
  Widget buildHandle(BuildContext context, KnobEdit<KnobValues> edit) =>
      SpaceHandle(
        space: solid.room,
        signal: solid.place,
        knob: this,
        builder: (context, look, isChosen) => SpotHandle(
          solid,
          _placed(context, edit.of(this)),
          look,
          isChosen: isChosen,
        ),
      );

  /// [edit] as one of the place itself, for a solid whose place is worked out
  /// from the value of the knob.
  KnobEdit<Spot> _placed(BuildContext context, KnobEdit<Spot> edit) {
    if (!context.isFollowing(solid.place, this)) return edit;
    final place = Presentation.signalsOf(context).read(solid.place);
    final code = place.changeOf(edit.value);
    double short(double value) => (value * 10).roundToDouble() / 10;
    return edit.part(code.changed, (_, spot) {
      final change = spot.changeOf(code);
      return change.copyWith(
        x: short(change.x),
        y: short(change.y),
        z: short(change.z),
        turn: short(change.turn),
      );
    });
  }
}

class _ShotKnob extends Knob<Shot> {
  _ShotKnob(this.space, super.name, super.fallback, {super.label})
    : super(kind: ShotKind(_withNumbers(name, fallback)));

  final Space space;

  static Shot _withNumbers(String name, Shot shot) => shot.hasNumbers
      ? shot
      : throw ArgumentError.value(
          shot,
          "fallback",
          'The shot of "$name" is worked out from another one, so it has no '
              "numbers to change. Give the other one here, and shift it or "
              "take it from a place where the setting is read",
        );

  @override
  Widget buildHandle(BuildContext context, KnobEdit<KnobValues> edit) =>
      SpaceHandle(
        space: space,
        signal: space.camera,
        knob: this,
        builder: (context, look, isChosen) => ShotHandle(edit.of(this), look),
      );
}

class _LightKnob extends Knob<Light> {
  _LightKnob(this.space, super.name, super.fallback, {super.label})
    : super(kind: LightKind(fallback));

  final Space space;

  @override
  Widget buildHandle(BuildContext context, KnobEdit<KnobValues> edit) =>
      SpaceHandle(
        space: space,
        signal: space.light,
        knob: this,
        builder: (context, look, isChosen) => LightHandle(
          edit.of(this),
          look,
          isChosen: isChosen,
          turned: context.isFollowing(space.light, this)
              ? Presentation.signalsOf(context).read(space.light).turn -
                    edit.of(this).value.turn
              : 0,
        ),
      );
}
