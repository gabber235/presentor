import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

final _height = Signal.constant(0.0, debugLabel: "height");
final _width = Signal.constant(0.0, debugLabel: "width");
final _glow = Signal.constant(0.0, debugLabel: "glow");
final _score = Signal.constant(0, debugLabel: "score");

class _Climb extends Slide {
  const _Climb();

  @override
  String get id => "Climb";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("wait", (ref) sync* {});
    yield ref.stage("climb", (ref) sync* {
      yield fork(ref.loop("pulse", (ref) => [_glow(1, 200.ms).to(0)]));
      yield ref.beat(
        "rise",
        1.seconds,
        (time) => _height(1, time).at(0.5, cue("bell")),
      );
      yield ref.beat("widen", 1.seconds, (time) => _width(1, time));
      yield act((tx) {
        tx.update(_score, (score) => score + 1);
        return nothing;
      });
    });
  }
}

typedef _Seen = ({
  List<Duration> cues,
  Duration rests,
  List<(double, double, double)> values,
});

/// What the climb shows every tenth of a second, and when it rings and rests.
_Seen _play({required bool reduced}) {
  final presentor = Presentor(signals: Signals(), slides: const [_Climb()])
    ..reducesMotion = reduced
    ..tick(Duration.zero);
  addTearDown(presentor.dispose);
  final cues = <Duration>[];
  presentor.listen((told) {
    if (told case PresentationScriptEvent(event: ScriptCueReached(:final at))) {
      cues.add(at);
    }
  });
  final values = <(double, double, double)>[];
  Duration? rests;
  presentor.nextStage();
  for (var frame = 0; frame <= 180; frame++) {
    presentor.tick(frame.frames);
    final signals = presentor.signals;
    if (signals.read(_score) == 1) rests ??= presentor.elapsed;
    if (frame % 6 != 0) continue;
    values.add((
      signals.read(_height),
      signals.read(_width),
      signals.read(_glow),
    ));
  }
  return (cues: cues, rests: rests!, values: values);
}

void main() {
  setUp(Playthrough.forgetShared);

  group("Reduced motion", () {
    test("shows each move at its end from its start, at the same pace", () {
      final full = _play(reduced: false);
      final reduced = _play(reduced: true);
      expect(
        full.values[5].$1,
        inExclusiveRange(0, 1),
        reason: "Setup: without it the climb should be under way",
      );
      for (final (index, (height, width, _)) in reduced.values.indexed) {
        expect(height, 1, reason: "The height should be there at once");
        expect(
          width,
          index < 10 ? 0 : 1,
          reason: "The second beat should wait for its turn, at ${index}00 ms",
        );
      }
      expect(reduced.cues, full.cues, reason: "Sounds should keep their time");
      expect(
        reduced.rests,
        full.rests,
        reason: "The stage should last as long, with its point at the end",
      );
    });

    test("holds an endless loop still", () {
      expect(
        {for (final (_, _, glow) in _play(reduced: true).values) glow},
        {0.0},
        reason: "A pulse should not become a blink",
      );
    });

    test("lets a signal that tells the time run on", () {
      final said = Signal.constant(Duration.zero, debugLabel: "said");
      final presentor = Presentor(signals: Signals(), slides: const [_Climb()])
        ..reducesMotion = true
        ..tick(Duration.zero);
      addTearDown(presentor.dispose);
      presentor.scripts.play(said(2.seconds, 2.seconds, curve: Curves.linear));
      presentor
        ..tick(Duration.zero)
        ..tick(500.ms);
      expect(
        presentor.signals.read(said),
        500.ms,
        reason: "A voice or a video that follows it should not jump to its end",
      );
    });

    testWidgets("follows the system, unless the deck decides", (tester) async {
      Future<Presentor> show({required bool system, bool? deck}) async {
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(disableAnimations: system),
            child: MaterialApp(
              home: Builder(
                builder: Deck(
                  title: "Climb",
                  slides: const [_Climb()],
                  reducesMotion: deck,
                ).build,
              ),
            ),
          ),
        );
        return Presentation.maybePresentorOf(
          tester.element(find.byType(PresentedSlides)),
        )!;
      }

      final presentor = await show(system: true);
      expect(presentor.reducesMotion, isTrue, reason: "The system asks for it");
      await show(system: false);
      expect(presentor.reducesMotion, isFalse, reason: "It should follow on");
      await show(system: true, deck: false);
      expect(presentor.reducesMotion, isFalse, reason: "The deck keeps motion");
      await show(system: false, deck: true);
      expect(presentor.reducesMotion, isTrue, reason: "The deck reduces it");
      await tester.pumpWidget(const SizedBox());
    });
  });
}
