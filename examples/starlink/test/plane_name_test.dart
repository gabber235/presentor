import "dart:math" as math;
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";
import "package:starlink/starlink.dart";

/// The pixels of a picture, as RGBA bytes, row by row.
class _Pixels {
  _Pixels(this.width, this.bytes);

  final int width;
  final ByteData bytes;

  /// The brightness at [x], [y], from 0 to 255.
  double at(int x, int y) {
    final offset = (y * width + x) * 4;
    return 0.299 * bytes.getUint8(offset) +
        0.587 * bytes.getUint8(offset + 1) +
        0.114 * bytes.getUint8(offset + 2);
  }
}

extension on WidgetTester {
  Future<_Pixels> decode(Uint8List png) async => (await runAsync(() async {
    final codec = await ui.instantiateImageCodec(png);
    final image = (await codec.getNextFrame()).image;
    final bytes = await image.toByteData();
    final pixels = _Pixels(image.width, bytes!);
    image.dispose();
    return pixels;
  }))!;
}

extension on _Pixels {
  /// Where the top edge of the body crosses the columns of [body], to a
  /// fraction of a pixel: the sky above and the body below are flat, so the
  /// sum of how much of each row is body moves exactly with the edge.
  double topEdge(Rect body) {
    final left = (body.left + body.width * 0.67).round();
    final right = (body.left + body.width * 0.8).round();
    final top = body.top.floor() - 6;
    final bottom = body.top.floor() + 5;
    var edge = 0.0;
    for (var x = left; x < right; x++) {
      final sky = at(x, top);
      final hull = at(x, bottom);
      var covered = 0.0;
      for (var y = top; y <= bottom; y++) {
        covered += (at(x, y) - sky) / (hull - sky);
      }
      edge += bottom + 1 - covered;
    }
    return edge / (right - left);
  }

  /// The height of the middle of the ink of [name], to a fraction of a
  /// pixel: each row weighs how far its pixels differ from the sky just
  /// above the name in their column.
  double inkMiddle(Rect name) {
    final box = name.inflate(4);
    final top = box.top.floor();
    var (weight, sum) = (0.0, 0.0);
    for (var x = box.left.floor(); x < box.right.ceil(); x++) {
      final sky = at(x, top);
      for (var y = top + 1; y < box.bottom.ceil(); y++) {
        final ink = (at(x, y) - sky).abs();
        weight += ink;
        sum += ink * y;
      }
    }
    return sum / weight;
  }
}

void main() {
  for (final brightness in Brightness.values) {
    testWidgets(
      "the plane's name bobs exactly with its body, ${brightness.name}",
      (tester) async {
        final take = await tester.take(starlinkDeck, 1, brightness: brightness);
        final gaps = <double>[];
        // A whole bob, from when the plane has arrived, at 30 frames a second.
        for (var frame = 0; frame < 100; frame++) {
          await take.seek(stage: 0, time: 4.seconds + (frame * 1000 ~/ 30).ms);
          final shapes = take.frame().shapes;
          Rect named(String label) =>
              shapes.singleWhere((shape) => shape.label == label).drawn;
          final pixels = await tester.decode(await take.png(scale: 1));
          gaps.add(
            pixels.inkMiddle(named("plane name")) -
                pixels.topEdge(named("plane body")),
          );
        }
        final wobble = gaps.reduce(math.max) - gaps.reduce(math.min);
        expect(
          wobble,
          lessThan(0.25),
          reason: "The gap between the name and the body moved $wobble px",
        );
      },
    );
  }
}
