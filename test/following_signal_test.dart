import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

void main() {
  final day = Knob.number("day", 5);
  final night = Knob.number("night", 1);
  final isDay = Signal.constant(true, debugLabel: "is day");
  final light = Signal.derived(
    (signals) => signals.read(isDay) ? signals.read(day) : signals.read(night),
    initialValue: 0.0,
  );
  final room = Signal.derived(
    (signals) => signals.read(light) / 2,
    initialValue: 0.0,
  );

  test("a signal follows only what it is worked out from now", () {
    final signals = Signals()..read(room);
    expect(
      (signals.isFollowing(room, day), signals.isFollowing(room, night)),
      (true, false),
      reason: "By day the room is lit by the day, through the light",
    );
    signals
      ..set(isDay, false)
      ..tick()
      ..read(room);
    expect(
      (signals.isFollowing(room, day), signals.isFollowing(room, night)),
      (false, true),
      reason: "At night it no longer is",
    );
    expect(
      signals.isFollowing(day, day),
      isFalse,
      reason: "A signal does not follow itself",
    );
  });
}
