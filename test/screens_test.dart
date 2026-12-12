import "dart:ui";

import "package:flutter_test/flutter_test.dart";
import "package:presentor/src/presentation/screens.dart";

const _laptop = Screen(
  id: 1,
  name: "Built-in Retina Display",
  frame: Rect.fromLTWH(0, 0, 1512, 982),
  pixelSize: Size(3024, 1964),
  physicalSize: Size(301, 196),
);

const _projector = Screen(
  id: 2,
  name: "Projector",
  frame: Rect.fromLTWH(1512, 0, 1920, 1080),
  pixelSize: Size(1920, 1080),
  physicalSize: Size(2210, 1240),
);

const _tablet = Screen(
  id: 3,
  name: "Sidecar Display (AirPlay)",
  frame: Rect.fromLTWH(-1366, 0, 1366, 1024),
  pixelSize: Size(2732, 2048),
  physicalSize: Size(262, 197),
);

void main() {
  group("ScreenAssignment", () {
    test("the physically bigger screen gets the slides", () {
      expect(
        [_laptop, _projector].assign(),
        equals((slides: _projector, presenter: _laptop)),
        reason:
            "A projector has fewer pixels than a Retina laptop but is far "
            "bigger, so it should show the slides",
      );
    });

    test("a picked screen gets the slides", () {
      expect(
        [_laptop, _projector].assign(slides: _laptop.id),
        equals((slides: _laptop, presenter: _projector)),
      );
    });

    test("the picked screen holds while other screens come and go", () {
      expect(
        [_laptop, _tablet, _projector].assign(slides: _tablet.id),
        equals((slides: _tablet, presenter: _projector)),
        reason:
            "Plugging in a projector after picking the tablet should keep "
            "the slides on the tablet, and give the presenter view the "
            "biggest of the rest",
      );
    });

    test("a picked screen that is gone gives the slides the biggest", () {
      expect(
        [_laptop, _projector].assign(slides: _tablet.id),
        equals((slides: _projector, presenter: _laptop)),
      );
    });

    test("screens without a physical size compare by pixels", () {
      const unknownLaptop = Screen(
        id: 1,
        name: "Laptop",
        frame: Rect.fromLTWH(0, 0, 1512, 982),
        pixelSize: Size(3024, 1964),
        physicalSize: Size.zero,
      );
      const unknownProjector = Screen(
        id: 2,
        name: "Projector",
        frame: Rect.fromLTWH(1512, 0, 1920, 1080),
        pixelSize: Size(1920, 1080),
        physicalSize: Size.zero,
      );

      expect(
        [unknownProjector, unknownLaptop].assign().slides,
        equals(unknownLaptop),
        reason:
            "Without millimetres, the screen with more pixels is the best "
            "guess; X swaps it when wrong",
      );
    });

    test("one screen shows only the slides", () {
      expect(
        [_laptop].assign(slides: _projector.id),
        equals((slides: _laptop, presenter: null)),
      );
    });
  });
}
