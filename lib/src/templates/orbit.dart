part of "motion.dart";

const _turn = 2 * math.pi;

OrbitFrame _orbit(
  Subject source,
  int step,
  SlideTheme theme,
  double time,
  List<Color> pixels,
  double progress,
) {
  final page = OrbitFrame._(theme, pixels, time);
  switch (source) {
    case OrbitScene():
      source.compose(page, step, progress);
    case Opening(:final choices) when choices.isNotEmpty:
      final n = choices.length;
      final width = 1800 / n;
      final radius = math.min(307.0, width * .425);
      page.words(
        "heading",
        source.title,
        const Rect.fromLTWH(90, 40, 1740, 190),
        114,
        center: true,
      );
      for (final (i, entry) in choices.entries.indexed) {
        final x = 60 + width * (i + .5);
        final center = Offset(x, 542);
        page
          ..ring(center, radius, index: i, of: n)
          ..place(
            entry.key,
            Rect.fromCenter(
              center: center,
              width: radius * 1.22,
              height: radius * 1.22,
            ),
            entry.value,
            delay: .12 * i / n,
          )
          ..words(
            "choice$i",
            entry.key,
            Rect.fromCenter(
              center: Offset(x, 926),
              width: width - 44,
              height: 105,
            ),
            76,
            center: true,
            delay: .15 * i / n,
          );
      }
    case Opening():
      page
        ..words(
          "title",
          source.title,
          const Rect.fromLTWH(108, 96, 870, 818),
          156,
        )
        ..wheel(const Offset(1430, 510), 425, time);
    case Points(:final items):
      page.words(
        "heading",
        source.title,
        const Rect.fromLTWH(108, 70, 937, 233),
        93,
      );
      const center = Offset(1430, 510);
      final count = step + 1;
      final rows = math.min(4, count);
      final cell = 650 / (rows + 1);
      page.wheel(center, 425, time, focus: step);
      for (var i = 0; i < rows && items.isNotEmpty; i++) {
        final index = count - rows + i;
        final active = index == step;
        final c = theme.shape([0, 2, 4, 3, 1][index % 5]);
        final y = 347 + cell * i;
        page._pieces.add(
          _Piece(
            Offset(146, y + cell * (active ? 1 : .5) - 5),
            active ? 67 : 44,
            active ? 67 : 44,
            math.pi / 4,
            c,
            round: active ? 0 : 1,
          ),
        );
        page.words(
          "point$index",
          items[index],
          Rect.fromLTWH(225, y, 750, cell * (active ? 2 : 1) - 10),
          active ? 104 : 73,
          color: active ? theme.ink : theme.muted,
        );
      }
      page.words(
        "focus",
        count.toString(),
        Rect.fromCenter(center: center, width: 130, height: 119),
        102,
        center: true,
        digits: true,
        delay: .17,
      );
    case Counts(:final values):
      page
        .._rows = true
        ..words(
          "title",
          source.title,
          const Rect.fromLTWH(108, 43, 1690, 184),
          103,
        );
      final count = step + 1;
      final cell = 705 / count;
      final units = math.min(12, source._peak);
      final width = 1110 / units;
      final height = math.min(205.0, cell * .69);
      final side = math.min(height, width * .87);
      for (final (i, entry) in values.entries.take(count).indexed) {
        final y = 610 + (i - step / 2) * cell;
        final c = theme.shape([0, 2, 3, 4, 1][i % 5]);
        final share = entry.value / source._peak;
        final active = i == step;
        page.words(
          "label$i",
          entry.key,
          Rect.fromCenter(
            center: Offset(258, y),
            width: 307,
            height: cell * .82,
          ),
          math.min(91, cell * .44),
          center: true,
          digits: true,
          delay: .04,
        );
        for (var j = 0; j < units; j++) {
          final amount = (share * units - j).clamp(0.0, 1.0);
          final x = 470 + width * (j + .5);
          final fill = active ? c : Color.lerp(c, theme.surface, .32)!;
          final mark = [
            TileShape.circle,
            TileShape.diamond,
            TileShape.half,
            TileShape.square,
          ][i % 4];
          page._pieces.add(
            _Piece(
              Offset(x, y),
              amount == 0 ? side * .18 : width * .87 * amount,
              amount == 0 ? side * .18 : height,
              0,
              amount == 0 ? theme.ink.withValues(alpha: .19) : fill,
              round: amount == 0 ? 1 : 0,
              mark: amount == 1 && width < height * 2.7 ? mark : null,
              cut: theme.textOn(c),
            ),
          );
        }
        page.words(
          "value$i",
          "${entry.value}",
          Rect.fromCenter(
            center: Offset(1706, y),
            width: 196,
            height: cell * .83,
          ),
          math.min(168, cell * .68),
          center: true,
          digits: true,
          delay: .17,
        );
      }
    case Total(:final value):
      const center = Offset(1380, 514);
      page
        ..words(
          "meaning",
          source.title,
          const Rect.fromLTWH(108, 96, 785, 828),
          138,
          delay: .17,
        )
        ..words(
          "number",
          "$value",
          Rect.fromCenter(center: center, width: 475, height: 410),
          365,
          center: true,
          digits: true,
          delay: .16,
        )
        ..beads(center, 396, value, time);
    case Change():
      final pair = step == 1;
      page.words(
        "heading",
        source.title,
        const Rect.fromLTWH(108, 20, 1704, 145),
        98,
        center: true,
      );
      for (var i = 0; i <= step; i++) {
        final x = pair ? 535 + i * 850.0 : 960.0;
        final center = Offset(x, 541);
        final image = i == 0 ? source.first : source.last;
        final label = i == 0 ? source.before : source.after;
        final tone = theme.shape(i == 0 ? 0 : 4);
        for (var j = 0; j < 22; j++) {
          final angle = _turn * (j / 22 + time / 25);
          page._pieces.add(
            _Piece(
              center + Offset.fromDirection(angle, 350),
              83,
              26,
              angle + math.pi / 2,
              tone,
              round: j.isEven ? 0 : 1,
            ),
          );
        }
        if (image != null) {
          page._photos.add((
            Rect.fromCircle(center: center, radius: 316),
            image,
          ));
        }
        final area = image == null
            ? Rect.fromCenter(center: center, width: 465, height: 386)
            : Rect.fromCenter(center: Offset(x, 960), width: 812, height: 94);
        page.words(
          "state$i",
          label,
          area,
          image == null ? 108 : 72,
          center: true,
          delay: .15,
        );
      }
  }
  return page;
}

extension on OrbitFrame {
  void beads(Offset center, double radius, int value, double time) {
    if (value <= 0 || value > 80) {
      _pieces.add(
        _Piece(
          center,
          radius * 2,
          radius * 2,
          0,
          theme.tintOf(theme.shape(0)),
          round: 1,
        ),
      );
      return;
    }
    final count = value;
    for (var i = 0; i < count; i++) {
      final angle = _turn * (i / count + time / 25);
      final side = math.min(103.0, radius * _turn / count * .795);
      final fill = theme.shape([0, 2, 3, 4, 1][i ~/ 5 % 5]);
      _pieces.add(
        _Piece(
          center + Offset.fromDirection(angle, radius),
          side,
          92,
          angle + math.pi / 2,
          fill,
          round: i % 5 == 0 ? 1 : 0,
          mark: i % 5 == 0 ? TileShape.circle : null,
          cut: theme.textOn(fill),
        ),
      );
    }
  }

  void wheel(Offset center, double radius, double time, {int? focus}) {
    Color tone(int lane, Color original) {
      if (focus == null) return original;
      final index = focus - focus % 3 + lane;
      final hue = theme.shape([0, 2, 4, 3, 1][index % 5]);
      if (index == focus) return hue;
      return index < focus
          ? Color.lerp(theme.surface, hue, .53)!
          : Color.lerp(theme.surface, theme.ink, .135)!;
    }

    for (var i = 0; i < 22; i++) {
      final u = (i / 22 + time / 19) % 1;
      final angle = _turn * u + .16 * math.sin(_turn * u);
      final width = radius * .179;
      final fill = tone(
        0,
        theme.shape([0, 0, 1, 0, 2, 2, 3, 3, 4, 0, 1][i % 11]),
      );
      _pieces.add(
        _Piece(
          center + Offset.fromDirection(angle, radius * .883),
          width,
          radius * .224,
          angle + math.pi / 2,
          fill,
          mark: focus != null && focus % 3 != 0
              ? null
              : [
                  TileShape.half,
                  TileShape.circle,
                  TileShape.quarter,
                  TileShape.diamond,
                ][i % 4],
          cut: theme.textOn(fill),
        ),
      );
    }
    for (var i = 0; i < 12; i++) {
      final angle = _turn * (i / 12 - time / 28);
      _pieces.add(
        _Piece(
          center + Offset.fromDirection(angle, radius * .574),
          radius * .235,
          radius * .218,
          angle + math.pi / 2,
          tone(1, theme.shape([0, 3, 3, 2, 2, 2, 4, 1, 1, 1, 0, 0][i])),
        ),
      );
    }
    for (var i = 0; i < 6; i++) {
      final angle = _turn * (i / 6 + time / 14);
      final extent = radius * (focus == null ? .254 : .17);
      _pieces.add(
        _Piece(
          center + Offset.fromDirection(angle, radius * .314),
          extent,
          extent,
          angle + math.pi / 2,
          tone(2, theme.shape(i)),
          round: 1,
        ),
      );
    }
    final size = focus == null ? radius * .254 : 0.0;
    _pieces.add(_Piece(center, size, size, 0, theme.ink, round: 1));
  }
}

class _Piece {
  const _Piece(
    this.at,
    this.w,
    this.h,
    this.angle,
    this.fill, {
    this.mark,
    this.cut,
    this.round = 0,
  });
  final Offset at;
  final double w;
  final double h;
  final double angle;
  final double round;
  final Color fill;
  final TileShape? mark;
  final Color? cut;
  _Piece get folded => _Piece(at.translate(0, 32), 0, 0, angle - .45, fill);

  void paint(Canvas canvas, _Piece other, double t) {
    final center = Offset.lerp(at, other.at, t)!;
    final width = _mix(w, other.w, t);
    final height = _mix(h, other.h, t);
    final turn =
        angle + ((other.angle - angle + math.pi) % _turn - math.pi) * t;
    final box = Rect.fromCenter(
      center: Offset.zero,
      width: width,
      height: height,
    );
    final r = math.min(width, height) * .5;
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..rotate(turn);
    final radius = _mix(round, other.round, t);
    canvas.drawRRect(
      RRect.fromRectAndRadius(box, Radius.circular(r * radius)),
      Paint()..color = Color.lerp(fill, other.fill, t)!,
    );
    final tile = t < .5 ? this : other;
    if (tile.mark case final shape?) {
      final factor = mark == other.mark ? 1.0 : (2 * t - 1).abs();
      final side = r * 1.35 * factor;
      Tile(
        shape: shape,
        size: side,
        color: Color.lerp(cut ?? tile.cut, other.cut ?? tile.cut, t)!,
      ).paint(canvas, Offset(-side / 2, -side / 2));
    }
    canvas.restore();
  }
}
