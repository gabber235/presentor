@Tags(["golden"])
library;

import "package:flutter_test/flutter_test.dart";
import "package:presentor_test/presentor_test.dart";
import "package:presentor_tour/presentor_tour.dart";

void main() {
  // Every step light, and every slide's last step dark.
  presentorTourDeck.testGoldens(directory: "goldens", stages: true);
}
