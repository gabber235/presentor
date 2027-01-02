import "package:presentor_timing/presentor_timing.dart";

/// A setting to play with for one run, without writing it: the value of a
/// setting the talk defines (`gap=4`), or the time of a stage, a beat or a mark
/// by its key (`TcpSlide/drops:hold=6s`). With several values, each gives its
/// own pictures.
class TriedSetting {
  const TriedSetting._(this.text, this.cell, this.values, this._written);

  /// Reads `name=value`, or `key:setting=value`, with more values after a
  /// comma.
  ///
  /// Throws a [FormatException] for anything else.
  factory TriedSetting.parse(String text) {
    final split = text.indexOf("=");
    if (split < 1) {
      throw FormatException(
        "--try takes name=value, or key:setting=value, not $text",
      );
    }
    final name = text.substring(0, split);
    final cell = _cellOf(name);
    final written = text.substring(split + 1).split(",");
    return TriedSetting._(text, cell, [
      for (final value in written)
        if (cell.setting == StudioSetting.knob)
          _plain(value)
        else
          cell.setting.value.parse(value),
    ], written);
  }

  static StudioCell _cellOf(String name) {
    final split = name.lastIndexOf(":");
    if (split < 1) return StudioSetting.knob.on(name);
    final setting = StudioSetting.named(name.substring(split + 1));
    if (setting == null) {
      throw FormatException(
        'No setting is called "${name.substring(split + 1)}"; a key takes '
        "${[for (final setting in StudioSetting.values)
          if (setting != StudioSetting.knob) setting.name].join(", ")}",
      );
    }
    return setting.on(name.substring(0, split));
  }

  static Object _plain(String text) => switch (text) {
    "true" => true,
    "false" => false,
    _ => num.tryParse(text) ?? text,
  };

  /// What was written.
  final String text;

  /// The setting.
  final StudioCell cell;

  /// Every value to play with.
  final List<Object> values;

  final List<String> _written;

  /// Whether there is more than one value to compare.
  bool get varies => values.length > 1;

  /// How a picture with the value at [index] is called, such as `gap=4`.
  String labelAt(int index) =>
      "${text.substring(0, text.indexOf("="))}=${_written[index]}";
}
