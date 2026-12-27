import "package:flutter/scheduler.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

class _Host extends StatefulWidget {
  const _Host({required this.player, required this.child});

  final ScriptPlayer player;
  final Widget child;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  Duration _start = Duration.zero;

  @override
  void initState() {
    super.initState();
    widget.player.addListener(_follow);
  }

  void _follow() {
    if (widget.player.isActive == _ticker.isActive) return;
    if (!widget.player.isActive) return _ticker.stop();
    _start = widget.player.now;
    _ticker.start();
  }

  void _tick(Duration elapsed) => widget.player.advance(_start + elapsed);

  @override
  void dispose() {
    widget.player.removeListener(_follow);
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

void main() {
  testWidgets("one player drives a widget with one ticker and then rests", (
    tester,
  ) async {
    final signals = Signals();
    final player = ScriptPlayer(signals);
    addTearDown(player.dispose);
    final width = Signal.constant(100.0, debugLabel: "width");
    final score = Signal.constant(0, debugLabel: "score");
    final rings = <Duration>[];
    player.listen((event) {
      if (event is ScriptCueReached) rings.add(event.at);
    });
    Script award() => act((tx) {
      tx.update(score, (value) => value + 1);
      return width(
        200,
        400.ms,
        from: 100,
        curve: Curves.linear,
      ).at(0.5, cue("bell"));
    });

    await tester.pumpWidget(
      MaterialApp(
        home: _Host(
          player: player,
          child: Center(
            child: GestureDetector(
              onTap: () => player.play(award()),
              child: _Bar(signals: signals, width: width, score: score),
            ),
          ),
        ),
      ),
    );
    expect(tester.binding.transientCallbackCount, 0, reason: "idle at first");

    await tester.tap(find.byType(_Bar));
    await tester.pump();
    expect(find.text("1"), findsOneWidget, reason: "the point shows at once");
    await tester.pump(100.ms);
    await tester.pump();
    expect(
      tester.getSize(find.byKey(const ValueKey("bar"))).width,
      125,
      reason: "the bar follows the script",
    );
    await tester.tap(find.byType(_Bar));
    expect(
      tester.binding.transientCallbackCount,
      1,
      reason: "two plays share one ticker",
    );
    await tester.pumpAndSettle();
    expect(find.text("2"), findsOneWidget, reason: "both taps count");
    expect(rings, [200.ms, 300.ms], reason: "each at its own exact moment");
    expect(tester.binding.transientCallbackCount, 0, reason: "it rests again");
  });
}

class _Bar extends StatefulWidget {
  const _Bar({required this.signals, required this.width, required this.score});

  final Signals signals;
  final Signal<double> width;
  final Signal<int> score;

  @override
  State<_Bar> createState() => _BarState();
}

class _BarState extends State<_Bar> {
  late final _subscriptions = [
    widget.signals.listen(widget.width, (_, _) => setState(() {})),
    widget.signals.listen(widget.score, (_, _) => setState(() {})),
  ];

  @override
  void initState() {
    super.initState();
    _subscriptions.length;
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    key: const ValueKey("bar"),
    color: Colors.teal,
    child: SizedBox(
      width: widget.signals.read(widget.width),
      height: 40,
      child: Text("${widget.signals.read(widget.score)}"),
    ),
  );
}
