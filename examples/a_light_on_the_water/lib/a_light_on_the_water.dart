import "package:presentor/presentor.dart";

import "src/film.dart";
import "src/stage.dart";

/// One night in December 1978: a crop duster short of fuel, and a light on
/// the Pacific that may be a ship.
final aLightOnTheWaterDeck = Deck(
  title: "A Light on the Water",
  group: "Examples",
  credit: false,
  slides: [for (final name in chapters.keys) Chapter(name)],
);
