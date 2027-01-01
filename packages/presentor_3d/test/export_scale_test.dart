import "dart:ui" as ui;

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";
import "package:presentor_test/presentor_test.dart" show DeckTakes;

import "room.dart" show roomTime;

final _space = Space("desk");
final _box = Solid(
  "box",
  const Spot(80, 45, z: 20),
  (_) => const Shape.box(60, 40, 20, surface: Surface(Color(0xff3b82f6))),
  space: _space,
);

class _Desk extends Slide {
  const _Desk();

  @override
  String get id => "desk";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("box", (ref) sync* {
      yield [_space.fadeIn(duration: 0.ms), _box.fadeIn(duration: 0.ms)].all();
    });
  }
}

const _deck = Deck(title: "Desk", slides: [_Desk()], designSize: Size(160, 90));

void main() {
  /// How many pictures of each size [make] makes.
  Future<Map<Size, int>> sizesIn(Future<void> Function() make) async {
    final sizes = <Size, int>{};
    ui.Image.onCreate = (image) => sizes.update(
      Size(image.width.toDouble(), image.height.toDouble()),
      (count) => count + 1,
      ifAbsent: () => 1,
    );
    try {
      await make();
    } finally {
      ui.Image.onCreate = null;
    }
    return sizes;
  }

  const plain = Size(160, 90);
  const twice = Size(320, 180);

  testWidgets("a still at twice the size draws its solids as sharp", (
    tester,
  ) async {
    final take = await tester.take(_deck, 0);
    final sizes = await sizesIn(
      () async => (await take.image(scale: 2)).dispose(),
    );
    expect(
      sizes[twice],
      greaterThan(1),
      reason: "The picture of the solids is that large too, not only the slide",
    );
    expect(sizes[plain], isNull, reason: "Nothing should be stretched");
  }, timeout: roomTime);

  testWidgets("a film at twice the size has every frame as sharp", (
    tester,
  ) async {
    final sizes = await sizesIn(() async {
      final take = await tester.take(_deck, 0, use: DrawnFor.film, scale: 2);
      for (final time in [0.ms, 100.ms]) {
        await take.seek(stage: 0, time: time);
        (await take.image(scale: 2)).dispose();
      }
    });
    expect(sizes[twice], greaterThan(2), reason: "More than the two frames");
    expect(
      sizes[plain],
      isNull,
      reason: "The light goes on from the first frame, so that is as sharp too",
    );
  }, timeout: roomTime);

  testWidgets("a picture at half the size keeps the detail it had", (
    tester,
  ) async {
    final take = await tester.take(_deck, 0);
    final sizes = await sizesIn(() async => (await take.image()).dispose());
    expect(
      sizes[plain],
      greaterThan(0),
      reason: "Making it smaller afterwards is smoother than drawing it small",
    );
  }, timeout: roomTime);
}
