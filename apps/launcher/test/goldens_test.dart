@Tags(["golden"])
library;

import "package:flutter_test/flutter_test.dart";
import "package:launcher/talks.g.dart";
import "package:presentor_test/presentor_test.dart";

void main() {
  for (final MapEntry(key: id, value: deck) in talks.entries) {
    deck.testGoldens(directory: "goldens/$id", stages: true);
  }
}
