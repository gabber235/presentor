part of "heist.dart";

const _night = Color(0xFF090E2D);
const _ink = Color(0xFF111940);
const _grape = Color(0xFF864CF8);
const _paper = Color(0xFFFFF3D0);
const _white = Color(0xFFFFFFFF);
const _blue = Color(0xFF365BFF);
const _sun = Color(0xFFFFBD2D);
const _mint = Color(0xFF35E2C2);
const _red = Color(0xFFFF6137);
const _cobalt = Color(0xFF2A3FA8);
const _core = Color(0xFFF7F1E3);

/// Where a thing stands in front of the one lens of the film.
class _Pose {
  const _Pose(
    this.x,
    this.y, {
    this.zoom = 1,
    this.roll = 0,
    this.pitch = 0,
    this.yaw = 0,
  });

  final double x;
  final double y;
  final double zoom;
  final double roll;
  final double pitch;
  final double yaw;

  _Pose towards(_Pose to, double t) => _Pose(
    x + (to.x - x) * t,
    y + (to.y - y) * t,
    zoom: zoom + (to.zoom - zoom) * t,
    roll: roll + (to.roll - roll) * t,
    pitch: pitch + (to.pitch - pitch) * t,
    yaw: yaw + (to.yaw - yaw) * t,
  );

  /// The plane of the thing on the screen. Positive depth comes closer.
  Matrix4 get matrix => Matrix4.translationValues(x, y, 0)
    ..rotateZ(roll)
    ..multiply(_lens)
    ..rotateX(pitch)
    ..rotateY(yaw)
    ..scaleByDouble(zoom, zoom, zoom, 1);
}

final _lens = Matrix4.identity()..setEntry(3, 2, -1 / 2300);

extension on Matrix4 {
  /// The same picture without depth, so a plane can lie in another one.
  Matrix4 get flattened {
    final flat = clone();
    for (var i = 0; i < 4; i++) {
      flat.setEntry(2, i, 0);
    }
    return flat;
  }

  /// Part of the way to where [to] lies, for a thing that changes hands
  /// between two planes.
  Matrix4 towards(Matrix4 to, double t) => Matrix4.fromList([
    for (var i = 0; i < 16; i++) storage[i] + (to.storage[i] - storage[i]) * t,
  ]);

  Matrix4 moved(double x, double y, [double z = 0]) =>
      clone()..translateByDouble(x, y, z, 1);

  Offset at(double x, double y, [double z = 0]) {
    final m = storage;
    final w = m[3] * x + m[7] * y + m[11] * z + m[15];
    return Offset(
      (m[0] * x + m[4] * y + m[8] * z + m[12]) / w,
      (m[1] * x + m[5] * y + m[9] * z + m[13]) / w,
    );
  }
}

extension on List<Offset> {
  /// Positive when the points run clockwise, so a face looks at the lens.
  double get turn {
    var sum = 0.0;
    for (var i = 0; i < length; i++) {
      final a = this[i];
      final b = this[(i + 1) % length];
      sum += a.dx * b.dy - b.dx * a.dy;
    }
    return sum;
  }
}

/// One picture of the film: the canvas, the light and how far each move is.
class _Frame {
  _Frame(
    this.c, {
    required this.dark,
    required this.clock,
    required this.played,
    required this.chosen,
  });

  final Canvas c;
  final bool dark;
  final double clock;
  final Map<_Move, double> played;
  final Map<Signal<Object?>, Object?> chosen;
  final p = Paint();

  double call(_Move move) => played[move]!;

  /// What the presenter made of [signal], or null in a picture that is
  /// not live.
  T? live<T extends Object>(Signal<T?> signal) => chosen[signal] as T?;

  /// The picture at the end of [shots], for the scene that takes over there.
  /// Moves in [but] stand elsewhere.
  _Frame after(List<_Shot> shots, [Map<_Move, double> but = const {}]) =>
      _Frame(
        c,
        dark: dark,
        clock: clock,
        played: {
          for (final shot in shots)
            for (final move in shot.moves) move: but[move] ?? 1,
        },
        chosen: const {},
      );

  /// Runs [draw] in the plane of [pose], which lies flat in the plane around
  /// it, as a picture on a screen does.
  void within(Matrix4 pose, VoidCallback draw) {
    c
      ..save()
      ..transform(pose.flattened.storage);
    draw();
    c.restore();
  }

  void fill(
    Rect area,
    Offset from,
    Offset to,
    List<Color> colors, [
    List<double>? stops,
  ]) => c.drawRect(
    area,
    Paint()..shader = ui.Gradient.linear(from, to, colors, stops),
  );

  /// [color] on a surface that faces ([x], [y], [z]). The light hangs high
  /// on the left, in front of the picture, in every scene.
  Color lit(Color color, double x, double y, double z) {
    final length = max(1e-6, sqrt(x * x + y * y + z * z));
    final light = max(0.0, (-.52 * x - .66 * y + .54 * z) / length);
    if (!dark) return Color.lerp(_cobalt, color, .5 + .5 * light)!;
    final shade = Color.lerp(_night, color, .3 + .84 * min(light, .85))!;
    return Color.lerp(shade, _white, max(0, light - .72) * .9)!;
  }

  /// The thickness behind a face: every side of [shape] that can be seen
  /// when it reaches [depth] back from the plane of [pose]. A paper model
  /// shows the white core of its card.
  ///
  /// With [hollow] the [shape] is a hole and its inner walls show. A bright
  /// material keeps part of its colour in the shade, as [glow] says.
  void sides(
    Matrix4 pose,
    RRect shape,
    double depth,
    Color color, {
    bool hollow = false,
    double glow = 0,
  }) {
    final material = dark ? color : Color.lerp(color, _core, .72)!;
    final edge = hollow ? _outline(shape).reversed.toList() : _outline(shape);
    final near = [for (final v in edge) pose.at(v.dx, v.dy)];
    final far = [for (final v in edge) pose.at(v.dx, v.dy, -depth)];
    final m = pose.storage;
    final whole = Path();
    final walls = <(Path, Color)>[];
    for (var i = 0; i < edge.length; i++) {
      final j = (i + 1) % edge.length;
      final wall = [near[i], near[j], far[j], far[i]];
      if (wall.turn >= 0) continue;
      final nx = edge[j].dy - edge[i].dy;
      final ny = edge[i].dx - edge[j].dx;
      whole.addPolygon(wall, true);
      walls.add((
        Path()..addPolygon(wall, true),
        Color.lerp(
          lit(
            material,
            m[0] * nx + m[4] * ny,
            m[1] * nx + m[5] * ny,
            m[2] * nx + m[6] * ny,
          ),
          material,
          glow,
        )!,
      ));
    }
    if (walls.isEmpty) return;
    c.drawPath(whole, p..color = walls[walls.length ~/ 2].$2);
    for (final (wall, color) in walls) {
      c.drawPath(
        wall,
        Paint()
          ..isAntiAlias = false
          ..color = color,
      );
    }
  }

  static List<Offset> _outline(RRect shape) {
    final r = min(shape.tlRadiusX, min(shape.width, shape.height) / 2);
    if (r < 1) {
      return [
        Offset(shape.left, shape.top),
        Offset(shape.right, shape.top),
        Offset(shape.right, shape.bottom),
        Offset(shape.left, shape.bottom),
      ];
    }
    final steps = r > 90 ? 14 : 6;
    final corners = [
      (Offset(shape.right - r, shape.top + r), -pi / 2),
      (Offset(shape.right - r, shape.bottom - r), 0.0),
      (Offset(shape.left + r, shape.bottom - r), pi / 2),
      (Offset(shape.left + r, shape.top + r), pi),
    ];
    return [
      for (final (center, from) in corners)
        for (var i = 0; i <= steps; i++)
          center + Offset.fromDirection(from + i * pi / 2 / steps, r),
    ];
  }

  /// The shadow a thing of [shape] throws from [height] above the plane.
  /// By day it is cobalt with a hard edge, at night it is soft and deep.
  void shadow(RRect shape, double height, {double strength = 1}) {
    if (strength <= 0) return;
    final cast = shape.shift(Offset(.46 * height, .62 * height));
    if (!dark) {
      c.drawRRect(cast, p..color = _cobalt.withValues(alpha: .26 * strength));
    }
    c.drawRRect(
      dark ? cast : cast.shift(Offset(.1 * height, .14 * height)),
      Paint()
        ..color = (dark ? const Color(0xFF02041A) : _cobalt).withValues(
          alpha: (dark ? .66 : .24) * strength,
        )
        ..maskFilter = ui.MaskFilter.blur(
          ui.BlurStyle.normal,
          4 + height * (dark ? .32 : .2),
        ),
    );
  }

  /// Ink standing up from the plane of [pose]: a tile wherever [inked], as
  /// high as [height] says. [unit] is the side of a tile.
  ///
  /// The tops of all tiles are drawn over the sides of all tiles. That is
  /// the right order for tiles of about one height, and three paths instead
  /// of three for every row. Smoothing their edges is what costs a browser
  /// its time, so a large field goes without it, as [smooth] says, while it
  /// moves.
  void tiles(
    Matrix4 pose,
    double unit,
    List<List<int>> inked,
    double Function(int x, int y) height, {
    Color top = _night,
    Color side = _blue,
    double rim = 1,
    bool smooth = true,
  }) {
    bool isLower(int x, int y, double h) =>
        y < 0 ||
        y >= inked.length ||
        x < 0 ||
        x >= inked[y].length ||
        inked[y][x] == 0 ||
        height(x, y) < h;

    final tops = Path();
    final walls = [for (final _ in _around) Path()];
    final edges = <Offset>[];
    for (final (y, line) in inked.indexed) {
      for (var x = 0; x < line.length; x++) {
        if (line[x] == 0) continue;
        final h = height(x, y);
        final l = x * unit;
        final t = y * unit;
        final foot = [
          Offset(l, t),
          Offset(l + unit, t),
          Offset(l + unit, t + unit),
          Offset(l, t + unit),
        ];
        final face = [for (final v in foot) pose.at(v.dx, v.dy, h)];
        tops.addPolygon(face, true);
        if (h < .4) continue;
        for (final (i, (dx, dy)) in _around.indexed) {
          if (!isLower(x + dx, y + dy, h)) continue;
          final j = (i + 1) % 4;
          if (i == 0) edges.addAll([face[i], face[j]]);
          final wall = [
            face[i],
            face[j],
            pose.at(foot[j].dx, foot[j].dy),
            pose.at(foot[i].dx, foot[i].dy),
          ];
          if (wall.turn < 0) walls[i].addPolygon(wall, true);
        }
      }
    }
    final m = pose.storage;
    for (final (i, (dx, dy)) in _around.indexed) {
      final shaded = lit(
        side,
        dx * m[0] + dy * m[4],
        dx * m[1] + dy * m[5],
        dx * m[2] + dy * m[6],
      );
      c.drawPath(
        walls[i],
        Paint()
          ..isAntiAlias = smooth
          ..color = Color.lerp(shaded, side, dark ? .62 : .3)!,
      );
    }
    c.drawPath(
      tops,
      Paint()
        ..isAntiAlias = smooth
        ..color = top,
    );
    if (rim <= 0) return;
    c.drawPoints(
      ui.PointMode.lines,
      edges,
      Paint()
        ..strokeWidth = 1.4 * rim
        ..color = (dark ? _mint : const Color(0xFF7F9BFF)).withValues(
          alpha: min(1, rim),
        ),
    );
  }

  /// The neighbours of a tile, beside its sides in clockwise order.
  static const _around = [(0, -1), (1, 0), (0, 1), (-1, 0)];

  /// A sheet printed with [print], bent by [lift] across and down it.
  ///
  /// The mesh reaches a few dots past the print, into nothing, because its own
  /// edge is not smoothed and that of the print is.
  void sheet(
    Matrix4 pose,
    Rect area,
    ui.Image print,
    double Function(double x, double y) lift, {
    int columns = 44,
    int rows = 6,
    double shade = 0,
  }) {
    const past = 3;
    final wide = print.width + 2 * past;
    final tall = print.height + 2 * past;
    final spots = Float32List((columns + 1) * (rows + 1) * 2);
    final grain = Float32List(spots.length);
    final light = Int32List(spots.length ~/ 2);
    final m = pose.storage;
    var i = 0;
    for (var row = 0; row <= rows; row++) {
      for (var column = 0; column <= columns; column++) {
        final u = wide * column / columns - past;
        final v = tall * row / rows - past;
        final x = area.left + area.width * u / print.width;
        final y = area.top + area.height * v / print.height;
        final z = lift(x, y);
        final spot = pose.at(x, y, z);
        final dx = (lift(x + 4, y) - z) / 4;
        final dy = (lift(x, y + 4) - z) / 4;
        final nx = m[8] - m[0] * dx - m[4] * dy;
        final ny = m[9] - m[1] * dx - m[5] * dy;
        final nz = m[10] - m[2] * dx - m[6] * dy;
        final length = sqrt(nx * nx + ny * ny + nz * nz);
        final facing = (-.52 * nx - .66 * ny + .54 * nz).abs() / length;
        final tone = (dark ? .06 + 1.72 * facing : .5 + .92 * facing) - shade;
        light[i] = Color.lerp(
          dark ? _night : _cobalt,
          _white,
          tone.clamp(0, 1),
        )!.toARGB32();
        spots[2 * i] = spot.dx;
        spots[2 * i + 1] = spot.dy;
        grain[2 * i] = u;
        grain[2 * i + 1] = v;
        i++;
      }
    }
    final corners = Uint16List(columns * rows * 6);
    i = 0;
    for (var row = 0; row < rows; row++) {
      for (var column = 0; column < columns; column++) {
        final a = row * (columns + 1) + column;
        final b = a + columns + 1;
        corners.setAll(i, [a, a + 1, b, a + 1, b + 1, b]);
        i += 6;
      }
    }
    c.drawVertices(
      ui.Vertices.raw(
        ui.VertexMode.triangles,
        spots,
        textureCoordinates: grain,
        colors: light,
        indices: corners,
      ),
      BlendMode.modulate,
      Paint()
        ..shader = ImageShader(
          print,
          TileMode.decal,
          TileMode.decal,
          Matrix4.identity().storage,
          filterQuality: FilterQuality.medium,
        ),
    );
  }

  /// Prints [words] with their middle at ([x], [y]).
  void words(
    String words,
    double height,
    Color ink,
    double x,
    double y, {
    bool number = false,
    double weight = 700,
    double spacing = 0,
    bool italic = false,
    double from = .5,
  }) {
    final type = _typeset.putIfAbsent(
      (words, height, ink, number, weight, spacing, italic),
      () => _type(
        words,
        height,
        ink,
        number: number,
        weight: weight,
        spacing: spacing,
        italic: italic,
      ),
    );
    type.paintWords(c, Offset(x - type.width * from, y - type.height / 2));
  }

  /// The lines of the talk, each laid out once.
  static final _typeset =
      <(String, double, Color, bool, double, double, bool), TextPainter>{};

  static TextPainter _type(
    String words,
    double height,
    Color ink, {
    bool number = false,
    double weight = 700,
    double spacing = 0,
    bool italic = false,
  }) => TextPainter(
    text: TextSpan(
      text: words,
      style: TextStyle(
        fontFamily: number
            ? "packages/presentor/AtkinsonHyperlegibleMono"
            : ibmPlexSansFamily,
        fontVariations: [ui.FontVariation("wght", weight)],
        fontSize: height,
        height: 1,
        letterSpacing: spacing,
        color: ink,
        fontStyle: italic ? FontStyle.italic : FontStyle.normal,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
}

/// Keeps what stands still as a picture, drawn once per theme.
class _Kept {
  _Kept(this.width, this.height, this.draw);

  final int width;
  final int height;
  final void Function(_Frame frame) draw;
  final _prints = <bool, ui.Image>{};

  ui.Image operator [](bool dark) => _prints[dark] ??= _develop(dark);

  /// Prints everything the talk keeps for one theme, so that no picture has
  /// to be made while something moves.
  static void printAll({required bool dark}) {
    if (!_printed.add(dark)) return;
    for (final kept in _keptPictures) {
      kept[dark];
    }
  }

  static final _printed = <bool>{};

  ui.Image _develop(bool dark) {
    final film = ui.PictureRecorder();
    draw(
      _Frame(
        Canvas(film),
        dark: dark,
        clock: 0,
        played: const {},
        chosen: const {},
      ),
    );
    final scene = film.endRecording();
    final image = scene.toImageSync(width, height);
    scene.dispose();
    return image;
  }
}
