import "dart:ui" show lerpDouble;

import "package:flutter/foundation.dart" show immutable;
import "package:flutter/painting.dart";

/// How one letter of a [LetterText] is drawn at one moment, relative to how
/// it stands in its text at rest.
///
/// The text is laid out once, and at rest every letter is drawn exactly
/// where that layout puts it, so a text at rest looks the same as a plain
/// [Text]. A look changes how the letter is drawn there; only [advance]
/// changes where the letters after it stand. Lengths are in em, the font
/// size of the text, so an effect looks the same at any size.
///
/// Looks compose with [then]. Every part but [tint] and the glyph composes
/// the same in either order: offsets, rotations, weights, advances and
/// blurs add, scales and opacities multiply, and marks and glows are all
/// drawn. [tint] and the glyph are layered: the later look is painted over
/// the earlier one.
@immutable
class LetterLook {
  /// Creates a look; every part defaults to how the letter stands at rest.
  const LetterLook({
    this.offset = Offset.zero,
    this.scale = 1,
    this.rotation = 0,
    this.opacity = 1,
    this.tint = const Color(0x00000000),
    this.weight = 0,
    this.width = 0,
    this.glyph,
    this.glyphFrom,
    this.glyphChange = 1,
    this.roll = 0,
    this.marks = const [],
    this.advance = 0,
    this.blur = 0,
    this.glows = const [],
  });

  /// The look of a letter at rest: as the text lays it out.
  static const rest = LetterLook();

  /// How far the letter is moved from its place, in em.
  final Offset offset;

  /// How much larger the letter is drawn, around its centre. It claims no
  /// room: the letters around it stay where they are (see [advance]).
  final double scale;

  /// How far the letter is turned around its centre, in radians.
  final double rotation;

  /// How opaque the letter is, from 0 to 1.
  final double opacity;

  /// A colour painted over the letter's own colour, as far as its alpha
  /// says: transparent leaves the colour alone, opaque replaces it.
  final Color tint;

  /// How much heavier the letter is drawn, in font weight units (`300`
  /// turns a regular letter bold). It claims no room.
  final double weight;

  /// How much wider the letter is drawn, in units of the font's width axis
  /// (`wdth`, where 100 is the font's normal width): `-15` draws a letter of
  /// IBM Plex Sans condensed. A font without that axis draws the letter as
  /// it is. Like [weight], it claims no room; an effect that should move the
  /// neighbours claims it with [advance].
  final double width;

  /// A character drawn in place of the letter, centred on its place, or
  /// `null` for the letter itself. The letter's own character draws the
  /// letter itself, over any glyph an earlier look gave it.
  ///
  /// The letter's room follows the width of the glyph it shows, so in a
  /// font that is not monospaced a wide glyph moves its neighbours aside
  /// and a narrow one lets them close in, and glyphs never overlap. In a
  /// monospaced font every glyph is as wide as the letter and nothing
  /// moves.
  final String? glyph;

  /// The character [glyph] is changing from, or `null` for the letter
  /// itself. When a look names a [glyph] but not where it changes from,
  /// it changes from the glyph the look beneath it shows.
  final String? glyphFrom;

  /// How far the change from [glyphFrom] to [glyph] has come, from 0 to 1:
  /// the room goes from the width of the one to the width of the other as
  /// far, and a [roll] rolls as far.
  final double glyphChange;

  /// How far the change of glyph rolls, in letter heights: at 0 the glyph
  /// takes the old one's place at once; at 1 the old glyph rolls up out of
  /// the letter's slot as the new one rolls in from below, as the digits of
  /// a counter do. The slot clips both; a negative roll rolls down.
  final double roll;

  /// Lines and fills drawn with the letter: highlights, underlines and
  /// strikes.
  final List<LetterMark> marks;

  /// How much more room the letter takes on its line, in em. The letter is
  /// drawn in the middle of its wider room, the letters after it on its
  /// line move aside by as much, and the line keeps its alignment: a
  /// centred line grows on both sides. A word that grows claims its room
  /// this way.
  final double advance;

  /// How blurred the letter is drawn: the blur's sigma, in em.
  final double blur;

  /// Glows drawn behind the letter: the letter again, blurred, in the
  /// glow's colour.
  final List<LetterGlow> glows;

  /// Whether the letter is drawn somewhere else than its place or at
  /// another size or angle.
  bool get moves => offset != Offset.zero || scale != 1 || rotation != 0;

  /// How much more room, in pixels, [letter] takes on its line in this
  /// look than on its own: the [advance] it claims, in em of [em], and the
  /// width of the glyph it shows, on its way from [glyphFrom], beyond the
  /// letter's own. [widthOf] measures a glyph on its own.
  double roomOf(
    String letter, {
    required double em,
    required double Function(String glyph) widthOf,
  }) {
    final claimed = advance * em;
    final shown = glyph ?? letter;
    final from = glyphFrom ?? letter;
    if (shown == letter && from == letter) return claimed;
    final width = from == shown
        ? widthOf(shown)
        : lerpDouble(
            widthOf(from),
            widthOf(shown),
            glyphChange.clamp(0.0, 1.0),
          )!;
    return claimed + width - widthOf(letter);
  }

  /// This look with [next] composed on top of it.
  LetterLook then(LetterLook next) {
    if (identical(next, rest)) return this;
    if (identical(this, rest)) return next;
    final changes = next.glyph != null;
    return LetterLook(
      offset: offset + next.offset,
      scale: scale * next.scale,
      rotation: rotation + next.rotation,
      opacity: opacity * next.opacity,
      tint: next.tint.a == 0 ? tint : Color.alphaBlend(next.tint, tint),
      weight: weight + next.weight,
      width: width + next.width,
      glyph: changes ? next.glyph : glyph,
      glyphFrom: changes ? next.glyphFrom ?? glyph : glyphFrom,
      glyphChange: changes ? next.glyphChange : glyphChange,
      roll: changes ? next.roll : roll,
      marks: _both(marks, next.marks),
      advance: advance + next.advance,
      blur: blur + next.blur,
      glows: _both(glows, next.glows),
    );
  }

  /// This look as far as [amount] from rest: 0 is [rest], 1 is this look.
  LetterLook mix(double amount) {
    if (amount >= 1) return this;
    if (amount <= 0) return rest;
    final changes = amount >= 0.5;
    return LetterLook(
      offset: offset * amount,
      scale: lerpDouble(1, scale, amount)!,
      rotation: rotation * amount,
      opacity: lerpDouble(1, opacity, amount)!,
      tint: tint.withValues(alpha: tint.a * amount),
      weight: weight * amount,
      width: width * amount,
      glyph: changes ? glyph : null,
      glyphFrom: changes ? glyphFrom : null,
      glyphChange: changes ? glyphChange : 1,
      roll: changes ? roll : 0,
      marks: [for (final mark in marks) mark.mix(amount)],
      advance: advance * amount,
      blur: blur * amount,
      glows: [for (final glow in glows) glow.mix(amount)],
    );
  }

  static List<T> _both<T>(List<T> first, List<T> second) => second.isEmpty
      ? first
      : first.isEmpty
      ? second
      : [...first, ...second];

  @override
  String toString() =>
      "LetterLook(offset: $offset, scale: $scale, rotation: $rotation, "
      "opacity: $opacity, tint: $tint, weight: $weight, width: $width, "
      "glyph: $glyph, "
      "glyphFrom: $glyphFrom, glyphChange: $glyphChange, roll: $roll, "
      "marks: $marks, advance: $advance, blur: $blur, glows: $glows)";
}

/// What a [LetterMark] draws.
enum LetterMarkKind {
  /// A fill behind the letter, as a marker pen does.
  highlight,

  /// A line under the letter.
  underline,

  /// A line through the middle of the letter.
  strike,
}

/// A fill or a line drawn with a letter, over the part of the letter's
/// room from [from] to [to] (0 is its left edge, 1 its right edge).
///
/// Marks of neighbouring letters that touch are drawn as one shape, so a
/// mark that sweeps over a word letter by letter draws one line. A letter
/// that is not typed draws no marks.
@immutable
class LetterMark {
  /// Creates a mark of [kind] over the part of the letter's room from [from] to [to].
  const LetterMark(
    this.kind, {
    this.from = 0,
    this.to = 1,
    this.color,
    this.style = TextDecorationStyle.solid,
  });

  /// What the mark draws.
  final LetterMarkKind kind;

  /// Where the mark starts in the letter's room, from 0 at its left edge.
  final double from;

  /// Where the mark ends in the letter's room, up to 1 at its right edge.
  final double to;

  /// The colour of the mark, or `null` for the colour of the text.
  final Color? color;

  /// How a line is drawn: solid, double, dotted, dashed or wavy, as a
  /// text decoration is. Dashes, dots and waves start at the left edge of
  /// the line a mark joins into, so they stand still while it grows.
  /// A highlight ignores it.
  final TextDecorationStyle style;

  /// This mark as far as [amount] drawn, from its left edge.
  LetterMark mix(double amount) => LetterMark(
    kind,
    from: from,
    to: lerpDouble(from, to, amount)!,
    color: color,
    style: style,
  );

  @override
  String toString() =>
      "LetterMark(${kind.name}, $from..$to, $color, ${style.name})";
}

/// A glow behind a letter: the letter drawn again in [color], blurred by
/// [radius] em, behind itself.
@immutable
class LetterGlow {
  /// Creates a glow in [color] blurred by [radius] em.
  const LetterGlow(this.color, {this.radius = 0.3});

  /// The colour of the glow.
  final Color color;

  /// The sigma of the glow's blur, in em.
  final double radius;

  /// This glow as far as [amount] lit.
  LetterGlow mix(double amount) =>
      LetterGlow(color.withValues(alpha: color.a * amount), radius: radius);

  @override
  String toString() => "LetterGlow($color, $radius)";
}
