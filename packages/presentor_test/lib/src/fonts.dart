import "dart:convert";

import "package:flutter/painting.dart";
import "package:flutter/services.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/src/font_letters.dart";

/// The font families the slide theme asks for, as [SlideTheme] names them.
const _themeFamilies = [
  ibmPlexSansFamily,
  jetBrainsMonoFamily,
  lilexFamily,
  atkinsonMonoFamily,
];

/// The prefix Flutter gives the fonts of the presentor package when another
/// package bundles them.
const _presentorPrefix = "packages/presentor/";

/// Loads every font the app bundles, including Material icons and the fonts
/// of its packages, so text and icons in tests and goldens look real instead
/// of drawn with the test font.
///
/// Every family is loaded under its name in the font manifest, and every
/// font presentor bundles is also reachable under the name the slide theme
/// uses, such as [ibmPlexSansFamily]. That matters in presentor's own
/// tests, where its fonts are listed without the `packages/presentor/`
/// prefix the theme asks for.
///
/// In a talk's own tests, give its [package] name so its local fonts also
/// resolve under the names Flutter gives them in the launcher.
///
/// It also reads which letters every font has, so a check can say which
/// letters of a text none of its fonts has ([LettersWithoutFont]).
Future<void> loadAppFonts({String? package}) async {
  final manifest = await rootBundle.loadString("FontManifest.json");
  final families = <String, List<String>>{
    for (final family in json.decode(manifest) as List<Object?>)
      if (family case {"family": final String name, "fonts": final List fonts})
        name: [
          for (final font in fonts)
            if (font case {"asset": final String asset}) asset,
        ],
  };
  for (final themeFamily in _themeFamilies) {
    if (families.containsKey(themeFamily)) continue;
    final bare = families[themeFamily.substring(_presentorPrefix.length)];
    if (bare != null) families[themeFamily] = bare;
  }
  if (package != null) {
    families.addAll({
      for (final MapEntry(key: name, value: assets) in families.entries)
        if (!name.startsWith("packages/") &&
            !families.containsKey("packages/$package/$name") &&
            assets.any((path) => !path.startsWith("packages/")))
          "packages/$package/$name": assets,
    });
  }
  for (final MapEntry(key: name, value: assets) in families.entries) {
    final loader = FontLoader(name);
    final fonts = [for (final asset in assets) await rootBundle.load(asset)];
    for (final font in fonts) {
      loader.addFont(Future.value(font));
    }
    await loader.load();
    final letters = [for (final font in fonts) FontLetters.of(font)];
    _lettersOf[name] = letters.contains(null)
        ? null
        : letters.nonNulls.toList();
  }
}

/// The letters of every font of each family [loadAppFonts] loaded, by the
/// name a style asks for the family with, or `null` for a family with a
/// font that could not be read.
final _lettersOf = <String, List<FontLetters>?>{};

/// Whether a letter alone, set in the fonts of a text, is drawn as the
/// empty box of a letter no font has, by those fonts and the letter.
final _boxed = <(String, int), bool>{};

/// What is written with signs that are no letters of a script, each from
/// its first to its last: spaces and marks that steer a text, the signs,
/// arrows, shapes and pictures of Unicode, accents that join the letter
/// before them, the letters icon fonts use, and emoji. A text may use them
/// in a font of the computer, so nothing is said about them.
const _signs = [
  (0x0000, 0x00A0),
  (0x00AD, 0x00AD),
  (0x0300, 0x036F),
  (0x1680, 0x1680),
  (0x1AB0, 0x1AFF),
  (0x1DC0, 0x1DFF),
  (0x2000, 0x2BFF),
  (0x3000, 0x3000),
  (0xE000, 0xF8FF),
  (0xFE00, 0xFE0F),
  (0xFE20, 0xFE2F),
  (0xFEFF, 0xFEFF),
  (0xFFF0, 0xFFFF),
  (0x1D000, 0x1D7FF),
  (0x1F000, 0x1FBFF),
  (0xE0000, 0x10FFFF),
];

/// The letters of a text that its fonts lack.
extension LettersWithoutFont on InlineSpan {
  /// The letters of this text that none of the fonts it is set in has, each
  /// once, in the order they come. [around] is the style of the text
  /// around it.
  ///
  /// Such a letter is an empty box in every picture, film and handout a
  /// test or the `deck` command makes, where only the fonts of the app
  /// are there. The running app may show it in a font of the computer, and
  /// on the web in one it fetches, which no talk can count on.
  ///
  /// It judges only letters of a script, set in a font [loadAppFonts]
  /// loaded, and looks at every font the style names, its
  /// [TextStyle.fontFamilyFallback] too. Emoji, signs such as arrows, the
  /// letters of icon fonts and spaces are left out, and so is text in a
  /// font of the computer.
  List<String> lettersWithoutFont([TextStyle? around]) {
    final letters = <String>{};
    void look(InlineSpan span, TextStyle? around) {
      if (span is! TextSpan) return;
      final style = around?.merge(span.style) ?? span.style;
      if (span.text case final text?) letters.addAll(style.without(text));
      for (final child in span.children ?? const <InlineSpan>[]) {
        look(child, style);
      }
    }

    look(this, around);
    return letters.toList();
  }
}

extension on TextStyle? {
  /// The letters of [text] that no font of this style has.
  Iterable<String> without(String text) sync* {
    final families = [?this?.fontFamily, ...?this?.fontFamilyFallback];
    if (families.isEmpty || !_lettersOf.containsKey(families.first)) return;
    final fonts = <FontLetters>[];
    for (final family in families.where(_lettersOf.containsKey)) {
      final letters = _lettersOf[family];
      if (letters == null) return;
      fonts.addAll(letters);
    }
    final named = families.join(", ");
    for (final rune in text.runes) {
      if (_signs.any((sign) => rune >= sign.$1 && rune <= sign.$2)) continue;
      if (fonts.any((font) => font.has(rune))) continue;
      final boxed = _boxed[(named, rune)] ??= () {
        double widthOf(int letter) {
          final painter = TextPainter(
            text: TextSpan(
              text: String.fromCharCode(letter),
              style: TextStyle(
                fontFamily: families.first,
                fontFamilyFallback: families.sublist(1),
                fontSize: 40,
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          final width = painter.width;
          painter.dispose();
          return width;
        }

        return widthOf(rune) == widthOf(0x10FFFF);
      }();
      if (boxed) yield String.fromCharCode(rune);
    }
  }
}
