@Tags(["golden", "space"])
library;

import "package:flutter_test/flutter_test.dart";
import "package:presentor_test/presentor_test.dart";

import "support/talk_lists.dart";

void main() {
  for (final MapEntry(key: id, value: deck) in talksWithSpace.entries) {
    deck.testGoldens(directory: "goldens/$id", stages: true, apart: true);
  }
}
