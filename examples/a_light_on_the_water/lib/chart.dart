import "dart:math";
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter/widgets.dart";

import "coast.dart";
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
  PencilLine(List<V3> through, {double step = 4}) {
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
      _places.add(places[i] + wobble * (step * .012));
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
  /// never thinner than a pencil line looks.
  void draw(
    Canvas canvas,
    Lens lens,
    Stock stock, {
    double share = 1,
    double wide = .5,
    double strength = .92,
    double thinnest = 2.6,
    double grain = 9,
    V3 Function(V3)? onto,
  }) {
    if (share <= 0) return;
    final places = <V3>[];
    final wanted = share * length;
    for (var i = 0; i < _places.length && _walked[i] < wanted; i++) {
      places.add(_places[i]);
    }
    places.add(at(share));
    if (places.length < 2) return;
    final spots = <double>[];
    final marks = <double>[];
    final tints = <int>[];
    final order = <int>[];
    var fresh = true;
    var closest = double.infinity;
    for (var i = 0; i < places.length; i++) {
      final flat = places[i];
      final way =
          (places[min(i + 1, places.length - 1)] - places[max(i - 1, 0)]).unit;
      final side = V3(way.y, -way.x, 0);
      final here = onto?.call(flat) ?? flat;
      final depth = lens.depth(here);
      if (depth < .05 * lens.focal / 1500) {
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
      final press = strength * (.86 + .14 * sin(_walkedAt(i) * .037));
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
    final sizes = stock.graphite.sizes;
    final level = (log(256 / grain * closest / lens.focal) / ln2).round().clamp(
      0,
      sizes.length - 1,
    );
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

  double _walkedAt(int i) => _walked[min(i, _walked.length - 1)];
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

  void coasts(Lens lens, double chart) {
    if (chart <= 0) return;
    final samoa = lens.depth(const V3(0, 0, 0));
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
    final words = _names[text] ??= TextPainter(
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
    final scale = tall / 100;
    final from =
        middle -
        right * (words.width / 2 * scale) -
        down * (words.height / 2 * scale);
    if (lens.depth(from) < 2) return;
    onChart(lens, from, right * scale, down * scale, () {
      if (shown < 1) {
        saveLayer(
          Rect.fromLTWH(-20, -20, words.width + 40, words.height + 40),
          Paint()..color = Color.fromRGBO(0, 0, 0, shown),
        );
      }
      words.paint(this, Offset.zero);
      if (shown < 1) restore();
    });
  }

  static final _names = <String, TextPainter>{};
}
