import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";

const behind = Shot.at(960, 540, height: 900, turn: 200, tilt: 70);

final bumps = Signal.constant(0.0);

final chase = air.shotKnob("chase", behind);

final Space air = Space(
  "air",
  follows: Signal.derived(
    (signals) => signals.read(chase).shifted(0, 0, signals.read(bumps)),
    initialValue: behind,
  ),
);
