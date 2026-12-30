import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";

import "camera.dart";
import "night.dart";
import "score.dart";
import "stock.dart";

/// Seconds since the first click, for what keeps moving while it waits.
final breathing = ClockSignal(debugLabel: "breathing");

final _spotted = Stretch(
  "a light",
  3,
  17.6,
  "One night in December 1978, Jay Prochnow spotted what might have been a "
      "ship in the South Pacific. He was nearly out of fuel, and if he could "
      "land his plane in the sea alongside it, somebody might pick him up.",
  marks: const {
    "the light is gone": 5.4,
    "the light is back": 8.1,
    "at the fuel gauges": 11.8,
    "over the side": 16.4,
  },
  opens: (ref) => ref.set(breathing.speed, 1.0),
);

/// Every stretch of the film, by the slide it belongs to.
final chapters = <String, List<Stretch>>{
  "A point of light": [Stretch("still", 0, 3, ""), _spotted],
};

final story = Story([for (final chapter in chapters.values) ...chapter]);

final _moment = Signal.derived(
  (signals) => Moment(story.now(signals.read), signals.read(breathing)),
  initialValue: const Moment(3, 0),
  debugLabel: "moment",
);

/// The night around the pilot, seen by the one camera of the film.
final night = Space(
  "night",
  light: nightLight,
  follows: Signal.derived(
    (signals) {
      final at = signals.read(_moment);
      final (x, y, z) = at.shake;
      return path.at(at.now, held: at.clock).shifted(x, y, z);
    },
    initialValue: path.from,
    debugLabel: "camera",
  ),
  loads: Stock.read,
  behind: (read) => read(_moment).outside,
  within: const ((380, -200, -30), (1540, 1340, 1350)),
);
