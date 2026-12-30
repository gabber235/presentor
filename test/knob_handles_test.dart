import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

final _place = Knob.position("place", const Offset(20, 30));

/// A slide whose camera shows the space of [_place] at [zoom].
class _Zoomed extends StatefulWidget {
  const _Zoomed({required this.zoom});

  final double zoom;

  @override
  State<_Zoomed> createState() => _ZoomedState();
}

class _ZoomedState extends State<_Zoomed> {
  KnobValues values = KnobValues();
  int kept = 0;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: SlideOverlay(
      overlay: KnobHandles(
        controls: {
          _place: KnobEdit(
            label: "Place",
            value: () => values,
            original: KnobValues.new,
            onChange: (next) => setState(() => values = next),
            onDone: () => kept++,
            onCancel: () {},
          ),
        },
      ),
      child: Transform.translate(
        offset: const Offset(100, 40),
        child: Transform.scale(
          scale: widget.zoom,
          alignment: Alignment.topLeft,
          child: KnobSpace(knobs: [_place], child: const SizedBox.expand()),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets("a handle in a zoomed space lies and moves in its units", (
    tester,
  ) async {
    await tester.pumpWidget(const _Zoomed(zoom: 2));
    await tester.pump();
    final grip = find.byType(KnobGrip<Offset>);
    Offset dot() => tester.getCenter(
      find.descendant(of: grip, matching: find.byType(CustomPaint)),
    );
    expect(
      dot(),
      const Offset(100 + 2 * 20, 40 + 2 * 30),
      reason: "the dot should lie where the camera shows the place",
    );
    await tester.dragFrom(dot(), const Offset(80, 0));
    await tester.pump();
    final state = tester.state<_ZoomedState>(find.byType(_Zoomed));
    expect(
      state.values.read(_place),
      const Offset(60, 30),
      reason: "80 on the screen is 40 in a space shown twice as large",
    );
    expect(state.kept, 1, reason: "the drag should be kept once");

    await tester.pumpWidget(const _Zoomed(zoom: 1));
    await tester.pump();
    await tester.pump();
    expect(
      dot(),
      const Offset(160, 70),
      reason: "the dot should follow the camera",
    );
  });
}
