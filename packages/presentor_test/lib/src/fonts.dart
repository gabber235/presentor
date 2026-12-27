import "dart:convert";

import "package:flutter/services.dart";
import "package:presentor/presentor.dart";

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
    for (final asset in assets) {
      loader.addFont(rootBundle.load(asset));
    }
    await loader.load();
  }
}
