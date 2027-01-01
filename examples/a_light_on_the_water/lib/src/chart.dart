import "dart:math";
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter/widgets.dart";

import "coast.dart";
import "depths.dart";
import "space.dart";
import "stock.dart";

/// Norfolk Island as seen from American Samoa, at the scale of the chart:
/// 1.6 metres of the film to a nautical mile.
const norfolk = V3(-1903.8, -1414.6, 0);

/// The compass bearing from American Samoa to Norfolk Island.
final course = 180 + atan2(-norfolk.x, -norfolk.y) * 180 / pi;

const _ink = Color(0xFF24405A);
const _lead = Color(0xFF23262E);

/// A line drawn by hand on the chart, from its first place to its last.
class PencilLine {
  PencilLine(List<V3> through, {double step = 4, double? loose}) {
    final shake = loose ?? step * .012;
    final places = <V3>[];
    for (var i = 0; i + 1 < through.length; i++) {
      final before = through[max(i - 1, 0)];
      final a = through[i];
      final b = through[i + 1];
      final after = through[min(i + 2, through.length - 1)];
      final parts = max(((b - a).length / step).ceil(), 1);
      for (var k = 0; k < parts; k++) {
        places.add(_smooth(before, a, b, after, k / parts));
      }
    }
    places.add(through.last);
    var walked = 0.0;
    for (var i = 0; i < places.length; i++) {
      if (i > 0) walked += (places[i] - places[i - 1]).length;
      final wobble = V3(
        sin(walked * .21) + .6 * sin(walked * .53 + 1),
        cos(walked * .17) + .6 * cos(walked * .61),
        0,
      );
      _places.add(places[i] + wobble * shake);
      _walked.add(walked);
    }
  }

  final _places = <V3>[];
  final _walked = <double>[];

  double get length => _walked.last;

  /// A curve through [b] and [c] that does not overshoot, however unevenly
  /// the places lie.
  static V3 _smooth(V3 a, V3 b, V3 c, V3 d, double t) {
    double gap(V3 from, V3 to) => max(sqrt((to - from).length), 1e-3);
    final t1 = gap(a, b);
    final t2 = t1 + gap(b, c);
    final t3 = t2 + gap(c, d);
    final u = t1 + (t2 - t1) * t;
    V3 mix(V3 from, V3 to, double start, double end) =>
        from.towards(to, (u - start) / (end - start));
    final one = mix(a, b, 0, t1);
    final two = mix(b, c, t1, t2);
    final three = mix(c, d, t2, t3);
    return mix(mix(one, two, 0, t2), mix(two, three, t1, t3), t1, t2);
  }

  /// The seconds a hand needs up to every place, slower where the line bends.
  late final _taken = () {
    double bend(int i) {
      if (i < 1 || i + 1 >= _places.length) return 0;
      final one = _places[i] - _places[i - 1];
      final two = _places[i + 1] - _places[i];
      final turn = one.unit.cross(two.unit).z.abs();
      return turn / max((one.length + two.length) / 2, 1e-9);
    }

    final taken = <double>[0];
    for (var i = 1; i < _places.length; i++) {
      var sharp = 0.0;
      for (var k = -4; k <= 4; k++) {
        sharp += bend(i + k) * (5 - k.abs()) / 25;
      }
      final slower = pow(1 + pow(sharp * 9, 2), 1 / 6);
      taken.add(taken.last + (_walked[i] - _walked[i - 1]) * slower);
    }
    return taken;
  }();

  /// The share of the line that is there when a hand has done [t] of the
  /// piece between [from] and [until].
  double paced(double t, double from, double until) {
    final start = _between(_walked, _taken, from * length);
    final end = _between(_walked, _taken, until * length);
    return _between(_taken, _walked, start + (end - start) * t) / length;
  }

  static double _between(List<double> from, List<double> to, double at) {
    var low = 0;
    var high = from.length - 1;
    while (high - low > 1) {
      final middle = (low + high) ~/ 2;
      if (from[middle] < at) {
        low = middle;
      } else {
        high = middle;
      }
    }
    final part = (at - from[low]) / max(from[high] - from[low], 1e-9);
    return to[low] + (to[high] - to[low]) * part.clamp(0.0, 1.0);
  }

  V3 at(double share) {
    final wanted = share.clamp(0.0, 1.0) * length;
    var i = 1;
    while (i < _walked.length - 1 && _walked[i] < wanted) {
      i++;
    }
    final from = _walked[i - 1];
    final part = (wanted - from) / max(_walked[i] - from, 1e-9);
    return _places[i - 1].towards(_places[i], part.clamp(0.0, 1.0));
  }

  /// Draws the line up to [share] of its length, [wide] metres across and
  /// never thinner than a pencil line looks. [onto] lays it on something that
  /// is [scale] times smaller than the sea.
  void draw(
    Canvas canvas,
    Lens lens,
    Stock stock, {
    double from = 0,
    double share = 1,
    double wide = .5,
    double scale = 1,
    double strength = .92,
    double thinnest = 2.6,
    double grain = 9,
    V3 Function(V3)? onto,
  }) {
    if (share <= from) return;
    final places = <V3>[];
    final walked = <double>[];
    final wanted = share * length;
    if (from > 0) {
      places.add(at(from));
      walked.add(from * length);
    }
    final round = share < 1 ? wide * 3 : 0.0;
    for (var i = 0; i < _places.length && _walked[i] < wanted - round; i++) {
      if (_walked[i] <= from * length && from > 0) continue;
      places.add(_places[i]);
      walked.add(_walked[i]);
    }
    for (final left in share < 1 ? const [1.0, .6, .3, .1, 0.0] : const [0.0]) {
      if (wanted - round * left < from * length) continue;
      places.add(at(share - round * left / length));
      walked.add(wanted - round * left);
    }
    if (places.length < 2) return;
    final spots = <double>[];
    final marks = <double>[];
    final tints = <int>[];
    final order = <int>[];
    var fresh = true;
    final nearest = max(.05 * lens.focal / 1500, wide / scale * 8);
    var closest = double.infinity;
    for (var i = 0; i < places.length; i++) {
      final flat = places[i];
      final way =
          (places[min(i + 1, places.length - 1)] - places[max(i - 1, 0)]).unit;
      final side = V3(way.y, -way.x, 0);
      final here = onto?.call(flat) ?? flat;
      final depth = lens.depth(here);
      if (depth < nearest) {
        fresh = true;
        continue;
      }
      closest = min(closest, depth);
      final mid = lens.project(here);
      final beside = flat + side * wide;
      final rim = lens.project(onto?.call(beside) ?? beside);
      var dx = rim.x - mid.x;
      var dy = rim.y - mid.y;
      final broad = sqrt(dx * dx + dy * dy);
      if (broad < 1e-6) continue;
      final least = max(broad, thinnest) / broad;
      dx *= least;
      dy *= least;
      final ends = round == 0 ? 1.0 : (wanted - walked[i]) / round;
      final press =
          strength *
          (.86 + .14 * sin(walked[i] * .037)) *
          (ends * 1.6).clamp(0.0, 1.0);
      final first = spots.length ~/ 2;
      for (final (out, alpha) in [
        (-1.0, 0.0),
        (-.38, 1.0),
        (.38, 1.0),
        (1.0, 0.0),
      ]) {
        spots
          ..add(mid.x + dx * out)
          ..add(mid.y + dy * out);
        marks
          ..add((flat.x + side.x * wide * out) / grain * 256)
          ..add((flat.y + side.y * wide * out) / grain * 256);
        tints.add(_lead.withValues(alpha: press * alpha).toARGB32());
      }
      if (!fresh) {
        for (var k = 0; k < 3; k++) {
          final a = first - 4 + k;
          order.addAll([a, a + 1, a + 5, a, a + 5, a + 4]);
        }
      }
      fresh = false;
    }
    if (order.isEmpty) return;
    final mesh = ui.Vertices(
      VertexMode.triangles,
      [
        for (var i = 0; i < spots.length; i += 2)
          Offset(spots[i], spots[i + 1]),
      ],
      textureCoordinates: [
        for (var i = 0; i < marks.length; i += 2)
          Offset(marks[i], marks[i + 1]),
      ],
      colors: [for (final tint in tints) Color(tint)],
      indices: order,
    );
    final sizes = stock.graphite;
    final level = (log(256 / grain * closest * scale / lens.focal) / ln2)
        .round()
        .clamp(0, sizes.length - 1);
    final shrink = 1 / pow(2, level);
    canvas.drawVertices(
      mesh,
      BlendMode.modulate,
      Paint()
        ..shader = ui.ImageShader(
          sizes[level],
          TileMode.repeated,
          TileMode.repeated,
          (Matrix4.identity()..scaleByDouble(1 / shrink, 1 / shrink, 1, 1))
              .storage,
          filterQuality: FilterQuality.low,
        ),
    );
    mesh.dispose();
  }
}

/// What is printed on the sea once it is a chart.
extension ChartPrint on Canvas {
  /// Draws in metres of the chart, [right] and [down] on it as given.
  void onChart(Lens lens, V3 from, V3 right, V3 down, VoidCallback draw) {
    List<double> column(V3 v, {bool place = false}) {
      final way = place ? v - lens.eye : v;
      final deep = way.dot(lens.ahead);
      return [
        lens.focal * way.dot(lens.right) + 960 * deep,
        -lens.focal * way.dot(lens.up) + 540 * deep,
        0,
        deep,
      ];
    }

    save();
    transform(
      Float64List.fromList([
        ...column(right),
        ...column(down),
        0, 0, 1, 0, //
        ...column(from, place: true),
      ]),
    );
    draw();
    restore();
  }

  /// The lines of the grid in the piece of the chart around [sea], drawn as
  /// seen from above with its middle at the origin.
  void chartLines(Stance sea) {
    const cell = Size(445.97 / 5, 480 / 5);
    final line = Paint()..strokeWidth = .16 * 1.77;
    final left = (sea.place.x / cell.width).round();
    final low = (sea.place.y / cell.height).round();
    Offset flat(double x, double y) {
      final own = sea.wayInside(V3(x, y, 0) - sea.place);
      return Offset(own.x, -own.y);
    }

    for (var i = -3; i <= 3; i++) {
      final x = (left + i) * cell.width;
      final y = (low + i) * cell.height;
      final fromX = sea.place.x;
      final fromY = sea.place.y;
      this
        ..drawLine(
          flat(x, fromY - 300),
          flat(x, fromY + 300),
          line..color = _ink.withValues(alpha: (left + i) % 5 == 0 ? .42 : .15),
        )
        ..drawLine(
          flat(fromX - 300, y),
          flat(fromX + 300, y),
          line..color = _ink.withValues(alpha: (low + i) % 5 == 0 ? .42 : .15),
        );
    }
  }

  /// The depths in the piece of the chart around [sea], drawn like
  /// [chartLines].
  void chartFigures(Stance sea) {
    final east = sea.wayInside(const V3(1, 0, 0));
    final north = sea.wayInside(const V3(0, 1, 0));
    final middle = sea.wayInside(sea.place);
    save();
    transform(
      Float64List.fromList([
        east.x, -east.y, 0, 0, //
        -north.x, north.y, 0, 0, //
        0, 0, 1, 0, //
        -middle.x, middle.y, 0, 1, //
      ]),
    );
    _depthLines();
    Figures.printed.draw(this);
    restore();
  }

  /// The depths on the sea, as far as they are large enough to be seen.
  void depths(Lens lens, double chart) {
    final high =
        Figures.tall *
        lens.focal /
        max(lens.eye.z / -min(lens.ahead.z, -.1), 1);
    final shown = chart * ((high - 4) / 5).clamp(0.0, 1.0);
    if (shown == 0) return;
    saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, shown));
    onChart(lens, V3.zero, const V3(1, 0, 0), const V3(0, -1, 0), () {
      _depthLines();
      Figures.printed.draw(this);
    });
    restore();
  }

  /// The printed lines and figures lie with north up, one metre of the sea to
  /// a unit.
  void _depthLines() =>
      drawVertices(_contours, BlendMode.dst, Paint()..color = _ink);

  /// The lines never change, so they are cut into triangles only once.
  static final _contours = () {
    final spots = <Offset>[];
    final tints = <Color>[];
    final order = <int>[];
    for (final line in depthLines) {
      final along = _bent([
        for (var i = 0; i < line.length; i += 2) Offset(line[i], -line[i + 1]),
      ]);
      for (var i = 0; i < along.length; i++) {
        final way = along[min(i + 1, along.length - 1)] - along[max(i - 1, 0)];
        final side = Offset(way.dy, -way.dx) / max(way.distance, 1e-9);
        final first = spots.length;
        for (final (out, alpha) in [
          (-.085, 0.0),
          (-.025, .26),
          (.025, .26),
          (.085, 0.0),
        ]) {
          spots.add(along[i] + side * out);
          tints.add(_ink.withValues(alpha: alpha));
        }
        if (i == 0) continue;
        for (var k = 0; k < 3; k++) {
          final a = first - 4 + k;
          order.addAll([a, a + 1, a + 5, a, a + 5, a + 4]);
        }
      }
    }
    return ui.Vertices(
      VertexMode.triangles,
      spots,
      colors: tints,
      indices: order,
    );
  }();

  /// The curve that touches the middle of every side of [corners].
  static List<Offset> _bent(List<Offset> corners) {
    final along = [corners.first];
    for (var i = 1; i + 1 < corners.length; i++) {
      final from = along.last;
      final to = i + 2 == corners.length
          ? corners[i + 1]
          : (corners[i] + corners[i + 1]) / 2;
      final parts = ((to - from).distance / .5).ceil().clamp(2, 6);
      for (var k = 1; k <= parts; k++) {
        final t = k / parts;
        along.add(
          from * ((1 - t) * (1 - t)) +
              corners[i] * (2 * t * (1 - t)) +
              to * (t * t),
        );
      }
    }
    return along;
  }

  void coasts(Lens lens, double chart) {
    if (chart <= 0) return;
    final samoa = lens.depth(V3.zero);
    if (samoa > 1) {
      _land(lens, chart, samoaCoast, [samoaDepth1, samoaDepth2, samoaDepth3]);
    }
    if (lens.depth(norfolk) > 1) _land(lens, chart, norfolkCoast, const []);
  }

  void _land(
    Lens lens,
    double chart,
    List<List<double>> coast,
    List<List<List<double>>> depths,
  ) {
    for (final (i, depth) in depths.reversed.indexed) {
      final shape = _outline(lens, depth);
      drawPath(
        shape,
        Paint()..color = const Color(0xFF6FA9BE).withValues(alpha: .20 * chart),
      );
      drawPath(
        shape,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3
          ..color = _ink.withValues(alpha: (.16 + .07 * i) * chart),
      );
    }
    final land = _outline(lens, coast);
    drawPath(
      land,
      Paint()..color = const Color(0xFFE3CE9C).withValues(alpha: chart),
    );
    save();
    clipPath(land);
    drawPath(
      land,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 16
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6)
        ..color = const Color(0xFF9B7B43).withValues(alpha: .45 * chart),
    );
    restore();
    drawPath(
      land,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeJoin = StrokeJoin.round
        ..color = _ink.withValues(alpha: .95 * chart),
    );
  }

  Path _outline(Lens lens, List<List<double>> rings) {
    final path = Path();
    for (final ring in rings) {
      final corners = [
        for (var i = 0; i < ring.length; i += 2) V3(ring[i], ring[i + 1], 0),
      ];
      if (corners.any((c) => lens.depth(c) < 1)) continue;
      path.addPolygon([
        for (final c in corners.map(lens.project)) Offset(c.x, c.y),
      ], true);
    }
    return path;
  }

  /// A name written on the sea, [tall] metres high around [middle], its
  /// letters running along [bearing].
  void chartName(
    Lens lens,
    String text,
    V3 middle, {
    required double tall,
    required double bearing,
    required double shown,
  }) {
    if (shown <= 0) return;
    final b = bearing * pi / 180;
    final right = V3(sin(b), cos(b), 0);
    final down = V3(cos(b), -sin(b), 0);
    final words = _names[text] ??= _PrintedName(text);
    final scale = tall / 100;
    final from =
        middle -
        right * (words.width / 2 * scale) -
        down * (words.height / 2 * scale);
    final corners = [
      for (final x in [0.0, words.width * scale])
        for (final y in [0.0, words.height * scale])
          from + right * x + down * y,
    ];
    final closest = corners.map(lens.depth).reduce(min);
    final clear = ((closest - tall * 1.5) / (tall * 3)).clamp(0.0, 1.0);
    if (clear == 0) return;
    onChart(
      lens,
      from,
      right * scale,
      down * scale,
      () => words.draw(this, shown * clear),
    );
  }

  static final _names = <String, _PrintedName>{};
}

/// A name as it is printed on the sea, set in letters of 100 high. It is a
/// picture: Flutter keeps letters at the size they have closest to the camera,
/// and so large there is no room left for any other text on the screen.
class _PrintedName {
  factory _PrintedName(String text) {
    final words = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: text,
        style: const TextStyle(
          fontFamily: "ChartSerif",
          fontStyle: FontStyle.italic,
          fontSize: 100,
          letterSpacing: 5,
          color: _ink,
          package: "a_light_on_the_water",
        ),
      ),
    )..layout();
    final size = words.size;
    final recorder = ui.PictureRecorder();
    words.paint(
      Canvas(recorder)
        ..scale(_sharp)
        ..translate(_margin, _margin),
      Offset.zero,
    );
    words.dispose();
    final picture = recorder.endRecording();
    final image = picture.toImageSync(
      ((size.width + _margin * 2) * _sharp).ceil(),
      ((size.height + _margin * 2) * _sharp).ceil(),
    );
    picture.dispose();
    return _PrintedName._(image, size);
  }

  const _PrintedName._(this._image, this._size);

  /// Room for what leans out of the line.
  static const _margin = 20.0;
  static const _sharp = 2.5;

  final ui.Image _image;
  final Size _size;

  double get width => _size.width;

  double get height => _size.height;

  void draw(Canvas canvas, double shown) => canvas.drawImageRect(
    _image,
    Offset.zero & Size(_image.width * 1, _image.height * 1),
    const Offset(-_margin, -_margin) &
        Size(_image.width / _sharp, _image.height / _sharp),
    Paint()
      ..filterQuality = FilterQuality.medium
      ..color = Color.fromRGBO(0, 0, 0, shown),
  );
}

/// The measured depths as they are printed on the sea. They are part of the
/// paper and not something to read, so they are a picture and no text.
class Figures {
  Figures._(this._digits, this._mesh);

  factory Figures._print() {
    final words = [
      for (var digit = 0; digit < 10; digit++)
        TextPainter(
          textDirection: TextDirection.ltr,
          text: TextSpan(
            text: "$digit",
            style: TextStyle(
              fontFamily: "ChartSerif",
              fontStyle: FontStyle.italic,
              fontSize: _size,
              letterSpacing: 1,
              color: _ink.withValues(alpha: .62),
              package: "a_light_on_the_water",
            ),
          ),
        )..layout(),
    ];
    final cell = Size(
      words.map((word) => word.width).reduce(max) + _margin * 2,
      words.first.height,
    );
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    for (final (digit, word) in words.indexed) {
      word.paint(canvas, Offset(digit * cell.width + _margin, 0));
    }
    final picture = recorder.endRecording();
    final digits = picture.toImageSync(
      (cell.width * 10).ceil(),
      cell.height.ceil(),
    );
    picture.dispose();
    final wide = [for (final word in words) word.width];
    for (final word in words) {
      word.dispose();
    }
    return Figures._(digits, _laid(cell, wide));
  }

  /// How high the figures are in metres of the sea.
  static const tall = .78;

  static const _margin = 8.0;
  static const _size = 64.0;
  static const _scale = tall / 46;

  /// Printed the first time they are asked for, which takes a moment.
  static final printed = Figures._print();

  final ui.Image _digits;
  final ui.Vertices _mesh;

  /// All figures at their places, cut from a row of digits in [cell]s that
  /// are [wide] when set after each other.
  static ui.Vertices _laid(Size cell, List<double> wide) {
    final spots = <Offset>[];
    final cuts = <Offset>[];
    final order = <int>[];
    for (var i = 0; i < soundings.length; i += 3) {
      final digits = [
        for (final unit in "${soundings[i + 2].round()}".codeUnits) unit - 48,
      ];
      final width = digits.fold(0.0, (sum, digit) => sum + wide[digit]);
      var corner =
          Offset(soundings[i], -soundings[i + 1]) -
          Offset(width / 2 + _margin, cell.height / 2) * _scale;
      for (final digit in digits) {
        final first = spots.length;
        for (final part in const [
          Offset.zero,
          Offset(1, 0),
          Offset(1, 1),
          Offset(0, 1),
        ]) {
          final inCell = Offset(part.dx * cell.width, part.dy * cell.height);
          spots.add(corner + inCell * _scale);
          cuts.add(inCell + Offset(digit * cell.width, 0));
        }
        for (final k in const [0, 1, 2, 0, 2, 3]) {
          order.add(first + k);
        }
        corner += Offset(wide[digit] * _scale, 0);
      }
    }
    return ui.Vertices(
      VertexMode.triangles,
      spots,
      textureCoordinates: cuts,
      indices: order,
    );
  }

  void draw(Canvas canvas) => canvas.drawVertices(
    _mesh,
    BlendMode.src,
    Paint()
      ..shader = ui.ImageShader(
        _digits,
        TileMode.clamp,
        TileMode.clamp,
        Matrix4.identity().storage,
        filterQuality: FilterQuality.medium,
      ),
  );
}
