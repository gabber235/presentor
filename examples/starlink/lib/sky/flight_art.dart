import "dart:math" as math;
import "dart:ui" as ui;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/style.dart";
import "package:starlink/sky/flight.dart";
import "package:starlink/sky/tile_paint.dart";

/// Draws the world of scene 2, shared by every scene set in it: the
/// ground, clouds, the things that stand on it, the plane and the beams.
///
/// Everything is drawn in sky canvas units; [screen] is how many screen
/// pixels one unit takes, so text keeps the slide's type size.
class FlightArt {
  FlightArt(this.look, {required this.time, required this.screen});

  final SkyLook look;

  /// Seconds of scene time, which drifting and flowing parts follow.
  final double time;
  final double screen;

  /// The ground: a mosaic disc where hills are bigger, lighter dots and
  /// the sea's dots shimmer softly, drawn where [view] can see it.
  void earth(Canvas canvas, Rect view) => canvas.drawMosaic(
    center: earthCenter,
    radius: earthRadius,
    tile: earthTile,
    base: Color.lerp(
      Color.lerp(look.ocean, look.land, 0.5),
      Colors.black,
      look.dark ? 0.5 : 0.3,
    )!,
    visible: view,
    tileAt: (cell) {
      if (!isGroundLand(cell)) {
        final wave = tileWaveAt(cell, time);
        return (
          Color.lerp(look.ocean, Colors.white, 0.1 + 0.07 * wave)!,
          earthTile - 8,
        );
      }
      final height = elevation(cell);
      return (
        Color.lerp(look.land, Colors.white, 0.24 * height)!,
        8 + (earthTile - 12) * height,
      );
    },
  );

  /// A satellite of the scene, faded by [alpha], its panels in the
  /// palette's accent [color].
  void satellite(Canvas canvas, Offset at, [double alpha = 1, int color = 3]) =>
      canvas.drawSatellite(
        at,
        look.shapes[color].withValues(alpha: alpha),
        look.ink.withValues(alpha: alpha),
        scale: 1.6,
        turn: -0.12,
      );

  void clouds(Canvas canvas, Rect view) {
    final color = look.dark
        ? Color.lerp(look.skyTop, Colors.white, 0.14)!
        : Colors.white.withValues(alpha: 0.85);
    const span = 2600.0;
    for (final (index, (x, y, size)) in const [
      (0.0, 330.0, 46.0),
      (560.0, 640.0, 34.0),
      (1040.0, 400.0, 40.0),
      (1500.0, 700.0, 30.0),
      (1980.0, 300.0, 44.0),
    ].indexed) {
      final drift = (x - time * (16 + index * 2)) % span - 300;
      cloud(canvas, Offset(drift, y), size, color);
    }
  }

  /// A cloud of [size] centred near [at]: puffs drawn as one shape, so a
  /// translucent cloud stays even where its puffs meet and a word on it is
  /// written on the whole cloud.
  void cloud(Canvas canvas, Offset at, double size, Color color) {
    final puffs = Path();
    for (final (dx, dy, r) in const [
      (0.0, 0.0, 1.0),
      (-0.95, 0.3, 0.7),
      (0.95, 0.3, 0.75),
      (0.4, -0.45, 0.72),
    ]) {
      puffs.addOval(
        Rect.fromCircle(center: at + Offset(dx, dy) * size, radius: r * size),
      );
    }
    canvas.drawPath(puffs, Paint()..color = color);
  }

  /// Draws [draw] standing upright on the ground at [turn], faded by
  /// [alpha], lifted by [bob].
  void standing(
    Canvas canvas,
    double turn,
    double alpha,
    void Function(Canvas canvas, double alpha) draw, {
    double bob = 0,
  }) {
    if (alpha <= 0) return;
    final at = onEarth(turn, Offset(0, -bob));
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(turn);
    draw(canvas, alpha);
    canvas.restore();
  }

  Paint _fill(Color color, double alpha) =>
      Paint()..color = color.withValues(alpha: color.a * alpha);

  void house(Canvas canvas, double alpha) {
    canvas
      ..drawRRect(
        RRect.fromLTRBR(-52, -74, 52, 0, const Radius.circular(8)),
        _fill(look.ink, alpha),
      )
      ..drawPath(
        Path()
          ..moveTo(-66, -70)
          ..lineTo(0, -126)
          ..lineTo(66, -70)
          ..close(),
        _fill(look.shapes[4], alpha),
      )
      ..drawRRect(
        RRect.fromLTRBR(-34, -52, -12, -30, const Radius.circular(4)),
        _fill(look.beam, alpha),
      )
      ..drawRRect(
        RRect.fromLTRBR(10, -40, 32, 0, const Radius.circular(4)),
        _fill(look.shapes[0], alpha),
      );
    dish(canvas, const Offset(34, -112), alpha);
  }

  /// A colour that stays dark in either theme.
  Color get _deep => look.dark ? look.skyTop : look.ink;

  /// A colour that stays light in either theme.
  Color get _bright => look.dark ? look.ink : Colors.white;

  /// A cargo ship with tile containers in the slide colours and its
  /// bridge, with the dish, at the stern.
  void ship(Canvas canvas, double alpha) {
    final faded = alpha;
    canvas
      ..drawPath(
        Path()
          ..moveTo(-112, 4)
          ..lineTo(128, 4)
          ..lineTo(108, 18)
          ..lineTo(-100, 18)
          ..close(),
        _fill(look.shapes[4], faded),
      )
      ..drawPath(
        Path()
          ..moveTo(-120, -22)
          ..lineTo(140, -22)
          ..quadraticBezierTo(132, 0, 128, 6)
          ..lineTo(-112, 6)
          ..quadraticBezierTo(-118, -6, -120, -22)
          ..close(),
        _fill(look.ink, faded),
      );
    var container = 0;
    for (var row = 0; row < 2; row++) {
      for (var column = 0; column < 6; column++) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(-60 + column * 30.0, -48 - row * 24.0, 27, 21),
            const Radius.circular(4),
          ),
          _fill(look.shapes[(container++ * 3 + row) % 5], faded),
        );
      }
    }
    canvas
      ..drawRRect(
        RRect.fromLTRBR(-108, -74, -70, -22, const Radius.circular(6)),
        _fill(_bright, faded),
      )
      ..drawRRect(
        RRect.fromLTRBR(-102, -66, -76, -57, const Radius.circular(3)),
        _fill(_deep, faded),
      )
      ..drawRRect(
        RRect.fromLTRBR(-96, -92, -88, -74, const Radius.circular(2)),
        _fill(look.ink, faded),
      );
    dish(canvas, const Offset(-80, -82), faded);
  }

  /// The power company's office: a tower with a lightning bolt sign.
  void office(Canvas canvas, double alpha) {
    final faded = alpha;
    canvas.drawRRect(
      RRect.fromLTRBR(-44, -156, 44, 0, const Radius.circular(8)),
      _fill(look.ink, faded),
    );
    final window = Color.lerp(look.ink, look.skyBottom, 0.35)!;
    for (var row = 0; row < 3; row++) {
      for (var column = 0; column < 3; column++) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(-32 + column * 24.0, -92 + row * 26.0, 16, 14),
            const Radius.circular(3),
          ),
          _fill(window, faded),
        );
      }
    }
    canvas.drawPath(
      Path()
        ..moveTo(6, -146)
        ..lineTo(-18, -114)
        ..lineTo(-2, -114)
        ..lineTo(-8, -98)
        ..lineTo(18, -128)
        ..lineTo(2, -128)
        ..close(),
      _fill(look.beam, faded),
    );
    dish(canvas, const Offset(30, -164), faded);
  }

  /// A ground station: one big dish on a pedestal, aimed at the sky, and
  /// a hut beside it.
  void station(Canvas canvas, double alpha) {
    final faded = alpha;
    final line = _fill(look.ink, faded)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final bowl = Rect.fromCenter(center: Offset.zero, width: 148, height: 60);
    canvas
      ..drawRRect(
        RRect.fromLTRBR(-90, -46, -26, 0, const Radius.circular(8)),
        _fill(look.ink, faded),
      )
      ..drawRRect(
        RRect.fromLTRBR(-78, -34, -62, -22, const Radius.circular(3)),
        _fill(look.beam, faded),
      )
      ..drawPath(
        Path()..addPolygon(const [
          Offset(-6, 0),
          Offset(6, -70),
          Offset(34, -70),
          Offset(46, 0),
        ], true),
        _fill(Color.lerp(look.ink, look.skyBottom, 0.3)!, faded),
      )
      ..save()
      ..translate(20, -92)
      ..rotate(-0.35)
      ..drawArc(bowl, 0, math.pi, true, _fill(_bright, faded))
      ..drawArc(bowl, 0, math.pi, true, line..strokeWidth = 6)
      ..drawPath(
        Path()
          ..moveTo(-40, 4)
          ..lineTo(0, -56)
          ..lineTo(40, 4),
        line..strokeWidth = 4,
      )
      ..drawCircle(const Offset(0, -58), 9, _fill(look.beam, faded))
      ..restore();
  }

  /// A small dish on a roof, at [at] in the thing's own frame.
  void dish(Canvas canvas, Offset at, double alpha) => canvas.drawTile(
    at,
    18,
    look.beam.withValues(alpha: alpha),
    shape: TileShape.circle,
  );

  void beam(
    Canvas canvas,
    Offset from,
    Offset to,
    double growth,
    double alpha,
  ) {
    if (growth <= 0) return;
    canvas.drawBeam(
      from,
      to,
      time,
      look.beam.withValues(alpha: growth.clamp(0, 1) * alpha),
      growth: growth,
    );
  }

  /// The dotted line from the ground station to the Internet cloud,
  /// grown to [growth], and the cloud with its word, faded by [alpha].
  void internet(Canvas canvas, double growth, double alpha, TextStyle body) {
    if (growth <= 0) return;
    canvas.drawBeam(
      stationDish,
      internetCloud,
      time,
      look.ink.withValues(alpha: 0.5 * alpha * growth.clamp(0, 1)),
      growth: growth,
      width: 4,
    );
    final puff = look.dark
        ? Color.lerp(look.skyTop, Colors.white, 0.22)!
        : Colors.white;
    cloud(canvas, internetCloud, 84, puff.withValues(alpha: alpha));
    text(
      canvas,
      "Internet",
      body.copyWith(color: look.ink.withValues(alpha: alpha)),
      internetCloud + const Offset(0, 8),
    );
  }

  /// A side view airliner: a light body with a blue belly line and tail,
  /// an engine under the near wing, and the Starlink radome on its roof,
  /// with its name above it once it is past 0.6 of its [arrival].
  ///
  /// Both renderers snap text to whole device pixels while they move
  /// shapes smoothly, so a name drawn on a bobbing plane would jitter
  /// against its body. The body and the name are therefore each drawn
  /// once into a picture at the device's resolution, kept while their look
  /// stays the same, and those pictures are moved to [centre], the body
  /// turned by [tilt], and faded as one by [alpha]. So a plane that tilts,
  /// fades or names itself as it arrives draws no picture again. Layout
  /// checks get the shapes themselves.
  void plane(
    Canvas canvas,
    Offset centre,
    double tilt,
    Offset dish, {
    required double alpha,
    required double glow,
    required double arrival,
    required TextStyle label,
    Offset labelAt = const Offset(0, -112),
  }) {
    if (alpha <= 0) return;
    final name = arrival > 0.6 ? ((arrival - 0.6) / 0.4).clamp(0.0, 1.0) : 0.0;
    if (canvas is InspectingCanvas) {
      canvas
        ..save()
        ..translate(centre.dx, centre.dy)
        ..save()
        ..rotate(tilt);
      _body(canvas, alpha);
      canvas.restore();
      _glow(canvas, dish - centre, glow, alpha);
      if (arrival > 0.6) _name(canvas, label, labelAt, alpha * name);
      canvas.restore();
      return;
    }
    final resolution = _resolution(canvas);
    void drawRaster(_PlaneRaster raster, double alpha) => canvas.drawImageRect(
      raster.image,
      Offset.zero & raster.size,
      raster.bounds,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Color.fromRGBO(0, 0, 0, alpha),
    );
    canvas
      ..save()
      ..translate(centre.dx, centre.dy)
      ..save()
      ..rotate(tilt);
    drawRaster(
      _PlaneRaster.of(
        (look, "body"),
        resolution: resolution,
        draw: (canvas) => _body(canvas, 1),
      ),
      alpha,
    );
    canvas.restore();
    _glow(canvas, dish - centre, glow, alpha);
    if (name > 0) {
      drawRaster(
        _PlaneRaster.of(
          (look, label, labelAt, screen),
          resolution: resolution,
          draw: (canvas) => _name(canvas, label, labelAt, 1),
        ),
        alpha * name,
      );
    }
    canvas.restore();
  }

  /// How many device pixels one unit of [canvas] takes.
  static double _resolution(Canvas canvas) {
    final transform = canvas.getTransform();
    final view = WidgetsBinding.instance.platformDispatcher.implicitView;
    return math.sqrt(
          transform[0] * transform[0] + transform[1] * transform[1],
        ) *
        (view?.devicePixelRatio ?? 1);
  }

  /// Draws the body of [plane] level around the origin, faded by [alpha],
  /// and returns the box that holds it.
  Rect _body(Canvas canvas, double alpha) {
    final blue = look.shapes[0];
    Path shape(List<(double, double)> points) =>
        Path()..addPolygon([for (final (x, y) in points) Offset(x, y)], true);
    final fuselage = Path()
      ..moveTo(-200, -12)
      ..quadraticBezierTo(-180, -30, -140, -30)
      ..lineTo(150, -30)
      ..cubicTo(196, -30, 214, -8, 214, 4)
      ..cubicTo(214, 18, 196, 28, 150, 28)
      ..lineTo(-120, 28)
      ..quadraticBezierTo(-176, 26, -200, -12)
      ..close();
    canvas
      ..drawPath(
        shape([(10, -6), (-30, -6), (-70, -46), (-52, -46)]),
        _fill(Color.lerp(blue, Colors.black, 0.25)!, alpha),
      )
      ..drawPath(
        shape([(-150, -14), (-196, -92), (-170, -92), (-100, -18)]),
        _fill(blue, alpha),
      )
      ..inspectAs("plane body")
      ..drawPath(fuselage, _fill(_bright, alpha))
      ..drawPath(
        fuselage,
        _fill(Colors.black, (look.dark ? 0.2 : 0.1) * alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      )
      ..save()
      ..clipPath(fuselage)
      ..drawRect(const Rect.fromLTRB(-220, 10, 220, 40), _fill(blue, alpha))
      ..restore();
    for (var window = 0; window < 13; window++) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(-110 + window * 20.0, -14, 10, 12),
          const Radius.circular(5),
        ),
        _fill(_deep, alpha * 0.85),
      );
    }
    canvas
      ..drawPath(
        Path()
          ..moveTo(176, -20)
          ..lineTo(198, -20)
          ..quadraticBezierTo(206, -14, 208, -8)
          ..lineTo(180, -8)
          ..close(),
        _fill(_deep, alpha),
      )
      ..drawPath(
        shape([(-150, -2), (-206, -10), (-196, 2), (-140, 6)]),
        _fill(blue, alpha),
      )
      ..drawPath(
        shape([(20, 8), (-30, 8), (-90, 62), (-66, 62)]),
        _fill(blue, alpha),
      )
      ..drawRRect(
        RRect.fromLTRBR(-24, 22, 32, 44, const Radius.circular(11)),
        _fill(_deep, alpha),
      )
      ..drawRRect(
        RRect.fromLTRBR(22, 24, 30, 42, const Radius.circular(4)),
        _fill(Color.lerp(_deep, Colors.white, 0.35)!, alpha),
      )
      ..drawArc(
        Rect.fromCenter(center: const Offset(40, -30), width: 52, height: 22),
        math.pi,
        math.pi,
        true,
        _fill(look.beam, alpha),
      );
    return const Rect.fromLTRB(-210, -96, 218, 66);
  }

  /// The glow of the plane's dish at [dish], as bright as [glow] says.
  void _glow(Canvas canvas, Offset dish, double glow, double alpha) {
    if (glow <= 0) return;
    canvas.drawCircle(
      dish,
      18 + 22 * glow,
      _fill(look.beam, 0.3 * glow * alpha),
    );
  }

  /// The plane's name at [labelAt], faded by [alpha], and the box it takes.
  Rect _name(Canvas canvas, TextStyle label, Offset labelAt, double alpha) {
    canvas.inspectAs("plane name");
    return text(
      canvas,
      "KOREAN AIR",
      label.copyWith(color: label.color!.withValues(alpha: alpha)),
      labelAt,
    );
  }

  /// The path of every seat's stream: one link from [from] down into the
  /// radome at [radome], then each seat's own short arc over the roof to
  /// its window, for a level plane centred on [plane] and drawn [scale]
  /// times its own size, all in screen units. One path per seat, from the
  /// front of the plane to the back.
  static List<Path> seatPaths({
    required Offset from,
    required Offset radome,
    required Offset plane,
    required double scale,
  }) => [
    for (var seat = 0; seat < 13; seat++)
      _seatPath(from, radome, plane + Offset(-105 + seat * 20.0, -14) * scale),
  ];

  static Path _seatPath(Offset from, Offset radome, Offset window) => Path()
    ..moveTo(from.dx, from.dy)
    ..cubicTo(
      from.dx + 70,
      from.dy,
      radome.dx,
      radome.dy - 220,
      radome.dx,
      radome.dy,
    )
    ..quadraticBezierTo(
      (radome.dx + window.dx) / 2,
      radome.dy - 110,
      window.dx,
      window.dy,
    );

  /// The radius of a dot that flows along a stream.
  static const _seatDot = 7.0;

  /// The box that holds everything [seatStreams] draws along [paths]: the
  /// paths with room for a dot all around.
  static Rect seatStreamsBounds(List<Path> paths) => paths
      .map((path) => path.getBounds())
      .reduce((all, bounds) => all.expandToInclude(bounds))
      .inflate(_seatDot);

  /// Every seat's packets along its path of [seatPaths], in its colour;
  /// [flow] moves the dots, a seat's dot a fifth of the way per unit.
  ///
  /// Scene 8 draws the same streams; this is them for the scenes after.
  void seatStreams(Canvas canvas, List<Path> paths, {required double flow}) {
    for (final (seat, path) in paths.indexed) {
      final color = look.shapes[seat % look.shapes.length];
      canvas
        ..inspectAs("seat $seat stream")
        ..drawPath(
          path,
          Paint()
            ..color = color.withValues(alpha: 0.14)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..strokeCap = StrokeCap.round,
        );
      final metric = path.computeMetrics().single;
      const dots = 2;
      for (var dot = 0; dot < dots; dot++) {
        final t = (flow * 0.2 + dot / dots + seat * 0.077) % 1;
        // Dots come in from the link and fade into their window.
        final fade = math.min(t / 0.08, (1 - t) / 0.08).clamp(0.0, 1.0);
        final at = metric.getTangentForOffset(metric.length * t)!.position;
        canvas.drawCircle(
          at,
          _seatDot,
          Paint()..color = color.withValues(alpha: fade),
        );
      }
    }
  }

  /// A laptop standing on the origin.
  void laptop(Canvas canvas, double alpha) {
    canvas
      ..drawRRect(
        RRect.fromLTRBR(-56, -92, 56, -18, const Radius.circular(10)),
        _fill(look.ink, alpha),
      )
      ..drawRRect(
        RRect.fromLTRBR(-46, -82, 46, -28, const Radius.circular(6)),
        _fill(Color.lerp(look.shapes[0], Colors.white, 0.3)!, alpha),
      )
      ..drawRRect(
        RRect.fromLTRBR(-74, -18, 74, -4, const Radius.circular(6)),
        _fill(look.ink, alpha),
      );
  }

  /// A server rack standing on the origin.
  void server(Canvas canvas, double alpha) {
    canvas.drawRRect(
      RRect.fromLTRBR(-50, -150, 50, 0, const Radius.circular(10)),
      _fill(look.ink, alpha),
    );
    final unit = Color.lerp(look.ink, look.skyBottom, 0.2)!;
    final lights = [look.land, look.beam, look.land, look.ocean];
    for (var row = 0; row < 4; row++) {
      canvas
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(-38, -138 + row * 34.0, 76, 24),
            const Radius.circular(5),
          ),
          _fill(unit, alpha),
        )
        ..drawCircle(
          Offset(24, -126 + row * 34.0),
          4,
          _fill(lights[row], alpha),
        );
    }
  }

  /// Draws [text] at [at] in [style], whose size is in screen pixels, on
  /// a canvas scaled by [screen], and returns the box it takes.
  Rect text(
    Canvas canvas,
    String text,
    TextStyle style,
    Offset at, {
    Alignment anchor = Alignment.center,
  }) {
    return canvas.drawText(
      text,
      style.copyWith(fontSize: (style.fontSize ?? 20) / screen),
      at,
      anchor: anchor,
    );
  }
}

/// A plane's body or name drawn once into an image at the device's
/// resolution, so it can move by fractions of a pixel as one picture.
class _PlaneRaster {
  _PlaneRaster._(this.image, this.bounds);

  /// The picture that [draw] draws around the origin for a look of [look],
  /// at [resolution] device pixels per unit; drawn again only when one of
  /// them changed.
  factory _PlaneRaster.of(
    Object look, {
    required double resolution,
    required Rect Function(Canvas canvas) draw,
  }) {
    final key = (look, resolution);
    if (_drawn.remove(key) case final kept?) return _drawn[key] = kept;
    final recorder = ui.PictureRecorder();
    // Room for the edges that antialiasing softens.
    final local = draw(Canvas(recorder)).inflate(2);
    final picture = recorder.endRecording();
    final left = (local.left * resolution).floor();
    final top = (local.top * resolution).floor();
    final width = (local.right * resolution).ceil() - left;
    final height = (local.bottom * resolution).ceil() - top;
    final scaled = ui.PictureRecorder();
    Canvas(scaled)
      ..translate(-left.toDouble(), -top.toDouble())
      ..scale(resolution)
      ..drawPicture(picture);
    final pixels = scaled.endRecording();
    final image = pixels.toImageSync(width, height);
    picture.dispose();
    pixels.dispose();
    final raster = _PlaneRaster._(
      image,
      Rect.fromLTWH(
        left / resolution,
        top / resolution,
        width / resolution,
        height / resolution,
      ),
    );
    _drawn[key] = raster;
    while (_drawn.length > _kept) {
      final oldest = _drawn.keys.first;
      _drawn.remove(oldest)!.image.dispose();
    }
    return raster;
  }

  /// The plane, in device pixels.
  final ui.Image image;

  /// The box [image] covers, in the canvas units of the plane, around its
  /// centre.
  final Rect bounds;

  Size get size => Size(image.width.toDouble(), image.height.toDouble());

  /// The few pictures drawn last, a plane's body and its name each by what
  /// changes their pixels, so planes in one frame or on slides side by
  /// side keep theirs.
  static final _drawn = <(Object, double), _PlaneRaster>{};
  static const _kept = 8;
}
