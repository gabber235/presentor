import "dart:ui" as ui;

import "package:flutter/rendering.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

// A fade inside a fade, with a scale between them, that are hidden together
// and shown again (flutter/flutter#151735). With a plain Opacity the scale is
// lost on the way back. When this passes with a plain Opacity in
// SignaledOpacity, the workaround there can go.
void main() {
  testWidgets("a scale between two fades holds after both were hidden", (
    tester,
  ) async {
    final signals = Signals();
    final outer = Signal.constant(1.0, debugLabel: "outer");
    final inner = Signal.constant(0.5, debugLabel: "inner");
    await tester.pumpWidget(
      presentationHarness(
        signals,
        Center(
          child: RepaintBoundary(
            key: const Key("frame"),
            child: SizedBox.square(
              dimension: 200,
              child: SignaledOpacity(
                signal: outer,
                child: Transform.scale(
                  scale: 0.5,
                  child: SignaledOpacity(
                    signal: inner,
                    child: const ColoredBox(color: Color(0xFF0000FF)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(await tester._paintedPixels(), 100 * 100);

    signals
      ..set(outer, 0.0)
      ..set(inner, 0.0);
    await tester.pump();
    expect(await tester._paintedPixels(), 0);

    signals
      ..set(outer, 1.0)
      ..set(inner, 0.5);
    await tester.pump();
    expect(
      await tester._paintedPixels(),
      100 * 100,
      reason: "The scale between the fades should still apply",
    );
  });
}

extension on WidgetTester {
  /// How many of the frame's pixels are painted.
  Future<int> _paintedPixels() async {
    final boundary = renderObject<RenderRepaintBoundary>(
      find.byKey(const Key("frame")),
    );
    final painted = await runAsync(() async {
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      var count = 0;
      for (var i = 3; i < bytes!.lengthInBytes; i += 4) {
        if (bytes.getUint8(i) != 0) count++;
      }
      return count;
    });
    return painted!;
  }
}
