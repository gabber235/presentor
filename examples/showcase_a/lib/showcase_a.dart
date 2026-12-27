import "package:flutter/widgets.dart";
import "package:presentor/motion.dart";
import "package:presentor/presentor.dart";

/// The moving tiles edition.
final orbitDeck = Deck(
  title: "Presentor",
  slides: [
    for (final slide in Motion.orbit.slides(story))
      slide.withId("orbit ${slide.id}"),
  ],
);

/// The unaltered inputs shared by both talks.
const story = [
  Opening("road", "Can a slide start a traffic jam?"),
  Points("tap", "In Presentor’s traffic simulation", [
    "Pick a car.",
    "Tap the brakes.",
    "Watch the car behind it.",
  ]),
  Counts("queue", "Cars stopped at the same time", {
    "18 s": 4,
    "22 s": 6,
    "26 s": 7,
    "30 s": 9,
  }),
  Total("all", 22, "Every car stopped at least once."),
  Change(
    "result",
    "One tap on the brakes",
    before: "At the start",
    after: "30 seconds later",
    first: AssetImage("assets/before.png", package: "showcase_a"),
    last: AssetImage("assets/after.png", package: "showcase_a"),
  ),
];
