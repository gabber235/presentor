import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";

final seconds = Signal.constant(0.0);

final flight = ShotPath(const Shot.at(960, 540, height: 900), const [
  ShotLeg(0, 6, Shot.at(500, 300, height: 200, tilt: 40), id: "door"),
]);

final camera = room.pathKnob("camera", flight);

final Space room = Space(
  "room",
  follows: Signal.derived(
    (signals) => flight.edited(signals.read(camera)).at(signals.read(seconds)),
    initialValue: flight.from,
  ),
);
