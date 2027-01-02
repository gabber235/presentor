import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

/// A slide whose first stage rests, and whose second shows [light] at the
/// progress of a second.
class _Lit extends Slide {
  const _Lit(this.light);

  final double Function(int frame) light;

  @override
  String get id => "lit";

  static final _progress = Signal.constant(0.0, debugLabel: "progress");

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) => ColoredBox(
      color: Color.lerp(
        const Color(0xFF000000),
        const Color(0xFFFFFFFF),
        light((ref.watch(_progress) * 60).round()),
      )!,
      child: const SizedBox.expand(),
    ),
  );

  @override
  Iterable<Script> script(AnimationRef ref) => [
    ref.stage("rest", (ref) => [wait(500.ms)]),
    ref.stage(
      "light",
      (ref) => [_progress(1, 1.seconds, from: 0, curve: Curves.linear)],
    ),
  ];
}

Deck _deck(double Function(int frame) light) => Deck(
  title: "Test",
  designSize: const Size(320, 180),
  slides: [_Lit(light)],
);

void main() {
  testWidgets("says on which slide, in which stage and when", (tester) async {
    final deck = _deck((frame) => frame == 30 ? 0.2 : 0.8);
    final take = await tester.take(deck, 0, use: DrawnFor.film);

    final findings = await take.motion();

    expect(findings.map((it) => "$it"), [
      allOf(
        startsWith("problem jump at slide 1 (lit) stage 2 +0.5"),
        contains("changes for one frame"),
      ),
    ], reason: "One frame half a second into the second stage is dark");
    expect(
      findings.single.toJson(),
      allOf(
        containsPair("slide", 1),
        containsPair("stage", 2),
        containsPair("rule", "jump"),
      ),
      reason: "Tools read the same place from the JSON",
    );
  });

  testWidgets("looks only at the stages it is asked for", (tester) async {
    final deck = _deck((frame) => frame == 30 ? 0.2 : 0.8);
    final take = await tester.take(deck, 0, use: DrawnFor.film);

    expect(
      await take.motion(stages: [0]),
      isEmpty,
      reason: "The first stage rests",
    );
  });

  testWidgets("what only the small pictures show is no finding", (
    tester,
  ) async {
    Future<List<SlideMotionFinding>> confirmedIn(
      double Function(int frame) light,
    ) async {
      final hops = _deck((frame) => frame == 30 ? 0.2 : 0.8);
      final small = await tester.take(hops, 0, use: DrawnFor.film);
      final found = hops.judgeMotion(
        [
          for (var frame = 0; frame < 60; frame++)
            await small.lightAt(Moment(1, frame.frames)),
        ],
        0,
        1,
      );
      expect(found, hasLength(1), reason: "Setup: one frame is dark");
      final take = await tester.take(_deck(light), 0, use: DrawnFor.film);
      return take.confirmed(found);
    }

    expect(
      await confirmedIn((_) => 0.8),
      isEmpty,
      reason: "The slide at full size has no dark frame",
    );
    expect(
      await confirmedIn((frame) => frame == 30 ? 0.2 : 0.8),
      hasLength(1),
      reason: "The slide at full size is dark for one frame too",
    );
  });

  testWidgets("needs every frame", (tester) async {
    final take = await tester.take(_deck((_) => 0.5), 0);

    await expectLater(
      take.motion(),
      throwsStateError,
      reason: "A take for stills leaves frames out",
    );
  });
}
