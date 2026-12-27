import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

void main() {
  late Signals signals;
  late ScriptPlayer player;
  late Signal<double> signal;
  final start = 1.seconds;

  setUp(() {
    signals = Signals();
    player = ScriptPlayer(signals);
    signal = Signal.constant(0.0);
  });
  tearDown(() => player.dispose());

  /// Plays [script] from [at] on the clock of the player.
  ScriptHandle playAt(Duration at, Script script) =>
      (player..advance(at)).play(script);

  /// The value of [signal] once [time] has passed on the clock.
  T valueAt<T>(Signal<T> signal, Duration time) {
    player.advance(time);
    return signals.read(signal);
  }

  group("TweenScript", () {
    test("keeps what it is made with", () {
      final move = TweenScript<double>(signal, 1.0, 1.seconds, begin: 0.0);

      expect(move.signal, signal, reason: "It should move the given signal");
      expect(
        move.duration,
        1.seconds,
        reason: "It should last as long as said",
      );
      expect(
        move.curve,
        Curves.easeInOutCubic,
        reason: "It should ease in and out when no curve is given",
      );
    });

    test("keeps a custom curve", () {
      final move = TweenScript<double>(
        signal,
        1.0,
        1.seconds,
        curve: Curves.bounceIn,
      );

      expect(move.curve, Curves.bounceIn, reason: "The curve should be kept");
    });

    test("can be played more than once", () {
      final move = signal(1, 1.seconds, from: 0, curve: Curves.linear);

      playAt(Duration.zero, move);
      expect(
        valueAt(signal, 1.seconds),
        1,
        reason: "The first play should end",
      );
      player.play(move);
      expect(
        valueAt(signal, 1500.ms),
        0.5,
        reason: "A second play should start over at its own start",
      );
    });

    test("is typed by its signal", () {
      expect(
        Signal.constant(0)(100, 1.seconds),
        isA<TweenScript<int>>(),
        reason: "An int signal should make an int move",
      );
      expect(
        Signal<Color?>.constant(Colors.red)(Colors.blue, 1.seconds),
        isA<TweenScript<Color?>>(),
        reason: "A color signal should make a color move",
      );
    });
  });

  group("Animation progress", () {
    test("shows the begin value the moment it starts", () {
      signals.set(signal, 5.0);
      final play = playAt(start, signal(1, 1.seconds, from: 0));

      expect(
        signals.read(signal),
        0,
        reason: "The first frame should be there without another tick",
      );
      expect(play.status, ScriptStatus.running, reason: "It has time to go");
    });

    test("moves from begin to end", () {
      final play = playAt(start, signal(1, 1.seconds, from: 0));

      expect(signals.read(signal), 0, reason: "It should start at its begin");
      expect(
        valueAt(signal, start + 500.ms),
        closeTo(0.5, 0.1),
        reason: "It should be about halfway at half its time",
      );
      expect(play.status, ScriptStatus.running, reason: "It is not done yet");
      expect(
        valueAt(signal, start + 1.seconds),
        1,
        reason: "It should end at its target",
      );
      expect(
        play.status,
        ScriptStatus.finished,
        reason: "It should finish on reaching its end",
      );
    });

    test("applies its curve", () {
      playAt(start, signal(1, 1.seconds, from: 0, curve: Curves.linear));

      expect(signals.read(signal), 0, reason: "Linear should start at begin");
      expect(
        valueAt(signal, start + 500.ms),
        0.5,
        reason: "Linear should be exactly halfway at half its time",
      );
      expect(
        valueAt(signal, start + 1.seconds),
        1,
        reason: "Linear should end at its target",
      );
    });

    test("jumps to its end when it takes no time", () {
      final play = playAt(Duration.zero, signal(1, Duration.zero, from: 0));

      expect(signals.read(signal), 1, reason: "It should write its end value");
      expect(
        play.status,
        ScriptStatus.finished,
        reason: "It should be done without another tick",
      );
    });

    test("stays within its ends outside its time", () {
      playAt(start, signal(1, 1.seconds, from: 0));
      expect(signals.read(signal), 0, reason: "It should start at its begin");

      player.seek(start - 100.ms);
      expect(
        signals.read(signal),
        0,
        reason: "Before its start the signal should not lie past its begin",
      );

      expect(
        valueAt(signal, start + 2.seconds),
        1,
        reason: "After its time it should rest at its end",
      );
    });

    test("ends at its target when a tick lands past its end", () {
      final play = playAt(start, signal(1, 1.seconds, from: 0));

      expect(
        valueAt(signal, start + 1001.ms),
        1,
        reason: "The last frame should show the end value",
      );
      expect(play.status, ScriptStatus.finished, reason: "Its time is over");
    });
  });

  group("Data types", () {
    test("moves whole numbers", () {
      final count = Signal.constant(0);
      playAt(start, count(20, 1.seconds, from: 10));

      expect(signals.read(count), 10, reason: "It should start at its begin");
      expect(
        valueAt(count, start + 500.ms),
        closeTo(15, 1),
        reason: "It should be about halfway at half its time",
      );
      expect(
        valueAt(count, start + 1.seconds),
        20,
        reason: "It should end at its target",
      );
    });

    test("moves colors with a tween of their own", () {
      final color = Signal<Color?>.constant(Colors.green);
      playAt(
        start,
        color(
          Colors.blue,
          1.seconds,
          from: Colors.red,
          builder: (begin, end) => ColorTween(begin: begin, end: end),
        ),
      );

      expect(signals.read(color), Colors.red, reason: "It should start at red");
      expect(
        valueAt(color, start + 1.seconds),
        Colors.blue,
        reason: "It should end at blue",
      );
    });

    test("moves offsets", () {
      final offset = Signal.constant(const Offset(7, 7));
      playAt(
        start,
        offset(const Offset(100, 50), 1.seconds, from: Offset.zero),
      );

      expect(signals.read(offset), Offset.zero, reason: "It should start at 0");
      final halfway = valueAt(offset, start + 500.ms);
      expect(halfway.dx, closeTo(50, 5), reason: "x should be about halfway");
      expect(halfway.dy, closeTo(25, 5), reason: "y should be about halfway");
      expect(
        valueAt(offset, start + 1.seconds),
        const Offset(100, 50),
        reason: "It should end at its target",
      );
    });
  });

  group("Curves", () {
    test("ease in starts slow and speeds up", () {
      playAt(start, signal(1, 1.seconds, from: 0, curve: Curves.easeIn));

      expect(
        valueAt(signal, start + 250.ms),
        lessThan(0.25),
        reason: "Ease in should be behind at a quarter of its time",
      );
      expect(
        valueAt(signal, start + 750.ms),
        greaterThan(0.4),
        reason: "Ease in should catch up towards its end",
      );
    });

    test("bounce follows its curve near the end", () {
      playAt(start, signal(1, 1.seconds, from: 0, curve: Curves.bounceOut));

      expect(
        valueAt(signal, start + 900.ms),
        closeTo(Curves.bounceOut.transform(0.9), 1e-9),
        reason: "The bounce should be where its curve is",
      );
    });

    test("custom curves are followed", () {
      const curve = Cubic(0.25, 0.1, 0.25, 1.0);
      playAt(start, signal(1, 1.seconds, from: 0, curve: curve));

      expect(signals.read(signal), 0, reason: "It should start at its begin");
      expect(
        valueAt(signal, start + 500.ms),
        closeTo(0.8, 0.1),
        reason: "The value should be bent by the curve",
      );
    });
  });

  group("Edge cases", () {
    test("moves between negative values", () {
      playAt(start, signal(-5, 1.seconds, from: -10));

      expect(signals.read(signal), -10, reason: "It should start at its begin");
      expect(
        valueAt(signal, start + 500.ms),
        closeTo(-7.5, 0.5),
        reason: "It should be about halfway at half its time",
      );
      expect(
        valueAt(signal, start + 1.seconds),
        -5,
        reason: "It should end at its target",
      );
    });

    test("moves down", () {
      playAt(start, signal(0, 1.seconds, from: 1));

      expect(signals.read(signal), 1, reason: "It should start at the top");
      expect(
        valueAt(signal, start + 500.ms),
        closeTo(0.5, 0.1),
        reason: "It should be about halfway at half its time",
      );
      expect(
        valueAt(signal, start + 1.seconds),
        0,
        reason: "It should end at the bottom",
      );
    });

    test("lasts a single microsecond", () {
      final play = playAt(start, signal(1, 1.microseconds, from: 0));

      expect(play.status, ScriptStatus.running, reason: "Its time is to come");
      expect(
        valueAt(signal, start + 2.microseconds),
        1,
        reason: "It should be at its end right after",
      );
      expect(play.status, ScriptStatus.finished, reason: "Its time is over");
    });

    test("lasts a whole day", () {
      playAt(start, signal(1, 1.days, from: 0));

      expect(signals.read(signal), 0, reason: "It should start at its begin");
      expect(
        valueAt(signal, start + 12.hours),
        closeTo(0.5, 0.1),
        reason: "It should be about halfway after half a day",
      );
      expect(
        valueAt(signal, start + 1.days),
        1,
        reason: "It should end at its target after a day",
      );
    });

    test("stays put between equal ends", () {
      playAt(start, signal(0.5, 1.seconds, from: 0.5));

      for (final time in [Duration.zero, 500.ms, 1.seconds]) {
        expect(
          valueAt(signal, start + time),
          0.5,
          reason: "The value should not change $time in",
        );
      }
    });
  });

  group("Time", () {
    test("counts from the moment it starts", () {
      playAt(100.ms, signal(1, 1.seconds, from: 0));

      expect(
        valueAt(signal, 600.ms),
        closeTo(0.5, 0.1),
        reason: "It should be halfway 500 ms after its start",
      );
    });

    test("keeps its start when that is at zero", () {
      playAt(Duration.zero, signal(1, 1.seconds, from: 0));

      expect(
        valueAt(signal, 500.ms),
        closeTo(Curves.easeInOutCubic.transform(0.5), 0.001),
        reason: "It should not start over on the tick after zero",
      );
    });

    test("follows a seek back", () {
      playAt(start, signal(1, 1.seconds, from: 0));
      expect(
        valueAt(signal, start + 500.ms),
        closeTo(0.5, 0.1),
        reason: "It should be about halfway first",
      );

      player.seek(start + 200.ms);
      expect(
        signals.read(signal),
        closeTo(Curves.easeInOutCubic.transform(0.2), 1e-9),
        reason: "It should be where it was at that time",
      );
    });

    test("is back at its begin after a seek to its start", () {
      playAt(start, signal(1, 1.seconds, from: 0));
      player
        ..advance(start + 500.ms)
        ..seek(start);

      expect(
        signals.read(signal),
        0,
        reason: "At its start it should show its begin value again",
      );
    });
  });

  test("moves of different signals do not touch each other", () {
    final other = Signal.constant(0.0);
    playAt(Duration.zero, signal(1, 1.seconds, from: 0, curve: Curves.linear));
    playAt(Duration.zero, other(10, 1.seconds, from: 0, curve: Curves.linear));
    player.advance(500.ms);

    expect(
      [signals.read(signal), signals.read(other)],
      [0.5, 5],
      reason: "Each move should write its own signal only",
    );
  });

  group("Timing in a sequence", () {
    Script tween(double begin, double end) =>
        signal(end, 500.ms, from: begin, curve: Curves.linear);

    test("starts the next segment when the previous one ended", () {
      player.play(sequence([tween(0, 1), tween(1, 2)]));

      expect(
        valueAt(signal, 500.ms),
        closeTo(1.0, 0.001),
        reason: "The first segment should reach its end",
      );
      expect(
        valueAt(signal, 600.ms),
        closeTo(1.2, 0.001),
        reason:
            "The second segment should start at 500 ms, not on the tick it "
            "was first looked at",
      );
    });

    test("ends at the exact moment its last segment does", () {
      final after = Signal.constant(0.0);
      final play = player.play(sequence([tween(0, 1), tween(1, 2)]));
      player.play(
        sequence([
          tween(0, 1),
          tween(1, 2),
          after(1, 1.seconds, curve: Curves.linear),
        ]),
      );
      for (final time in [500, 600, 1100]) {
        player.advance(time.ms);
      }

      expect(
        play.status,
        ScriptStatus.finished,
        reason: "Both segments are done after one second",
      );
      expect(
        signals.read(after),
        closeTo(0.1, 1e-9),
        reason: "What follows should start at one second, not at 1100 ms",
      );
    });

    test("starts a delayed segment at the exact end of the delay", () {
      player.play(tween(0, 1).delayed(300.ms));

      expect(
        valueAt(signal, 400.ms),
        closeTo(0.2, 0.001),
        reason: "The tween should have started at 300 ms",
      );
    });
  });
}
