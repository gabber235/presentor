import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/style.dart";
import "package:starlink/sky/flight.dart";
import "package:starlink/sky/flight_art.dart";
import "package:starlink/sky/tile_planet.dart";
import "package:starlink/sky/title_controls.dart";
import "package:starlink/sky/title_planet.dart";
import "package:starlink/slides/title_slide.dart";
import "package:starlink/sounds.dart";

/// Seconds of scene time, which every drifting and flowing part follows.
final flightTime = ClockSignal(debugLabel: "flight_time");

/// How far each part of the scene has come in, from 0 to 1.
final flightPlane = Signal.constant(0.0, debugLabel: "flight_plane");
final flightSatellite = Signal.constant(0.0, debugLabel: "flight_satellite");
final flightGlow = Signal.constant(0.0, debugLabel: "flight_glow");
final flightUplink = Signal.constant(0.0, debugLabel: "flight_uplink");
final flightDownlink = Signal.constant(0.0, debugLabel: "flight_downlink");
final flightInternet = Signal.constant(0.0, debugLabel: "flight_internet");
final flightZoom = Signal.constant(0.0, debugLabel: "flight_zoom");
final flightHouse = Signal.constant(0.0, debugLabel: "flight_house");
final flightShip = Signal.constant(0.0, debugLabel: "flight_ship");
final flightOffice = Signal.constant(0.0, debugLabel: "flight_office");
final flightFleet = Signal.constant(0.0, debugLabel: "flight_fleet");
final flightFocus = Signal.constant(0.0, debugLabel: "flight_focus");
final flightApproach = Signal.constant(0.0, debugLabel: "flight_approach");

/// How far the camera has dived from the title's planet into this scene's
/// earth, from 0 (the title as it was left) to 1 (this scene's view).
final flightDive = Signal.constant(1.0, debugLabel: "flight_dive");

/// Scene 2: Starlink Wi-Fi on a Korean Air flight, then the wider network,
/// ending on the home dish the paper measured.
class FlightSlide extends Slide {
  const FlightSlide();

  @override
  String get id => "FlightSlide";

  @override
  String get label => "Starlink on Korean Air";

  /// Its loops play on between clicks while the presenter talks.
  @override
  bool get movesWhileWaiting => true;

  @override
  bool get hasFooter => false;

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("free_wifi", (ref) sync* {
      ref.plan(const Duration(seconds: 9));
      ref.say(
        "Since September, Korean Air flights have been getting free Wi-Fi from Starlink.",
      );
      ref.set(flightTime.speed, 1.0);

      ref.set(flightDive, 0.0);
      yield ref.beat(
        "approach_plane",
        3400.ms,
        (time) => [
          flightDive(1, time * (24 / 34), curve: Curves.linear),
          flightPlane(
            1,
            time * (24 / 34),
            curve: Curves.easeInOutCubic,
          ).delayed(time * (10 / 34)),
        ].all(),
        marks: {"plane": 10 / 34},
      );
      // The title's planet kept turning while the camera dived into it.
      ref.set(skyTime.speed, 0.0);
    });

    yield ref.stage("satellite", (ref) sync* {
      ref.plan(const Duration(seconds: 8));
      ref.say("That Wi-Fi comes from a satellite about 500 kilometres up.");

      yield ref.beat(
        "reveal",
        1800.ms,
        (time) => [
          flightSatellite(1, time, curve: Curves.easeOutCubic),
          flightGlow(1, time * (5 / 18), curve: Curves.easeOut),
        ].all(),
        marks: const {"fastest": .15},
        sounds: [Sounds.whoosh.at("fastest")],
      );
      yield ref.beat(
        "uplink",
        600.ms,
        (time) => flightUplink(1, time, curve: Curves.easeOut),
        sounds: const [Sounds.linkUp],
      );
    });

    yield ref.stage("ground_station", (ref) sync* {
      ref.plan(const Duration(seconds: 10));
      ref.say(
        "The satellite relays your traffic down to a ground station, and from there out to the Internet.",
      );

      yield ref.beat(
        "downlink",
        700.ms,
        (time) => flightDownlink(1, time, curve: Curves.easeOut),
        sounds: const [Sounds.linkDown],
      );
      yield ref.beat(
        "internet",
        600.ms,
        (time) => flightInternet(1, time, curve: Curves.easeOut),
        marks: const {"starts": .02},
        sounds: [Sounds.cloud.at("starts")],
      );
    });

    yield ref.stage("subscribers", (ref) sync* {
      ref.plan(const Duration(seconds: 13));
      ref.say(
        "That same network serves over 13 million subscribers: homes, ships, and, starting this year, emergency links for Kepco, Korea's power company.",
      );

      yield ref.beat(
        "fleet",
        2.seconds,
        (time) => [
          flightZoom(1, time * .8, curve: Curves.easeInOutCubic),
          flightFleet(1, time, curve: Curves.easeOutCubic),
        ].all(),
        marks: const {"fastest": .4},
        sounds: [Sounds.whoosh.at("fastest")],
      );
      for (final (name, part, sound) in [
        ("house", flightHouse, Sounds.house),
        ("ship", flightShip, Sounds.ship),
        ("office", flightOffice, Sounds.office),
      ]) {
        yield ref.beat(
          name,
          600.ms,
          (time) => part(1, time, curve: Curves.easeOut),
          marks: const {"lands": .3},
          sounds: [sound.at("lands")],
        );
      }
    });

    yield ref.stage("home_dishes", (ref) sync* {
      ref.plan(const Duration(seconds: 8));
      ref.say(
        "The paper measured dishes at people's homes. It's the same network, just a different dish.",
      );

      yield ref.beat(
        "focus",
        800.ms,
        (time) => flightFocus(1, time, curve: Curves.easeInOut),
        marks: const {"lit": .5},
        sounds: [Sounds.click.at("lit")],
      );
      // The house's whole path to the Internet stays lit while the rest
      // fades. The view keeps drifting towards the house, so the click lands right
      // in the next scene.
      yield fork(
        ref.loop("approach", (ref) sync* {
          yield flightApproach(1, 14.seconds, curve: Curves.easeInOutSine);
        }, times: 1),
      );
    });
  }

  @override
  Widget build(BuildContext context) => const _Flight();
}

class _Flight extends ConsumerWidget {
  const _Flight();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slide = context.slide;
    final dive = ref.watch(flightDive);
    final painter = CustomPaint(
      size: Size.infinite,
      painter: _FlightPainter(
        look: SkyLook.of(context),
        label: slide.label.copyWith(
          color: slide.shape(0),
          letterSpacing: 1.6,
          fontWeight: FontWeight.w700,
        ),
        body: slide.body.copyWith(fontWeight: FontWeight.w700),
        time: ref.watch(flightTime),
        plane: ref.watch(flightPlane),
        satellite: ref.watch(flightSatellite),
        glow: ref.watch(flightGlow),
        uplink: ref.watch(flightUplink),
        downlink: ref.watch(flightDownlink),
        internet: ref.watch(flightInternet),
        zoom: ref.watch(flightZoom),
        house: ref.watch(flightHouse),
        ship: ref.watch(flightShip),
        office: ref.watch(flightOffice),
        fleet: ref.watch(flightFleet),
        focus: ref.watch(flightFocus),
        approach: ref.watch(flightApproach),
        dive: dive,
        skyTime: ref.watch(skyTime) + ref.watch(skyStart),
        sun: titleSun(ref),
      ),
    );
    final lift = Curves.easeInCubic.transform(_part(dive, 0, 0.4));
    if (lift >= 1) return painter;
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = constraints.maxWidth / skyCanvas.width;
        final place = ref.watch(titlePlace);
        return Stack(
          children: [
            Positioned.fill(child: painter),
            Positioned(
              left: place.dx * scale,
              top: (place.dy - 90 * lift) * scale,
              width: (textRight - 134) * scale,
              child: Opacity(opacity: 1 - lift, child: const TitleWords()),
            ),
          ],
        );
      },
    );
  }
}

/// How far [t] is through the part of a move from [from] to [to], 0 to 1.
double _part(double t, double from, double to) =>
    ((t - from) / (to - from)).clamp(0.0, 1.0);

/// The camera of the dive: where a sky canvas point shows on screen while
/// the view swoops from the title's planet down to this scene's horizon.
///
/// The title's planet is this scene's earth seen from far away: one
/// similarity maps the one onto the other, so the dive starts on the frame
/// the title left and ends on this scene's own view. The top of the earth
/// travels from the top of the title's planet to its place on the horizon
/// while the scale grows evenly in steps of zoom.
({Offset anchor, Offset at, double scale}) diveCamera(double dive) {
  final t = Curves.easeInOutCubic.transform(dive);
  final far = planetRadius / earthRadius;
  final top = earthCenter - const Offset(0, earthRadius);
  return (
    anchor: top,
    at: Offset.lerp(planetCenter - const Offset(0, planetRadius), top, t)!,
    scale: math.pow(far, 1 - t).toDouble(),
  );
}

class _FlightPainter extends CustomPainter {
  _FlightPainter({
    required this.look,
    required this.label,
    required this.body,
    required this.time,
    required this.plane,
    required this.satellite,
    required this.glow,
    required this.uplink,
    required this.downlink,
    required this.internet,
    required this.zoom,
    required this.house,
    required this.ship,
    required this.office,
    required this.fleet,
    required this.focus,
    required this.approach,
    required this.dive,
    required this.skyTime,
    required this.sun,
  });

  final SkyLook look;
  final TextStyle label;
  final TextStyle body;
  final double time;
  final double plane;
  final double satellite;
  final double glow;
  final double uplink;
  final double downlink;
  final double internet;
  final double zoom;
  final double house;
  final double ship;
  final double office;
  final double fleet;
  final double focus;
  final double approach;
  final double dive;
  final double skyTime;
  final TitleSun? sun;

  /// How visible the parts off the house's path to the Internet stay once
  /// the house is in focus.
  double get _others => 1 - 0.75 * focus;

  @override
  void paint(Canvas canvas, Size size) {
    final screen = size.width / skyCanvas.width;
    canvas
      ..save()
      ..scale(screen)
      ..drawSky(Offset.zero & skyCanvas, look);
    final (sceneCentre, sceneScale) = cameraAt(zoom, approach);
    var (centre, scale) = (sceneCentre, sceneScale);
    // Only the backdrop dives: the plane and satellite keep this scene's
    // camera, so they never show from where they wait off screen.
    if (dive < 1) {
      final camera = diveCamera(dive);
      scale = camera.scale;
      centre =
          camera.anchor + (skyCanvas.center(Offset.zero) - camera.at) / scale;
    }
    canvas.save();
    _aim(canvas, centre, scale);
    final view = Rect.fromCenter(
      center: centre,
      width: skyCanvas.width / scale,
      height: skyCanvas.height / scale,
    );
    // The title's coarse tiles hand over to this scene's finer ones on the
    // way down.
    final handover = Curves.easeInOut.transform(_part(dive, 0.3, 0.75));
    final art = FlightArt(look, time: time, screen: screen);
    canvas.drawFaded(handover, () => art.clouds(canvas, view));
    if (handover < 1) _title(canvas, view, 1 - handover);
    canvas.drawFaded(handover, () => art.earth(canvas, view));
    if (dive < 1) {
      canvas
        ..restore()
        ..save();
      _aim(canvas, sceneCentre, sceneScale);
    }
    final up = satelliteAt(satellite, time);
    final (planeCentre, tilt) = planeAt(plane, time);
    final dish = planeDish(planeCentre, tilt);

    art
      ..standing(canvas, stationTurn, downlink, art.station)
      ..standing(canvas, officeTurn, office * _others, art.office)
      ..standing(canvas, houseTurn, house, art.house)
      ..standing(
        canvas,
        shipTurn,
        ship * _others,
        art.ship,
        bob: math.sin(time * 1.4) * 3,
      )
      ..beam(canvas, dish, up, uplink, _others)
      ..beam(canvas, up, stationDish, downlink, 1);
    final (left, right) = fleetAt(fleet, time);
    if (fleet > 0) {
      canvas.drawLine(
        left,
        up,
        Paint()
          ..color = look.ink.withValues(alpha: 0.25 * fleet)
          ..strokeWidth = 3,
      );
    }
    art
      ..beam(canvas, right, stationDish, fleet, _others)
      ..beam(canvas, houseDish, left, house, 1)
      ..beam(canvas, shipDish, left, ship, _others)
      ..beam(canvas, officeDish, up, office, _others)
      ..internet(canvas, internet, internet, body)
      ..satellite(canvas, up);
    if (fleet > 0) {
      art
        ..satellite(canvas, left)
        ..satellite(canvas, right, _others);
    }
    art.plane(
      canvas,
      planeCentre,
      tilt,
      dish,
      alpha: _others,
      glow: glow,
      arrival: plane,
      label: label,
    );
    _ring(canvas);
    canvas
      ..restore()
      ..restore();
  }

  /// Points the camera at [centre] in sky canvas units, zoomed by [scale].
  void _aim(Canvas canvas, Offset centre, double scale) => canvas
    ..translate(skyCanvas.width / 2, skyCanvas.height / 2)
    ..scale(scale)
    ..translate(-centre.dx, -centre.dy);

  /// The title's world, mapped onto this scene's earth, at [alpha]; the
  /// parts around its planet fade first.
  void _title(Canvas canvas, Rect view, double alpha) {
    final grow = earthRadius / planetRadius;
    final title = TitlePlanetPainter(
      time: skyTime,
      look: look,
      sun: sun,
      extras: 1 - Curves.easeOut.transform(_part(dive, 0, 0.35)),
    );
    canvas.drawFaded(alpha, () {
      canvas
        ..save()
        ..translate(earthCenter.dx, earthCenter.dy)
        ..scale(grow)
        ..translate(-planetCenter.dx, -planetCenter.dy);
      title.drawWorld(
        canvas,
        Rect.fromLTRB(
          planetCenter.dx + (view.left - earthCenter.dx) / grow,
          planetCenter.dy + (view.top - earthCenter.dy) / grow,
          planetCenter.dx + (view.right - earthCenter.dx) / grow,
          planetCenter.dy + (view.bottom - earthCenter.dy) / grow,
        ),
      );
      canvas.restore();
    });
  }

  void _ring(Canvas canvas) {
    if (focus <= 0) return;
    canvas.drawCircle(
      houseDish,
      22 + 18 * focus,
      Paint()
        ..color = look.shapes[3].withValues(alpha: focus)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6,
    );
  }

  @override
  bool shouldRepaint(_FlightPainter old) =>
      old.time != time ||
      old.plane != plane ||
      old.satellite != satellite ||
      old.glow != glow ||
      old.uplink != uplink ||
      old.downlink != downlink ||
      old.internet != internet ||
      old.zoom != zoom ||
      old.house != house ||
      old.ship != ship ||
      old.office != office ||
      old.fleet != fleet ||
      old.focus != focus ||
      old.approach != approach ||
      old.dive != dive ||
      old.skyTime != skyTime ||
      old.sun != sun ||
      old.look != look;
}
