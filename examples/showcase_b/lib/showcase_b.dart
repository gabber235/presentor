import "package:presentor/motion.dart";
import "package:presentor/presentor.dart";
import "package:showcase_a/showcase_a.dart";

/// The folding edition.
final pressDeck = Deck(
  title: "Presentor",
  slides: [
    for (final slide in Motion.press.slides(story))
      slide.withId("press ${slide.id}"),
  ],
);
