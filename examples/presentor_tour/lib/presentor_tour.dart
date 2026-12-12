import "dart:ui";

import "package:presentor/presentor.dart";
import "package:presentor_tour/scenes.dart";

/// A short tour of Presentor that plays by itself as a silent loop: the
/// brand mark comes apart, its pieces act out one small talk from a
/// sentence to the stage, and it ends on the one line setup.
const presentorTourDeck = Deck(
  title: "Presentor tour",
  group: "Examples",
  background: SlideBackground.sky,
  // Every scene is drawn in 1920 by 1080 units.
  designSize: Size(1920, 1080),
  autoplay: Autoplay(),
  plannedDuration: Duration(seconds: 100),
  slides: [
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
