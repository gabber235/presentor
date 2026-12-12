import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/style.dart";
import "package:presentor_tour/boards.dart";

// The look the deck wears: its own, or the one picked in scene 5. The
// window changes from one to the other while it stays opaque, every colour
// mixed in Oklab, so a light card darkens through its own hues and never
// through a flat grey.

/// How far the deck wears the look picked in scene 5, from 0 (its own) to
/// 1 (the picked one).
final pickedLook = Signal.constant(0.0, debugLabel: "picked look");

/// The colours the window and the small talk inside it are drawn in.
@immutable
class WindowLook {
  const WindowLook({
    required this.surface,
    required this.edge,
    required this.sky,
    required this.night,
    required this.label,
  });

  /// The look of the theme around [context].
  factory WindowLook.of(BuildContext context) {
    final slide = context.slide;
    return WindowLook(
      surface: slide.surface,
      edge: slide.shape(0),
      sky: SkyLook.of(context),
      night: slide.surface.computeLuminance() < 0.3
          ? const Color(0xFF0B1230)
          : const Color(0xFF1B2350),
      label: slide.title.copyWith(fontSize: 120),
    );
  }

  /// [a] turned [t] of the way to [b], every colour mixed in Oklab.
  factory WindowLook.lerp(WindowLook a, WindowLook b, double t) {
    if (t <= 0) return a;
    if (t >= 1) return b;
    Color mix(Color x, Color y) => mixOklab(x, y, t);
    return WindowLook(
      surface: mix(a.surface, b.surface),
      edge: mix(a.edge, b.edge),
      sky: SkyLook(
        skyTop: mix(a.sky.skyTop, b.sky.skyTop),
        skyBottom: mix(a.sky.skyBottom, b.sky.skyBottom),
        shapes: [
          for (var i = 0; i < a.sky.shapes.length; i++)
            mix(a.sky.shapes[i], b.sky.shapes[i]),
        ],
        ink: mix(a.sky.ink, b.sky.ink),
        dark: t < 0.5 ? a.sky.dark : b.sky.dark,
      ),
      night: mix(a.night, b.night),
      label: a.label.copyWith(color: mix(a.label.color!, b.label.color!)),
    );
  }

  /// The card's fill.
  final Color surface;

  /// The card's edge.
  final Color edge;

  /// The sky, planet and stars of the small talk.
  final SkyLook sky;

  /// The night side of the planet and the night page's card.
  final Color night;

  /// The style of the label the agent finds in scene 6.
  final TextStyle label;

  @override
  bool operator ==(Object other) =>
      other is WindowLook &&
      other.surface == surface &&
      other.edge == edge &&
      other.sky == sky &&
      other.night == night &&
      other.label == label;

  @override
  int get hashCode => Object.hash(surface, edge, sky, night, label);
}

/// Puts the look the deck wears around [builder]: the deck's own theme, or
/// [pickedTheme] once [pickedLook] is more than half way, with the
/// [WindowLook] mixed between the two.
class DeckLook extends ConsumerWidget {
  const DeckLook({required this.builder, super.key});

  final Widget Function(BuildContext context, WindowLook look) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final amount = ref.watch(pickedLook);
    final own = Theme.of(context);
    if (amount <= 0) return builder(context, WindowLook.of(context));
    return Theme(
      data: pickedTheme(own.brightness),
      child: Builder(
        builder: (picked) {
          final look = WindowLook.lerp(
            WindowLook.of(context),
            WindowLook.of(picked),
            amount,
          );
          return amount < 0.5
              ? Theme(
                  data: own,
                  child: Builder(builder: (context) => builder(context, look)),
                )
              : builder(picked, look);
        },
      ),
    );
  }
}

/// [a] mixed [t] of the way to [b] in Oklab, with the alpha mixed straight.
Color mixOklab(Color a, Color b, double t) {
  final x = _Oklab.of(a);
  final y = _Oklab.of(b);
  return _Oklab(
    x.l + (y.l - x.l) * t,
    x.a + (y.a - x.a) * t,
    x.b + (y.b - x.b) * t,
  ).toColor(a.a + (b.a - a.a) * t);
}

/// A colour in Oklab: lightness and two opposing hue axes.
class _Oklab {
  const _Oklab(this.l, this.a, this.b);

  factory _Oklab.of(Color color) {
    final r = _linear(color.r);
    final g = _linear(color.g);
    final b = _linear(color.b);
    final l = _cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
    final m = _cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
    final s = _cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
    return _Oklab(
      0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
      1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
      0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
    );
  }

  final double l;
  final double a;
  final double b;

  Color toColor(double alpha) {
    final l1 = math.pow(l + 0.3963377774 * a + 0.2158037573 * b, 3).toDouble();
    final m1 = math.pow(l - 0.1055613458 * a - 0.0638541728 * b, 3).toDouble();
    final s1 = math.pow(l - 0.0894841775 * a - 1.2914855480 * b, 3).toDouble();
    return Color.from(
      alpha: alpha.clamp(0, 1),
      red: _gamma(4.0767416621 * l1 - 3.3077115913 * m1 + 0.2309699292 * s1),
      green: _gamma(-1.2684380046 * l1 + 2.6097574011 * m1 - 0.3413193965 * s1),
      blue: _gamma(-0.0041960863 * l1 - 0.7034186147 * m1 + 1.7076147010 * s1),
    );
  }

  static double _linear(double c) =>
      c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

  static double _gamma(double c) {
    final v = c <= 0.0031308
        ? 12.92 * c
        : 1.055 * math.pow(c, 1 / 2.4).toDouble() - 0.055;
    return v.clamp(0, 1);
  }

  static double _cbrt(double x) =>
      x < 0 ? -math.pow(-x, 1 / 3).toDouble() : math.pow(x, 1 / 3).toDouble();
}
