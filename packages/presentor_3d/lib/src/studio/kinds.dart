import "dart:math";

import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/src/light.dart";
import "package:presentor_3d/src/shot.dart";
import "package:presentor_3d/src/spot.dart";
import "package:presentor_3d/src/studio/number_words.dart";

/// The numbers of [saved] for [fields], each with its name on screen.
Map<String, double> _numbersIn(Object saved, Map<String, String> fields) {
  final numbers = {
    if (saved is Map)
      for (final name in fields.keys)
        if (saved[name] case final num number) name: number.toDouble(),
  };
  if (numbers.length == fields.length) return numbers;
  throw unreadNumbers([
    for (final MapEntry(key: name, value: field) in fields.entries)
      if (!numbers.containsKey(name)) field,
  ]);
}

String _short(double value) =>
    value.toStringAsFixed(1).replaceFirst(RegExp(r"\.0$"), "");

extension<T extends Object> on KnobEdit<T> {
  /// A line for one number of the value.
  Widget line(
    String label,
    double Function(T value) read,
    T Function(T value, double number) write,
    KnobKind<double> kind,
  ) => KnobControl(part(read, write, label: label, kind: kind), beside: true);
}

const _degrees = NumberKind(min: -180, max: 180, step: 1, unit: "°");
const _allAround = NumberKind(step: 1, unit: "°");
const _tilt = NumberKind(min: 0, max: 90, step: 1, unit: "°");
const _share = NumberKind(min: 0, max: 1, step: .01);

/// Degrees around the page, with a slider unless [now] is past its ends.
NumberKind _around(double now) => now.abs() <= 180 ? _degrees : _allAround;

/// Where a solid stands, as a knob holds it.
class SpotKind extends KnobKind<Spot> {
  /// Creates the kind.
  const SpotKind();

  static const _fields = {
    "x": "X",
    "y": "Y",
    "z": "Height",
    "turn": "Turn",
    "tilt": "Tilt",
    "roll": "Roll",
    "scale": "Size",
    "depth": "Depth",
  };

  @override
  Spot load(Object saved) {
    final numbers = _numbersIn(saved, _fields);
    return Spot(
      numbers["x"]!,
      numbers["y"]!,
      z: numbers["z"]!,
      turn: numbers["turn"]!,
      tilt: numbers["tilt"]!,
      roll: numbers["roll"]!,
      scale: numbers["scale"]!,
      depth: numbers["depth"]!,
    );
  }

  @override
  Object save(Spot value) => {
    "x": value.x,
    "y": value.y,
    "z": value.z,
    "turn": value.turn,
    "tilt": value.tilt,
    "roll": value.roll,
    "scale": value.scale,
    "depth": value.depth,
  };

  @override
  String show(Spot value) =>
      "${_short(value.x)}, ${_short(value.y)}, ${_short(value.z)} high, "
      "turned ${_short(value.turn)}°";

  @override
  Widget control(BuildContext context, KnobEdit<Spot> edit) {
    KnobNumber number(
      String lead,
      double Function(Spot spot) read,
      Spot Function(Spot spot, double to) write, {
      String? label,
      double step = 1,
      double? min,
    }) => KnobNumber(
      edit.part(read, write, label: label ?? lead),
      lead: lead,
      min: min,
      step: step,
    );
    Widget pair(Widget a, Widget b) => Row(
      spacing: 6,
      children: [
        Expanded(child: a),
        Expanded(child: b),
      ],
    );
    return Column(
      spacing: 6,
      children: [
        pair(
          number("X", (it) => it.x, (it, x) => it.copyWith(x: x)),
          number("Y", (it) => it.y, (it, y) => it.copyWith(y: y)),
        ),
        pair(
          number(
            "Z",
            (it) => it.z,
            (it, z) => it.copyWith(z: z),
            label: "Height",
          ),
          number(
            "×",
            (it) => it.scale,
            (it, scale) => it.copyWith(scale: scale),
            label: "Size",
            step: .01,
            min: .01,
          ),
        ),
        edit.line(
          "Turn",
          (it) => it.turn,
          (it, turn) => it.copyWith(turn: turn),
          _around(edit.value.turn),
        ),
        edit.line(
          "Tilt",
          (it) => it.tilt,
          (it, tilt) => it.copyWith(tilt: tilt),
          _around(edit.value.tilt),
        ),
        edit.line(
          "Roll",
          (it) => it.roll,
          (it, roll) => it.copyWith(roll: roll),
          _around(edit.value.roll),
        ),
        edit.line(
          "Depth",
          (it) => it.depth,
          (it, depth) => it.copyWith(depth: depth),
          edit.value.depth <= 1 ? _share : const NumberKind(min: 0),
        ),
      ],
    );
  }
}

/// The light in a space, as a knob holds it: its numbers, and the colours that
/// are not those of the light in the code. A colour is saved in 255 steps,
/// which the light of a sky does not fit in, so one that nobody changed stays
/// with the code.
class LightKind extends KnobKind<Light> {
  /// Creates the kind of lights like [code].
  const LightKind(this.code);

  /// The light in the code.
  final Light code;

  static const _color = ColorKind();

  static const _colors = <String, Color Function(Light light)>{
    "color": _sunColor,
    "zenith": _zenith,
    "horizon": _horizon,
    "ground": _ground,
  };

  static Color _sunColor(Light light) => light.sunColor;
  static Color _zenith(Light light) => light.sky.zenith;
  static Color _horizon(Light light) => light.sky.horizon;
  static Color _ground(Light light) => light.sky.ground;

  @override
  Light load(Object saved) {
    final numbers = _numbersIn(saved, const {
      "turn": "Turn",
      "tilt": "Tilt",
      "sun": "Sun",
      "soft": "Soft edges",
      "power": "Strength",
      "film": "Film",
      "flat": "Drawing",
    });
    Color color(String name) {
      final own = _colors[name]!(code);
      final Object? kept = (saved as Map)[name];
      return kept == null || kept == _color.save(own) ? own : _color.load(kept);
    }

    return Light(
      power: max(0, numbers["power"]!),
      sky: Sky(
        zenith: color("zenith"),
        horizon: color("horizon"),
        ground: color("ground"),
      ),
      turn: numbers["turn"]!,
      tilt: numbers["tilt"]!,
      sun: numbers["sun"]!.clamp(0, 1),
      soft: max(0, numbers["soft"]!),
      film: numbers["film"]!.clamp(0, 1),
      flat: numbers["flat"]!.clamp(0, 1),
      sunColor: color("color"),
    );
  }

  @override
  Object save(Light value) => {
    "turn": value.turn,
    "tilt": value.tilt,
    "sun": value.sun,
    "soft": value.soft,
    "film": value.film,
    "flat": value.flat,
    "power": value.power,
    for (final MapEntry(key: name, value: of) in _colors.entries)
      if (of(value) != of(code)) name: _color.save(of(value)),
  };

  @override
  String show(Light value) => value.isFlat
      ? "The light of a drawing"
      : "Sun at ${_short(value.turn)}°, ${_short(value.tilt)}° down";

  @override
  Widget control(BuildContext context, KnobEdit<Light> edit) => Column(
    spacing: 6,
    children: [
      edit.line(
        "Turn",
        (it) => it.turn,
        (it, turn) => it.copyWith(turn: turn),
        _around(edit.value.turn),
      ),
      edit.line(
        "Tilt",
        (it) => it.tilt,
        (it, tilt) => it.copyWith(tilt: tilt),
        _tilt,
      ),
      edit.line(
        "Sun",
        (it) => it.sun,
        (it, sun) => it.copyWith(sun: sun),
        _share,
      ),
      edit.line(
        "Strength",
        (it) => it.power,
        (it, power) => it.copyWith(power: power),
        const NumberKind(min: 0, max: 4, step: .01),
      ),
      edit.line(
        "Soft edges",
        (it) => it.soft,
        (it, soft) => it.copyWith(soft: soft),
        const NumberKind(min: 0, max: 20, step: .1, unit: "°"),
      ),
      edit.line(
        "Film",
        (it) => it.film,
        (it, film) => it.copyWith(film: film),
        _share,
      ),
      edit.line(
        "Drawing",
        (it) => it.flat,
        (it, flat) => it.copyWith(flat: flat),
        _share,
      ),
      for (final (label, read, write)
          in <(String, Color Function(Light), Light Function(Light, Color))>[
            (
              "Color",
              (it) => it.sunColor,
              (it, color) => it.copyWith(sunColor: color),
            ),
            (
              "Sky above",
              (it) => it.sky.zenith,
              (it, color) => it.copyWith(sky: it.sky.copyWith(zenith: color)),
            ),
            (
              "Horizon",
              (it) => it.sky.horizon,
              (it, color) => it.copyWith(sky: it.sky.copyWith(horizon: color)),
            ),
            (
              "From below",
              (it) => it.sky.ground,
              (it, color) => it.copyWith(sky: it.sky.copyWith(ground: color)),
            ),
          ])
        KnobControl(
          edit.part(read, write, label: label, kind: _color),
          beside: true,
        ),
    ],
  );
}

/// What the camera shows, as a knob holds it: the numbers of the shot in the
/// code. What the shot is of stays with the code.
class ShotKind extends KnobKind<Shot> {
  /// Creates the kind of shots like [code].
  const ShotKind(this.code);

  /// The shot in the code.
  final Shot code;

  @override
  Shot load(Object saved) => code.having(
    _numbersIn(saved, {
      for (final name in code.numbers.keys) name: _labelOf(name),
    }),
  );

  @override
  Object save(Shot value) => value.numbers;

  @override
  String show(Shot value) => [
    for (final MapEntry(key: name, value: number) in value.numbers.entries)
      "${_labelOf(name)} ${number.inFull}${_kindOf(name, number).unit ?? ""}",
  ].join(", ");

  static NumberKind _kindOf(String name, double now) => switch (name) {
    "turn" => _around(now),
    "tilt" => _tilt,
    "fill" => const NumberKind(min: .05, max: 2, step: .01),
    "lens" => const NumberKind(min: 5, max: 90, step: 1, unit: "°"),
    "width" || "height" => const NumberKind(min: 1, step: 1),
    _ => const NumberKind(step: 1),
  };

  static String _labelOf(String name) =>
      name[0].toUpperCase() + name.substring(1);

  @override
  Widget control(BuildContext context, KnobEdit<Shot> edit) => Column(
    spacing: 6,
    children: [
      for (final MapEntry(key: name, value: now) in edit.value.numbers.entries)
        edit.line(
          _labelOf(name),
          (it) => it.numbers[name]!,
          (it, to) => it.having({...it.numbers, name: to}),
          _kindOf(name, now),
        ),
    ],
  );
}
