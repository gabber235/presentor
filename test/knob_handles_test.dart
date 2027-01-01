import "package:flutter/gestures.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/engine.dart";
import "package:presentor/presentor.dart";

final _place = Knob.position("place", const Offset(20, 30));

/// A slide whose camera shows the space of [_place] at [zoom].
class _Zoomed extends StatefulWidget {
  const _Zoomed({
    super.key,
    this.zoom = 1,
    this.knob,
    this.offset = const Offset(100, 40),
  });

  final double zoom;
  final Knob<Offset>? knob;
  final Offset offset;

  @override
  State<_Zoomed> createState() => _ZoomedState();
}

class _ZoomedState extends State<_Zoomed> {
  KnobValues values = KnobValues();
  int kept = 0;

  Knob<Offset> get knob => widget.knob ?? _place;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: SlideOverlay(
      overlay: KnobHandles(
        controls: {
          knob: KnobEdit(
            label: knob.label,
            value: () => values,
            original: KnobValues.new,
            onChange: (next) => setState(() => values = next),
            onDone: () => kept++,
            onCancel: () {},
          ),
        },
      ),
      child: Transform.translate(
        offset: widget.offset,
        child: Transform.scale(
          scale: widget.zoom,
          alignment: Alignment.topLeft,
          child: KnobSpace(knobs: [knob], child: const SizedBox.expand()),
        ),
      ),
    ),
  );
}

/// A place that stands for something unseen, so its dot shows an icon.
class _LampKind extends KnobKind<Offset> {
  const _LampKind([this.action]);

  final String? action;

  @override
  Offset load(Object saved) {
    final [x as num, y as num] = saved as List<Object?>;
    return Offset(x.toDouble(), y.toDouble());
  }

  @override
  Object save(Offset value) => [value.dx, value.dy];

  @override
  Widget control(BuildContext context, KnobEdit<Offset> edit) =>
      const SizedBox();

  @override
  Widget? handle(BuildContext context, KnobEdit<Offset> edit) => KnobGrips(
    children: [
      KnobGrip(
        edit,
        action: action,
        icon: const IconData(0x2600),
        at: (value) => value,
        move: (value, to) => to,
      ),
    ],
  );
}

Finder get _dot => find.descendant(
  of: find.byType(KnobGrip<Offset>),
  matching: find.byType(CustomPaint),
);

void main() {
  testWidgets("a handle in a zoomed space lies and moves in its units", (
    tester,
  ) async {
    await tester.pumpWidget(const _Zoomed(zoom: 2));
    await tester.pump();
    const place = Offset(100 + 2 * 20, 40 + 2 * 30);
    final beside = tester.getCenter(_dot) - place;
    expect(
      beside,
      within(distance: 15, from: Offset.zero),
      reason: "the dot should lie where the camera shows the place",
    );
    await tester.dragFrom(tester.getCenter(_dot), const Offset(80, 0));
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
      tester.getCenter(_dot),
      within(distance: 0.01, from: const Offset(160, 70) + beside),
      reason: "the dot should follow the camera",
    );
  });

  testWidgets("a grip that does something says so once", (tester) async {
    final semantics = tester.ensureSemantics();
    for (final (label, action, said) in [
      ("Camera", null, "Move Camera"),
      ("Camera", "Turn camera", "Turn camera"),
      ("Harbour view", "Turn camera", "Turn camera, Harbour view"),
    ]) {
      await tester.pumpWidget(
        _Zoomed(
          key: ValueKey((label, action)),
          knob: Knob(
            "view",
            const Offset(20, 30),
            label: label,
            kind: _LampKind(action),
          ),
        ),
      );
      await tester.pump();
      expect(
        find.bySemanticsLabel(said),
        findsOne,
        reason: "what it does and of what should be said, and nothing twice",
      );
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(_dot));
      await tester.pump();
      expect(
        find.text(action ?? label),
        findsOne,
        reason: "the pointer should tell what it does",
      );
      await mouse.removePointer();
    }
    semantics.dispose();
  });

  testWidgets("a dot leaves in sight what lies at its place", (tester) async {
    for (final anchor in const [
      Alignment.topLeft,
      Alignment.topRight,
      Alignment.bottomCenter,
    ]) {
      final knob = Knob.position("at", const Offset(90, 80), anchor: anchor);
      await tester.pumpWidget(_Zoomed(key: ValueKey(anchor), knob: knob));
      await tester.pump();
      final label =
          const Offset(190, 120) - anchor.alongSize(const Size(60, 20)) &
          const Size(60, 20);
      final dot = Rect.fromCircle(center: tester.getCenter(_dot), radius: 8);
      expect(
        dot.overlaps(label),
        isFalse,
        reason: "a label hung by its $anchor should not be under the dot",
      );
    }
    final knob = Knob.position(
      "at",
      const Offset(90, 80),
      anchor: Alignment.center,
    );
    await tester.pumpWidget(_Zoomed(key: const ValueKey("sun"), knob: knob));
    await tester.pump();
    expect(
      tester.getCenter(_dot),
      const Offset(190, 120),
      reason: "the ring of something held by its middle lies around it",
    );
  });

  testWidgets("a dot with an icon covers its place and is whole on the slide", (
    tester,
  ) async {
    for (final (name, at) in const [
      ("in the middle", Offset(300, 200)),
      ("in the corner", Offset.zero),
    ]) {
      final knob = Knob("lamp", at, kind: const _LampKind());
      await tester.pumpWidget(
        _Zoomed(key: ValueKey(name), knob: knob, offset: Offset.zero),
      );
      await tester.pump();
      final middle = tester.getCenter(_dot);
      expect(
        middle,
        at == Offset.zero ? const Offset(16, 16) : at,
        reason: "the dot $name should cover its place as far as it fits",
      );
      await tester.dragFrom(middle + const Offset(12, 0), const Offset(30, 20));
      await tester.pump();
      expect(
        tester.state<_ZoomedState>(find.byType(_Zoomed)).values.read(knob),
        at + const Offset(30, 20),
        reason: "the dot $name should be taken anywhere on it",
      );
    }
  });

  testWidgets("a dot can be taken at the edge of the slide and of a space", (
    tester,
  ) async {
    for (final (name, at, offset) in const [
      ("in the corner of the slide", Offset.zero, Offset.zero),
      ("off the slide", Offset(-90, 700), Offset.zero),
      ("in the corner of a space", Offset.zero, Offset(100, 40)),
    ]) {
      final knob = Knob.position("at", at);
      await tester.pumpWidget(
        _Zoomed(key: ValueKey(name), knob: knob, offset: offset),
      );
      await tester.pump();
      final dot = Rect.fromCircle(center: tester.getCenter(_dot), radius: 8);
      expect(
        (Offset.zero & const Size(800, 600)).expandToInclude(dot),
        Offset.zero & const Size(800, 600),
        reason: "the dot of a place $name should be whole on the slide",
      );
      await tester.dragFrom(
        dot.center - const Offset(5, 5),
        const Offset(30, 20),
      );
      await tester.pump();
      expect(
        tester.state<_ZoomedState>(find.byType(_Zoomed)).values.read(knob),
        at + const Offset(30, 20),
        reason: "the dot of a place $name should be there to take",
      );
    }
  });
}
