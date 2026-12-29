import "chart.dart";
import "flight.dart";
import "path.dart";
import "score.dart";
import "sheet.dart";
import "space.dart";
import "view.dart";

/// Where the paper on the knee lies on the sea.
final sheetSea = Sheet.onSea(
  port,
  course,
  Flight.plotted - lineStart * sheetScale,
);

/// Where the pencil starts and stops on the paper, up from its middle.
const lineStart = -.045;
const lineEnd = .172;

/// The one camera of the film. It is one path from the first picture to the
/// last: out of the night, around the planes, over the chart, down to the paper
/// and up to the needle. What it sees changes on the way; the path does not
/// know.
class Camera {
  const Camera(this.at);

  final Moment at;

  static Aim Function(double) _inCabin(View view, double far) {
    final aim = Aim.of(view, far);
    return (now) => aim.outside(Flight(now).together);
  }

  static Aim Function(double) _overChart(Aim aim) =>
      (_) => aim;

  static Aim Function(double) _withChart(View view, double far) =>
      _overChart(Aim.of(Sheet.toSea(view, sheetSea, course), far * sheetScale));

  static Aim Function(double) _withHim(
    double far,
    double aside,
    double tilt,
    double field, {
    double above = 0,
  }) =>
      (now) => Aim.from(
        Flight(now).alone + V3(0, 0, above),
        far,
        course + aside,
        tilt,
        field,
      );

  /// The seat of the pilot at night, from which its picture was traced.
  static const seat = V3(-.085, -1.0, 1.05);

  static const _still = View(seat, -19.2, 5.7, 40);
  static const _searching = View(V3(-.05, -.985, 1.055), -13.5, 1.6, 38);
  static const _gauge = View(V3(.17, -.86, .84), 15.5, -31.5, 21);
  static const _overSide = View(V3(-.30, -.76, .92), -20, -33, 46);
  static const _alongWing = View(V3(-.34, -.79, .91), -33, -20, 50);
  static const _onePoint = View(V3(-.07, -.94, 1.00), -11.5, .9, 32);
  static const _stars = View(V3(-.02, -.96, 1.06), -9, 5.4, 45);
  static const _towardsIt = View(V3(0, -.97, 1.05), -5.5, 1.5, 43);
  static const _besideSeat = View(V3(-1.75, -1.7, 1.28), -3, -13, 47);

  /// The place the picture of the wing was traced from.
  static const onWing = View(V3(-2.75, -.50, .86), 4, -74, 42);

  static const _seatByDay = View(V3(.085, -1.13, 1.00), .5, -25.5, 57);
  static const _atDial = View(V3(.150, -.955, .905), 0, -8.5, 33);

  static final toSeat = Leg(73.8, 8.6, _withChart(_seatByDay, .55));
  static final toDial = Leg(87.9, 7.2, _withChart(_atDial, .49));
  static final toWing = Leg(36.3, 4.7, _inCabin(onWing, .80));
  static final around = Leg(
    38.1,
    10.2,
    (now) => Aim.from(
      const V3(3.4, -3.2, .1),
      25,
      152,
      -19,
      37,
    ).outside(Flight(now).together),
  );
  static final beside = Leg(58.3, 5.5, _withHim(30, 26, -33, 42));

  static final path = CameraPath(_inCabin(_still, 1.6), [
    Leg(3.2, 6.6, _inCabin(_searching, 1.6)),
    Leg(7.5, 5.6, _inCabin(_gauge, .58)),
    Leg(11.6, 6.2, _inCabin(_overSide, 1.4)),
    Leg(14.6, 5.4, _inCabin(_alongWing, 1.4)),
    Leg(16.6, 7.2, _inCabin(_onePoint, 1.6)),
    Leg(23.4, 7.6, _inCabin(_stars, 1.6)),
    Leg(29.6, 6.2, _inCabin(_towardsIt, 1.8)),
    Leg(34.7, 4.4, _inCabin(_besideSeat, 1.8)),
    toWing,
    around,
    Leg(44.2, 10, _overChart(Aim.from(const V3(-1, -4, 0), 150, 345, -50, 38))),
    Leg(
      49.4,
      9.6,
      _overChart(Aim.from(const V3(-7, -11.5, 0), 68, 345, -54, 38)),
    ),
    beside,
    Leg(60.9, 7.6, _withHim(25, .4, -15, 40, above: 3.1)),
    Leg(
      68,
      10.6,
      _overChart(
        Aim.from(
          sheetSea.at(const V3(Sheet.line + .03, lineStart + .005, 0)),
          57,
          course,
          -84,
          40,
        ),
      ),
    ),
    toSeat,
    toDial,
  ]);

  /// The camera over the chart.
  View get over => path.at(at.now, at.clock);

  /// The camera in the plane that comes in first, as that plane sits in [now].
  Lens inPlane(Stance now) =>
      over.lens.inside(Flight(at.now).together).outside(now);

  /// The camera in the plane whose chart is on the knee.
  View get inside => Sheet.fromSea(over, sheetSea, course);

  /// How far the camera is from where the pilot sits at night.
  double get fromSeat =>
      (Flight(at.now).together.inside(over.eye) - seat).length;
}
