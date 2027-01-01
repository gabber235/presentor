import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";

import "camera.dart";
import "day.dart";
import "film.dart";
import "night.dart";
import "stage.dart";

/// The way of the one camera of the film.
final Knob<PathEdits> camera = around.pathKnob("camera", path(0));

/// The sun of the morning and what comes from the sky, over a sea that lies
/// level.
final Knob<Light> morning = around.lightKnob("morning", Daylight.code.light);

/// The moon behind the clouds and what comes from the sky at night.
final Knob<Light> night = around.lightKnob("night", nightLight);

/// How bright the little lamps on the panel burn.
final Knob<double> panelLamps = Knob.number(
  "panelLamps",
  1,
  label: "Lamps on the panel",
  min: 0,
  max: 3,
  step: .01,
  unit: " ×",
);

/// Where the plane that flies along is, from where the film has it.
final Knob<Spot> otherPlane = second.spotKnob("otherPlane", const Spot(0, 0));

/// How strong a light is, against how strong it was drawn for.
Widget _strength(KnobEdit<Light> light, Knob<Light> knob, String label) =>
    KnobControl(
      light.part(
        (it) => it.power / knob.fallback.power,
        (it, times) => it.copyWith(power: times * knob.fallback.power),
        label: label,
        kind: const NumberKind(min: 0, max: 3, step: .01, unit: " ×"),
      ),
    );

Widget _color(KnobEdit<Light> light, String label) => KnobControl(
  light.part(
    (it) => it.sunColor,
    (it, color) => it.copyWith(sunColor: color),
    label: label,
    kind: const ColorKind(),
  ),
  beside: true,
);

final _morning = StudioPanel(
  title: "Morning",
  knobs: [morning],
  builder: (context, edit) => Column(
    spacing: 8,
    children: [
      _strength(edit.of(morning), morning, "Sun and sky"),
      KnobControl(
        edit
            .of(morning)
            .part(
              (it) => it.sun * 100,
              (it, sun) => it.copyWith(sun: sun / 100),
              label: "From the sun",
              kind: const NumberKind(min: 0, max: 100, step: 1, unit: "%"),
            ),
      ),
      _color(edit.of(morning), "Sun"),
    ],
  ),
);

final _night = StudioPanel(
  title: "Night",
  knobs: [night, panelLamps],
  builder: (context, edit) => Column(
    spacing: 8,
    children: [
      _strength(edit.of(night), night, "Moon and sky"),
      KnobControl(edit.of(panelLamps)),
      _color(edit.of(night), "Moon"),
    ],
  ),
);

/// All that whoever directs this film changes in Studio.
final controls = <StudioControl>[camera, _morning, _night, otherPlane];
