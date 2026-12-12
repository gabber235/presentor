import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_tour/scenes.dart";

/// A short tour of Presentor that plays by itself as a silent loop: the
/// brand mark comes apart, its pieces act out one small talk from a
/// sentence to the stage, and it ends on the one line setup.
final presentorTourDeck = Deck(
  title: "Presentor tour",
  group: "Examples",
  background: SlideBackground.sky,
  theme: tourTheme(Brightness.light),
  darkTheme: tourTheme(Brightness.dark),
  // Every scene is drawn in 1920 by 1080 units.
  designSize: const Size(1920, 1080),
  autoplay: const Autoplay(),
  plannedDuration: const Duration(seconds: 56),
  slides: const [
    MarkScene(),
    AskScene(),
    CodeScene(),
    MotionScene(),
    LooksScene(),
    ChecksScene(),
    PresentScene(),
    SetupScene(),
  ],
);

/// The deck's theme: the default sky colours, with a heading large enough
/// to read as the statement of each scene in a silent film.
ThemeData tourTheme(Brightness brightness) {
  final theme = buildTheme(brightness);
  final slide = theme.extension<SlideTheme>()!;
  return theme.copyWith(
    extensions: [
      for (final extension in theme.extensions.values)
        if (extension is! SlideTheme) extension,
      slide.copyWith(title: slide.title.copyWith(fontSize: 84)),
    ],
  );
}
