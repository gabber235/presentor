import "dart:convert";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/recovery.dart";
import "package:presentor/takes.dart";

final _count = Signal.constant(0, debugLabel: "recorded count");
final _mode = Signal.constant("waiting", debugLabel: "recorded mode");
final _saved = [SavedSignal("count", _count), SavedSignal("mode", _mode)];

class _Page extends Slide {
  const _Page();
  @override
  String get id => "demo";
  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("go", (ref) => const []);
  }

  @override
  Widget build(BuildContext context) => const _StateView();
}

class _StateView extends ConsumerWidget {
  const _StateView();
  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      Text("${ref.watch(_mode)} ${ref.watch(_count)}");
}

class _Sink implements TakeSink {
  _Sink(this.manifest);
  final TakeManifest manifest;
  final records = <TakeRecord>[];
  @override
  void add(TakeRecord record) => records.add(record);
  @override
  Future<void> close() async {}

  @override
  void abandon() {}
  PerformanceTake get take => readTakeLog(
    utf8.encode(encodeTakeHeader(manifest) + encodeTakeBatch(records)),
  ).take!;
}

void main() {
  testWidgets(
    "custom state is recorded atomically and replayed without live mutations",
    (tester) async {
      final show = Presentor(signals: Signals(), slides: const [_Page()]);
      addTearDown(show.dispose);
      late _Sink sink;
      final recorder = TakeRecorder(
        id: "state",
        talk: "demo",
        title: "Demo",
        open: (manifest) => sink = _Sink(manifest),
      )..follow(show, sources: [TakeSignalSource(show.signals, _saved)]);
      show.scripts.play(
        act((tx) {
          tx
            ..set(_count, 7)
            ..set(_mode, "running");
          return nothing;
        }),
      );
      await tester.pump(1.seconds);
      await recorder.close();
      final take = sink.take;
      expect(
        take.outcomes.values.where(
          (outcome) => outcome.operation == "state.sample@1",
        ),
        hasLength(1),
        reason: "one accepted frame should save one coherent sample",
      );
      final resolved = ResolvedTake(take);
      expect(resolved.recordedStateAt(resolved.length), {
        "count": {"version": 1, "value": 7},
        "mode": {"version": 1, "value": "running"},
      }, reason: "the durable recording should preserve both values");
      show.signals.set(_count, 99);
      final deck = Deck(
        title: "Demo",
        slides: const [_Page()],
        builder: (_, child) => TakeSignals(saved: _saved, child: child),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: TakeSlide(
            deck: deck,
            slide: 0,
            stage: 0,
            time: Duration.zero,
            playthrough: Playthrough(deck.slides),
            resolved: resolved,
            at: resolved.length,
          ),
        ),
      );
      expect(
        find.text("running 7"),
        findsOneWidget,
        reason: "the take must render the accepted custom state",
      );
      expect(
        show.signals.read(_count),
        99,
        reason: "the live registry must remain isolated from replay",
      );
      await tester.pumpWidget(const SizedBox());
      recorder.dispose();
    },
  );
  test("newer state codecs report incompatibility", () {
    final saved = SavedSignal("score", _count);
    expect(
      () => saved.load({"version": 2, "value": 5}),
      throwsFormatException,
      reason: "an unsupported state version must fail explicitly",
    );
  });
}
