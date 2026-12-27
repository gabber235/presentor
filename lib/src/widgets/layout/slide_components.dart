import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// The marker in front of a [Bullet].
sealed class BulletMarker {
  const BulletMarker();

  /// A filled circle of [size], moved down by [top], or centered on the
  /// first line when [top] is `null`.
  const factory BulletMarker.dot({double size, double? top}) = BulletDot;

  /// A [TileMark] picked from [seed], or from the bullet text when [seed]
  /// is `null`, in the bullet color when one is given. Its size follows the
  /// text: [scale] times the font size.
  const factory BulletMarker.shape({String? seed, double scale}) = BulletShape;

  /// An [icon] of [size].
  const factory BulletMarker.icon(IconData icon, {double size}) = BulletIcon;
}

/// A [BulletMarker] that draws a filled circle.
class BulletDot extends BulletMarker {
  /// Creates a dot of [size].
  const BulletDot({this.size = 10, this.top});

  /// The diameter of the dot.
  final double size;

  /// How far down the dot sits, or `null` to center it on the first line.
  final double? top;
}

/// A [BulletMarker] that draws a [TileMark].
class BulletShape extends BulletMarker {
  /// Creates a shape picked from [seed].
  const BulletShape({this.seed, this.scale = 0.42});

  /// The text the shape is picked from, or `null` to pick it from the bullet text.
  final String? seed;

  /// The size of the shape as a share of the font size.
  final double scale;
}

/// A [BulletMarker] that draws an icon.
class BulletIcon extends BulletMarker {
  /// Creates a marker that shows [icon].
  const BulletIcon(this.icon, {this.size = 28});

  /// The icon shown.
  final IconData icon;

  /// The size of the icon.
  final double size;
}

/// A row with a [leading] marker followed by [text] that wraps.
///
/// [style] defaults to [SlideTheme.body]. The marker sits centered on the
/// first line. A dot or icon is [color], or [SlideTheme.muted] by default; a
/// shape picks its own color unless [color] is set.
class Bullet extends StatelessWidget {
  /// Creates a bullet that shows [text].
  const Bullet(
    this.text, {
    this.leading = const BulletMarker.shape(),
    this.style,
    this.color,
    this.gap = 14,
    super.key,
  });

  /// The text of the bullet.
  final String text;

  /// The marker in front of the text.
  final BulletMarker leading;

  /// The style of the text, or [SlideTheme.body] without one.
  final TextStyle? style;

  /// The color of the marker, see [Bullet].
  final Color? color;

  /// The space between the marker and the text.
  final double gap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final style = tokens.body.merge(this.style);
    final fontSize = style.fontSize ?? 14;
    final line = fontSize * (style.height ?? 1.2);
    EdgeInsets onFirstLine(double size) =>
        EdgeInsets.only(top: math.max(0, (line - size) / 2));
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        switch (leading) {
          BulletDot(:final size, :final top) => Container(
            width: size,
            height: size,
            margin: top == null ? onFirstLine(size) : EdgeInsets.only(top: top),
            decoration: BoxDecoration(
              color: color ?? tokens.muted,
              shape: BoxShape.circle,
            ),
          ),
          BulletIcon(:final icon, :final size) => Padding(
            padding: onFirstLine(size),
            child: Icon(icon, size: size, color: color ?? tokens.muted),
          ),
          BulletShape(:final seed, :final scale) => Padding(
            padding: onFirstLine(fontSize * scale),
            child: TileMark(seed ?? text, size: fontSize * scale, color: color),
          ),
        },
        SizedBox(width: gap),
        Expanded(child: Text(text, style: style)),
      ],
    );
  }
}

/// The heading of a card or column: [text] in [SlideTheme.heading] after a
/// [TileMark] in [color], or in a color picked from the text.
class SlideHeading extends StatelessWidget {
  /// Creates a heading that shows [text].
  const SlideHeading(this.text, {this.color, this.style, super.key});

  /// The text of the heading.
  final String text;

  /// The color of the mark, or `null` to pick one from the text.
  final Color? color;

  /// Overrides parts of [SlideTheme.heading].
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final style = context.slide.heading.merge(this.style);
    final size = style.fontSize ?? 32;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TileMark(text, size: size * 0.7, color: color),
        SizedBox(width: size * 0.36),
        Flexible(child: Text(text, style: style)),
      ],
    );
  }
}

/// A box that groups content, decorated with [SlideTheme.card].
class SlideCard extends StatelessWidget {
  /// Creates a card around [child].
  const SlideCard({
    required this.child,
    this.padding,
    this.width,
    this.height,
    super.key,
  });

  /// What the card holds.
  final Widget child;

  /// Defaults to [SlideTheme.cardPadding].
  final EdgeInsets? padding;

  /// The width of the card, or `null` to fit its content.
  final double? width;

  /// The height of the card, or `null` to fit its content.
  final double? height;

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    return Container(
      width: width,
      height: height,
      decoration: tokens.card,
      padding: padding ?? tokens.cardPadding,
      child: child,
    );
  }
}

/// An [icon] of [size] centered in a circle twice that size.
///
/// The circle is a soft tint of [accent], or of [SlideTheme.accent] by
/// default, and the icon a shade of the same color that stays readable on
/// it. Set [background] and [foreground] to choose both directly.
class IconBadge extends StatelessWidget {
  /// Creates a badge that shows [icon].
  const IconBadge(
    this.icon, {
    this.size = 36,
    this.accent,
    this.background,
    this.foreground,
    super.key,
  });

  /// The icon in the badge.
  final IconData icon;

  /// The size of the icon; the circle is twice as wide.
  final double size;

  /// The color the badge is tinted with, or [SlideTheme.accent] without one.
  final Color? accent;

  /// The fill of the circle, in place of the tint of [accent].
  final Color? background;

  /// The color of the icon, in place of the shade of [accent].
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final accent = this.accent ?? tokens.accent;
    final background = this.background ?? tokens.tintOf(accent);
    return Container(
      width: size * 2,
      height: size * 2,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: background, shape: BoxShape.circle),
      child: Icon(
        icon,
        size: size,
        color: foreground ?? tokens.readable(accent, on: background),
      ),
    );
  }
}

/// A short [label] in a pill, such as a duration or a tag: a soft tint of
/// [color] with text in a readable shade of it.
///
/// [color] defaults to [SlideTheme.accent].
class SlideChip extends StatelessWidget {
  /// Creates a chip that shows [label].
  const SlideChip(this.label, {this.color, this.style, super.key});

  /// The text of the chip.
  final String label;

  /// The color the chip is tinted with, or [SlideTheme.accent] without one.
  final Color? color;

  /// Overrides parts of the chip text, which is [SlideTheme.small] in bold.
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final color = this.color ?? tokens.accent;
    final fill = tokens.tintOf(color);
    final text = tokens.small
        .copyWith(
          fontWeight: FontWeight.w600,
          fontVariations: const [FontVariation("wght", 600)],
          height: 1.2,
          color: tokens.readable(color, on: fill),
        )
        .merge(style);
    final size = text.fontSize ?? 14;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: size * 0.6,
        vertical: size * 0.2,
      ),
      decoration: ShapeDecoration(color: fill, shape: const StadiumBorder()),
      child: Text(label, style: text),
    );
  }
}

/// A solid rounded square of [color] with a short [label], such as the
/// number of a step. The label is white or ink, whichever reads better.
///
/// [size] defaults to 1.45 times the [SlideTheme.heading] size.
class StepBadge extends StatelessWidget {
  /// Creates a badge that shows [label] on [color].
  const StepBadge(this.label, {required this.color, this.size, super.key});

  /// The short text in the badge.
  final String label;

  /// The fill of the badge.
  final Color color;

  /// The size of the badge, see [StepBadge].
  final double? size;

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final size = this.size ?? (tokens.heading.fontSize ?? 32) * 1.45;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: Text(
        label,
        style: tokens.heading.copyWith(
          fontSize: size * 0.55,
          color: tokens.textOn(color),
        ),
      ),
    );
  }
}
