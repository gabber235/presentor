import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";

import "camera.dart";
import "day.dart";
import "directing.dart";
import "flight.dart";
import "knee.dart";
import "night.dart";
import "paper.dart";
import "score.dart";
import "space.dart";
import "stock.dart";

/// Seconds since the first click, for what keeps moving while it waits.
final breathing = ClockSignal(debugLabel: "breathing");

/// Seconds since the one plane set out alone.
final passing = ClockSignal(debugLabel: "passing");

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

final _aStar = Stretch(
  "a star",
  20.6,
  14,
  "All he could see was a light. Gordon Vette, the airline captain he’d been "
      "talking to on the radio, asked him to fly towards it and make quite "
      "sure it wasn’t a star.",
  marks: const {
    "only a light": 22.6,
    "the cloud opens": 25,
    "the plane leans": 28,
  },
);

final _twoAircraft = Stretch(
  "two aircraft",
  34.6,
  20.6,
  "Jay had flown for the US Navy and was delivering a crop duster from "
      "California to Australia. He’d flown as far as American Samoa with "
      "another pilot, but just after takeoff from there, the other plane had "
      "gone into the sea. Its pilot was rescued and Jay turned back.",
  marks: const {
    "over the wing": 39,
    "around them": 43,
    "over the island": 47.2,
    "the other is gone": 50.6,
    "turns back": 52,
  },
);

final _alone = Stretch(
  "alone",
  55.2,
  13.2,
  "When he set out again, he went alone, with fuel for twenty-two hours. He "
      "expected to reach Norfolk Island in fourteen.",
  marks: const {
    "leaves the island": 59,
    "the course ahead": 62,
    "the sea runs in": 66,
  },
  opens: (ref) => ref.set(passing.speed, 1.0),
);

final _onHisKnee = Stretch(
  "the knee",
  68.4,
  19.5,
  "Fourteen hours is a long time in a little Cessna built for spraying crops. "
      "There was no autopilot, so Jay had to balance the chart on his knee and "
      "plot his course with one hand while he flew the plane with the other.",
  marks: const {
    "at the line": 74,
    "on his knee": 78,
    "the pencil touches": 81.3,
    "the horizon tips": 84,
  },
);

final _theNeedle = Stretch(
  "the needle",
  87.9,
  9,
  "He picked up the radio beacon on Norfolk, and the needle on his instrument "
      "panel pointed straight ahead.",
  marks: const {"the needle turns": 91},
);

final _stillAhead = Stretch(
  "still ahead",
  96.9,
  11.3,
  "Half an hour after he should have arrived, it was still pointing straight "
      "ahead, and all he could see was water.",
  marks: const {"the day passes": 101.9, "only water": 105},
);

final _otherStations = Stretch(
  "other stations",
  108.2,
  9.2,
  "He tried a few other stations, then tuned back to Norfolk and got a "
      "completely different direction.",
  marks: const {
    "one station": 108.9,
    "another": 111.2,
    "Norfolk again": 113.6,
  },
);

final _cameLoose = Stretch(
  "came loose",
  117.4,
  10.6,
  "They’d find out later that the needle had come loose.",
  marks: const {"the shaft turns": 121.4, "the needle lets go": 123},
);

/// Every stretch of the film, by the slide it belongs to.
final chapters = <String, List<Stretch>>{
  "A point of light": [Stretch("still", 0, 3, ""), _spotted, _aStar],
  "Two aircraft": [_twoAircraft, _alone],
  "On his knee": [_onHisKnee, _theNeedle],
  "The needle": [_stillAhead, _otherStations, _cameLoose],
};

final story = Story([for (final chapter in chapters.values) ...chapter]);

/// Where the film is.
final moment = Signal.derived(
  (signals) => Moment(
    story.now(signals.read),
    signals.read(breathing),
    signals.read(passing),
  ),
  initialValue: const Moment(3, 0, 0),
  debugLabel: "moment",
);

/// All that is around the plane the film stays with, seen by the one camera of
/// the film. That plane stands still in it, and everything else moves.
final Space around = Space(
  "around the plane",
  follows: Signal.derived(
    (signals) {
      final at = signals.read(moment);
      final seen = path(
        at.now,
      ).edited(signals.read(camera)).at(at.now, held: at.clock);
      if (at.isOnKnee) return seen.relativeTo(at._seen(Paper.planeOnSea));
      if (at.isDay) return seen.relativeTo(at._seen(at.byDay));
      final (x, y, z) = at.shake;
      return seen.shifted(x, y, z);
    },
    initialValue: const Shot.page(),
    debugLabel: "camera",
  ),
  shines: Signal.derived(
    (signals) => signals.read(moment).light(signals.read),
    initialValue: nightLight,
    debugLabel: "light",
  ),
  loads: Stock.read,
  behind: (read) {
    final at = read(moment);
    final day = at.isDay ? at.daylight(read) : Daylight.code;
    final other = at.isDay ? read(otherPlane) : const Spot(0, 0);
    final dark = at.isDay ? nightLight : read(night);
    return (canvas, view) {
      canvas
        ..save()
        ..scale(view.size.width / 1920, view.size.height / 1080);
      if (at.isOnKnee) {
        at.outside(canvas, view.lens, day);
      } else if (at.isDay) {
        at.sea(canvas, view.lens.outside(at.byDay), day, other: other);
      } else {
        at.darkSea(canvas, view.lens, dark);
      }
      canvas.restore();
    };
  },
  front: (read) {
    final at = read(moment);
    final day = at.isOnKnee ? at.daylight(read) : Daylight.code;
    return (canvas, view) {
      if (!at.isOnKnee) return;
      canvas
        ..save()
        ..scale(view.size.width / 1920, view.size.height / 1080);
      at.onPaper(canvas, view.lens, day);
      canvas.restore();
    };
  },
  within: const ((380, -200, -30), (1540, 1340, 1350)),
);

extension on Moment {
  /// How a plane that hangs over the sea as [stance] does so in the frame that
  /// the camera goes along with, told from where the slide begins.
  Spot _seen(Stance stance) {
    final hangs = stance.within(Flight(now).frame).onSlide;
    final (x, y, z) = hangs.carry(-plane.x, -plane.y, 0);
    return hangs.copyWith(x: x, y: y, z: z);
  }
}

/// The plane that flies along, as the first one sees it.
final beside = Signal.derived(
  (signals) {
    final at = signals.read(moment);
    if (!at.isDay || at.now >= setsOut) return outOfSight;
    return at.second.within(at.byDay).onSlide.changed(signals.read(otherPlane));
  },
  initialValue: outOfSight,
  debugLabel: "beside",
);

/// Where a thing waits that is not in the picture yet: so far behind that no
/// light or shadow of it gets here.
const outOfSight = Spot(960, 4000000);

/// The place of what shows from the second [from] up to [until].
Signal<Spot> since(double from, Spot place, {double until = double.infinity}) =>
    Signal.derived((signals) {
      final now = signals.read(moment).now;
      return now < from || now >= until ? outOfSight : place;
    }, initialValue: outOfSight);
