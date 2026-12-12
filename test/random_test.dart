import "dart:math";

import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

List<int> _draw() => [for (var i = 0; i < 5; i++) random.nextInt(1000)];

void main() {
  test("withRandom makes every random choice repeatable", () {
    final first = withRandom(Random(7), _draw);
    final second = withRandom(Random(7), _draw);

    expect(
      second,
      first,
      reason: "The same seed should give a slide the same random choices",
    );
    expect(
      withRandom(Random(8), _draw),
      isNot(first),
      reason: "Another seed should give other choices",
    );
  });
}
