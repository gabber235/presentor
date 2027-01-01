import "package:flutter/animation.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

void main() {
  late Signals signals;
  late ScriptPlayer player;
  final x = Signal.constant(0.0);
  final left = Signal.constant(2.0);
  final right = Signal.constant(10.0);

  setUp(() {
    signals = Signals();
    player = ScriptPlayer(signals);
  });
  tearDown(() => player.dispose());

  test("both endpoints follow their inputs during a scaled move", () {
    final move = TweenScript<double>.derived(
      signal: x,
      begin: (inputs) => inputs.read(left),
      end: (inputs) => inputs.read(right),
      duration: 1.seconds,
      curve: Curves.linear,
    );
    player.play(move.lasting(200.ms));
    signals.set(left, 4.0);
    expect(
      signals.read(x),
      4,
      reason: "The explicit start should follow its input from the first frame",
    );
    player.advance(100.ms);
    expect(signals.read(x), 7, reason: "Scaling should preserve both ends");
    signals
      ..set(left, 6.0)
      ..set(right, 14.0);
    expect(
      signals.read(x),
      10,
      reason: "An input change should refresh the sample without another tick",
    );
    player.advance(200.ms);
    signals
      ..set(left, 20.0)
      ..set(right, 16.0);
    expect(
      signals.read(x),
      16,
      reason: "The resting signal should still follow the destination",
    );
    expect((signals.signalData(x) as DerivedSignalData<double>).dependencies, {
      right,
    }, reason: "A finished move should release the starting dependency");
    player.play(x(0, 100.ms));
    signals.set(right, 30.0);
    expect(
      signals.read(x),
      16,
      reason: "A new move takes over at the value it found",
    );
  });

  test("a derived sample sees the other moves at the same instant", () {
    player
      ..play(
        [
          TweenScript<double>.derived(
            signal: x,
            end: (inputs) => inputs.read(right),
            duration: 100.ms,
            curve: Curves.linear,
          ),
          right(30, 200.ms, curve: Curves.linear),
        ].all(),
      )
      ..advance(50.ms);
    expect(
      signals.read(x),
      7.5,
      reason: "Halfway to the moving target should use its new value of 15",
    );
    player.advance(200.ms);
    expect(
      signals.read(x),
      30,
      reason: "The target moves on after the follower finishes",
    );
    player.seek(50.ms);
    expect(
      signals.read(x),
      7.5,
      reason: "A seek should reconstruct the dependency and its progress",
    );
  });

  test("chaining preserves moving endpoints, timing and interpolation", () {
    final chain = x(4, 100.ms, curve: Curves.linear)
        .next((inputs) => inputs.read(right))
        .to(20)
        .extend(x(24, 50.ms, curve: Curves.linear));
    expect(
      chain.duration,
      350.ms,
      reason: "Only the last move has its own duration",
    );
    player
      ..play(chain)
      ..advance(150.ms);
    signals.set(right, 12.0);
    expect(
      signals.read(x),
      8,
      reason: "The second move should be halfway from 4 to the new target",
    );
    player.advance(250.ms);
    signals.set(right, 16.0);
    expect(
      signals.read(x),
      18,
      reason: "The third move should start from the live second endpoint",
    );
    player.advance(325.ms);
    expect(
      signals.read(x),
      22,
      reason: "The appended move should start from the preceding value",
    );
    expect(
      () => chain.extend(right.set(1)),
      throwsArgumentError,
      reason: "Every move in the chain must belong to the same signal",
    );
  });

  test("a delayed chain reads its start once and keeps its builder", () {
    final move = x(
      10,
      100.ms,
      curve: Curves.linear,
      builder: (a, b) =>
          ClosureTween(begin: a, end: b, closure: (t) => a + (b - a) * t * t),
    ).to(30);
    player.play([wait(100.ms), move].sequence());
    signals.set(x, 2.0);
    player.advance(150.ms);
    expect(
      signals.read(x),
      4,
      reason: "The first move should start at 2 when the wait ends",
    );
    player.advance(250.ms);
    expect(
      signals.read(x),
      15,
      reason: "The next move should keep the quadratic interpolation",
    );
  });

  test("a move after a set takes its time", () {
    player.play(x.set(1).to(2, duration: 1.seconds, curve: Curves.linear));
    expect(signals.read(x), 1, reason: "it starts at what was set");
    player.advance(500.ms);
    expect(signals.read(x), 1.5, reason: "halfway");
    player.advance(1.seconds);
    expect(signals.read(x), 2, reason: "at its end");
  });

  test("a value without anything in between can be set", () {
    final name = Signal.constant("quiz");
    player.play(name.set("break").to("quiz"));
    expect(signals.read(name), "quiz", reason: "both come at once");
    player.play(name.set("break"));
    expect(signals.read(name), "break", reason: "one alone too");
  });

  test("an instant derived move follows changes until another write", () {
    final condition = Signal.constant(true);
    player.play(
      x.set(1).next((inputs) {
        final source = inputs.read(condition) ? left : right;
        return inputs.read(source);
      }),
    );
    signals
      ..set(condition, false)
      ..set(right, 12.0);
    expect(
      signals.read(x),
      12,
      reason: "The end may switch to a different dependency after playback",
    );
    player.play(x.set(7));
    signals.set(right, 14.0);
    expect(
      signals.read(x),
      7,
      reason: "A fixed write should release all preceding dependencies",
    );
  });
}
