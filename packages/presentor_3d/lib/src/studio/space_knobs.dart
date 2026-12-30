import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/src/light.dart";
import "package:presentor_3d/src/shot.dart";
import "package:presentor_3d/src/solid.dart";
import "package:presentor_3d/src/space.dart";
import "package:presentor_3d/src/spot.dart";
import "package:presentor_3d/src/studio/handles.dart";
import "package:presentor_3d/src/studio/kinds.dart";
import "package:presentor_3d/src/studio/space_handle.dart";

/// Places of a solid that Studio can change.
extension SolidKnobs on Solid {
  /// A place for this solid that is changed in Studio with fields, and by
  /// dragging on the slide: over the page, higher, and around.
  ///
  /// Read it where the solid goes there, and list it in [Slide.controls]. The
  /// slide shows what there is to drag in the stages that end with the solid
  /// at this place.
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
  Knob<Shot> shotKnob(String name, Shot fallback, {String? label}) =>
      _ShotKnob(this, name, fallback, label: label);

  /// A light for this space that is changed in Studio with sliders, and by
  /// dragging its sun over the slide.
  ///
  /// Read it where the light goes there, and list it in [Slide.controls]. The
  /// slide shows the sun in the stages that end with this light.
  ///
  /// ```dart
  /// final evening = room.lightKnob("evening", const Light(tilt: 75));
  ///
  /// yield room.shine(ref.read(evening), 2.seconds);
  /// ```
  Knob<Light> lightKnob(String name, Light fallback, {String? label}) =>
      _LightKnob(this, name, fallback, label: label);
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
        builder: (context, look, isChosen) =>
            SpotHandle(solid, edit.of(this), look, isChosen: isChosen),
      );
}

class _ShotKnob extends Knob<Shot> {
  _ShotKnob(this.space, super.name, super.fallback, {super.label})
    : super(kind: ShotKind(fallback));

  final Space space;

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
    : super(kind: const LightKind());

  final Space space;

  @override
  Widget buildHandle(BuildContext context, KnobEdit<KnobValues> edit) =>
      SpaceHandle(
        space: space,
        signal: space.light,
        knob: this,
        builder: (context, look, isChosen) =>
            LightHandle(edit.of(this), look, isChosen: isChosen),
      );
}
