import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

extension on WidgetTester {
  /// Shows a 60 by 40 card [turn] of the way over and returns the rect it
  /// is drawn at and whether its back shows.
  Future<(Rect, bool)> flip(double turn) async {
    await pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: Flip(
            turn: turn,
            front: const SizedBox(key: Key("front"), width: 60, height: 40),
            back: const SizedBox(key: Key("back"), width: 60, height: 40),
          ),
        ),
      ),
    );
    final back = any(find.byKey(const Key("back")));
    final face = renderObject<RenderBox>(
      find.byKey(Key(back ? "back" : "front")),
    );
    final transform = face.getTransformTo(null);
    return (
      MatrixUtils.transformRect(transform, Offset.zero & face.size),
      back,
    );
  }
}

void main() {
  testWidgets("a card turns over without growing, showing its edge at half "
      "a turn, where it swaps its face", (tester) async {
    final (rest, _) = await tester.flip(0);
    for (var step = 0; step <= 20; step++) {
      final turn = step / 20;
      final (drawn, back) = await tester.flip(turn);
      expect(drawn.width, lessThanOrEqualTo(rest.width + 1e-6));
      expect(drawn.height, rest.height);
      expect(drawn.center.dx, closeTo(rest.center.dx, 1e-6));
      expect(back, turn >= 0.5, reason: "The face should swap at half");
    }
    expect((await tester.flip(0.5)).$1.width, closeTo(0, 1e-6));
    expect((await tester.flip(1)).$1, rest);
  });
}
