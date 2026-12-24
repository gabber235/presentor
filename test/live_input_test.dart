import "dart:async";

import "package:flutter/widgets.dart" show Curves, FlutterError;
import "package:flutter_test/flutter_test.dart";
import "package:presentor/live_input.dart";
import "package:presentor/presentor.dart" show NumDurationExtensions;
import "package:presentor/script.dart";

final _total = Signal.constant(0, debugLabel: "total");
final _seconds = Signal.constant(0.0, debugLabel: "seconds");

Script _count(int value) => act((tx) {
  tx.update(_total, (total) => total + value);
  return nothing;
});

void main() {
  late ScriptPlayer player;

  setUp(() => player = ScriptPlayer(Signals()));
  tearDown(() => player.dispose());

  int total() => player.signals.read(_total);

  LiveInput<int> counter({Object? scope}) {
    final input = LiveInput<int>(
      player: player,
      scope: scope,
      refuse: (value, read) =>
          value > read(_total) + 10 ? "Too much at once" : null,
      script: _count,
    );
    addTearDown(input.dispose);
    return input;
  }

  test("a retry counts once and an equal message counts again", () {
    final input = counter();

    final first = input.send(const LiveEvent("a", 1));
    final retry = input.send(const LiveEvent("a", 1));
    final second = input.send(const LiveEvent("b", 1));

    expect(first, isA<LiveAccepted>(), reason: "the first delivery counts");
    expect(retry, isA<LiveDuplicate>(), reason: "a retry is recognised");
    expect(
      retry.isReceived,
      isTrue,
      reason: "the sender should learn that it can stop retrying",
    );
    expect(second, isA<LiveAccepted>(), reason: "equal is not the same");
    expect(total(), 2, reason: "two messages should count, not three");
  });

  test("an id that comes back with other words is refused", () {
    final input = counter()..send(const LiveEvent("a", 1));

    final receipt = input.send(const LiveEvent("a", 5));

    expect(
      receipt,
      isA<LiveRefused>().having(
        (receipt) => receipt.reason,
        "reason",
        LiveRefusal.conflict,
      ),
      reason: "one id cannot stand for two messages",
    );
    expect(total(), 1, reason: "the first message should stand");
  });

  test("a message refused by its value may be tried again", () {
    final input = counter();
    const event = LiveEvent("a", 12);

    final receipt = input.send(event);
    expect(
      receipt,
      isA<LiveRefused>().having(
        (receipt) => receipt.detail,
        "detail",
        "Too much at once",
      ),
      reason: "the receipt should carry the reason",
    );
    expect(total(), 0, reason: "a refused message should change nothing");

    input.add(5);
    expect(
      input.send(event),
      isA<LiveAccepted>(),
      reason: "it fits the values now, so the same message should count",
    );
    expect(total(), 17, reason: "both accepted values should count");
  });

  test("a late message for an earlier round stays outside", () {
    final input = counter(scope: 2);

    final late = input.send(const LiveEvent("a", 1, scope: 1));
    final timely = input.send(const LiveEvent("a", 1, scope: 2));

    expect(
      late,
      isA<LiveRefused>().having(
        (receipt) => receipt.reason,
        "reason",
        LiveRefusal.otherScope,
      ),
      reason: "round 1 is over",
    );
    expect(
      timely,
      isA<LiveAccepted>(),
      reason: "a refused id should stay free for the round that is open",
    );
  });

  test("a disposed input takes nothing and leaves what it started", () async {
    final input = LiveInput<int>(
      player: player,
      script: (value) => sequence([wait(1.seconds), _count(value)]),
    );
    final events = StreamController<LiveEvent<int>>(sync: true);
    addTearDown(events.close);
    input.listen(events.stream);
    events.add(const LiveEvent("a", 1));

    input.dispose();

    expect(
      events.hasListener,
      isFalse,
      reason: "a disposed input should let go of its stream",
    );
    expect(
      input.add(1),
      isA<LiveRefused>(),
      reason: "a control on a slide that left should do nothing",
    );
    player.advance(1.seconds);
    expect(total(), 1, reason: "what was accepted should still happen");
  });

  test("a message that cannot be read does not stop the stream", () {
    final input = counter();
    final events = StreamController<String>(sync: true);
    addTearDown(events.close);
    final errors = <Object>[];
    final receipts = <LiveReceipt>[];
    input.listen(
      events.stream.map((text) => LiveEvent(text, int.parse(text))),
      onReceipt: (_, receipt) => receipts.add(receipt),
      onError: (error, _) => errors.add(error),
    );

    events
      ..add("one")
      ..add("2");

    expect(errors, [isFormatException], reason: "the error should be told");
    expect(receipts, [isA<LiveAccepted>()], reason: "the next one counts");
    expect(total(), 2, reason: "only the readable message should count");
  });

  test("a script that fails halfway is not done again by a retry", () {
    final input = LiveInput<int>(
      player: player,
      script: (value) => sequence([
        _count(value),
        act((_) => throw StateError("The bell is broken")),
      ]),
    );
    addTearDown(input.dispose);

    final reported = <Object>[];
    final report = FlutterError.onError;
    FlutterError.onError = (details) => reported.add(details.exception);
    final failed = input.send(const LiveEvent("a", 1));
    final retry = input.send(const LiveEvent("a", 1));
    FlutterError.onError = report;

    expect(failed, isA<LiveFailed>(), reason: "the sender should learn of it");
    expect(reported, [isStateError], reason: "the error should be reported");
    expect(retry, isA<LiveDuplicate>(), reason: "half of it already happened");
    expect(total(), 1, reason: "the first half should not happen twice");
  });

  test("a message sent while another one plays waits for its turn", () {
    late final LiveInput<int> input;
    final seen = <int>[];
    input = LiveInput<int>(
      player: player,
      script: (value) => act((tx) {
        seen.add(tx.read(_total));
        tx.update(_total, (total) => total + value);
        return value == 1 ? cue("landed") : nothing;
      }),
    );
    addTearDown(input.dispose);
    player.listen((event) {
      if (event is ScriptCueReached) input.send(const LiveEvent("b", 10));
    });

    input.send(const LiveEvent("a", 1));

    expect(seen, [0, 1], reason: "the second should see what the first wrote");
    expect(total(), 11, reason: "both messages should count");
  });

  test("scripted and live changes share one history on the script clock", () {
    LiveSimulation<double, double> flow() => LiveSimulation(
      initial: 0,
      advance: (state, elapsed) => state,
      apply: (state, input) => input,
    );
    final history = Signal<LiveSimulation<double, double>>.constant(
      flow(),
      debugLabel: "history",
    );
    Script change(double rate) => act((tx) {
      final at = (tx.read(_seconds) * 1000000).round().microseconds;
      tx.update(history, (history) => history.record(at, rate));
      return nothing;
    });
    final input = LiveInput<double>(player: player, script: change);
    addTearDown(input.dispose);

    player
      ..play(_seconds.tween(20, 20.seconds, curve: Curves.linear))
      ..play(sequence([wait(5.seconds), change(10)]))
      ..advance(7300.ms);
    input.add(30);
    player.advance(9.seconds);

    expect(player.signals.read(history).inputs, [
      SimulationInput(5.seconds, 10.0),
      SimulationInput(7300.ms, 30.0),
    ], reason: "a frame that came late should not move the scripted change");
  });
}
