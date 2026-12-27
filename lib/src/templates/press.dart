part of "motion.dart";

class _Leaf {
  const _Leaf(
    this.box,
    this.color,
    this.child, {
    this.tilt = 0,
    this.key,
    this.bar = false,
  });
  final Rect box;
  final Color color;
  final Widget child;
  final double tilt;
  final String? key;
  final bool bar;
}

Widget _fold(_Leaf? old, _Leaf? next, double t, double order) {
  final start = old ?? next!;
  final end = next ?? old!;
  final single = old == null || next == null;
  final same = !single && start.key != null && start.key == end.key;
  final lag = order * .23;
  final p = _ease(t, lag, (next == null ? .42 : .76) + lag);
  final amount = old == null
      ? 1 - p
      : next == null
      ? p
      : 0.0;
  if (amount == 1) return const SizedBox.shrink();
  final angle = single
      ? amount * math.pi / 2
      : same
      ? 0.0
      : p * math.pi;
  final face = p < .5 ? start : end;
  final turn = angle > math.pi / 2 ? angle - math.pi : angle;
  final frame = Rect.lerp(start.box, end.box, p)!;
  final bounds = Rect.fromCenter(
    center: frame.center,
    width: same ? frame.width : face.box.width,
    height: math.min(frame.height, face.box.height),
  );
  final shade = math.sin(angle).abs();
  return Positioned.fromRect(
    rect: bounds,
    child: Transform(
      alignment: face.bar ? Alignment.bottomCenter : Alignment.center,
      transform: Matrix4.identity()
        ..setEntry(3, 2, -.00028)
        ..rotateZ(_mix(start.tilt, end.tilt, p))
        ..rotateX(face.bar ? -turn : 0)
        ..rotateY(face.bar ? 0 : turn),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: face.color,
          boxShadow: [
            BoxShadow(
              color: const Color(0x26101828),
              offset: Offset(6 + shade * 25, 10 + shade * 21),
              blurRadius: 9 + shade * 24,
            ),
          ],
        ),
        child: ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              FittedBox(
                fit: BoxFit.fill,
                child: SizedBox.fromSize(
                  size: face.box.size,
                  child: face.child,
                ),
              ),
              if (shade > .01)
                ColoredBox(
                  color: const Color(0xff101828).withValues(alpha: shade * .24),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

Widget _type(
  SlideTheme theme,
  String text,
  Color fill,
  double size, {
  bool digits = false,
  Alignment align = Alignment.centerLeft,
}) => SlideFit(
  largest: 1,
  alignment: align,
  child: Text(
    text,
    textAlign: align == Alignment.center ? TextAlign.center : TextAlign.left,
    style: (digits ? theme.numbers : theme.display).copyWith(
      color: theme.textOn(fill),
      fontSize: size,
      height: 1.04,
      letterSpacing: digits ? 0 : -size * .032,
    ),
  ),
);

List<_Leaf> _press(Subject source, int step, SlideTheme theme) {
  final blue = theme.shape(0);
  switch (source) {
    case Opening():
      return [
        _Leaf(
          const Rect.fromLTWH(133, 111, 1130, 808),
          blue,
          Padding(
            padding: const EdgeInsets.fromLTRB(74, 50, 68, 76),
            child: _type(theme, source.title, blue, 182),
          ),
          tilt: -.044,
        ),
        for (var i = 0; i < 3; i++)
          _Leaf(
            Rect.fromLTWH(359 + i * 184, 117 + i * 8, 1086, 803),
            theme.shape([1, 2, 3][i]),
            Align(
              alignment: Alignment.centerRight,
              child: SizedBox(
                width: 196,
                child: Column(
                  children: [
                    for (var j = 0; j < 4; j++)
                      Expanded(
                        child: Center(
                          child: Tile(
                            shape: [
                              TileShape.quarter,
                              TileShape.half,
                              TileShape.ring,
                            ][i],
                            turns: j + i,
                            size: 186,
                            color: theme.textOn(theme.shape([1, 2, 3][i])),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            tilt: -.014 + i * .038,
          ),
      ];
    case Points(:final items):
      final count = step + 1;
      final visible = math.min(4, count);
      final first = count - visible;
      final waiting = math.min(2, items.length - count).clamp(0, 2);
      final available = 1670 - waiting * 103;
      final unit = available / (visible + .62);
      return [
        _Leaf(
          const Rect.fromLTWH(117, 69, 1686, 183),
          blue,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 56, vertical: 20),
            child: _type(theme, source.title, blue, 92),
          ),
          tilt: -.013,
          key: source.id,
        ),
        for (var i = 0; i < visible + waiting && items.isNotEmpty; i++)
          _point(theme, items, first + i, i, visible, unit),
      ];
    case Counts(:final values):
      final count = step + 1;
      final pitch = 1670 / count;
      return [
        _Leaf(
          const Rect.fromLTWH(117, 69, 1686, 183),
          blue,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 56, vertical: 20),
            child: _type(theme, source.title, blue, 92),
          ),
          tilt: -.013,
          key: source.id,
        ),
        for (final (i, entry) in values.entries.take(count).indexed)
          _column(theme, entry, source._peak, i, pitch),
      ];
    case Total(:final value):
      final digits = "$value";
      final pitch = math.min(588.0, 1640 / digits.length);
      return [
        _Leaf(
          const Rect.fromLTWH(117, 69, 1686, 183),
          blue,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 56, vertical: 20),
            child: _type(
              theme,
              source.title,
              blue,
              101,
              align: Alignment.center,
            ),
          ),
          tilt: -.013,
        ),
        for (var i = 0; i < digits.length; i++)
          _digit(
            theme,
            digits[i],
            i,
            pitch,
            960 + (i - (digits.length - 1) / 2) * pitch,
          ),
      ];
    case Change():
      return [
        _Leaf(
          const Rect.fromLTWH(117, 69, 1686, 183),
          blue,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 56, vertical: 20),
            child: _type(
              theme,
              source.title,
              blue,
              101,
              align: Alignment.center,
            ),
          ),
          tilt: -.013,
          key: source.id,
        ),
        for (var i = 0; i <= step; i++) _printPhoto(theme, source, i, step),
      ];
  }
}

_Leaf _digit(
  SlideTheme theme,
  String digit,
  int index,
  double pitch,
  double center,
) {
  final fill = theme.shape(index + 1);
  final width = pitch * .965;
  final height = math.min(648.0, pitch * 1.6);
  final ink = theme.textOn(fill);
  return _Leaf(
    Rect.fromCenter(center: Offset(center, 628), width: width, height: height),
    fill,
    Stack(
      alignment: Alignment.center,
      children: [
        Positioned(
          left: width * .15,
          top: height * .085,
          right: width * .15,
          bottom: height * .085,
          child: _type(
            theme,
            digit,
            fill,
            495,
            digits: true,
            align: Alignment.center,
          ),
        ),
        for (final side in [-1, 1])
          Positioned(
            left: side < 0 ? 0 : null,
            right: side > 0 ? 0 : null,
            child: Tile(
              shape: TileShape.half,
              color: ink,
              size: width * .105,
              turns: side,
            ),
          ),
        for (final side in [-1, 1])
          Positioned(
            left: side < 0 ? 0 : null,
            right: side > 0 ? 0 : null,
            width: width * .13,
            height: 4,
            child: ColoredBox(color: ink.withValues(alpha: .5)),
          ),
      ],
    ),
    tilt: index.isEven ? -.028 : .025,
    bar: true,
  );
}

_Leaf _printPhoto(SlideTheme theme, Change source, int index, int step) {
  final image = index == 0 ? source.first : source.last;
  final text = index == 0 ? source.before : source.after;
  final color = theme.shape(index + 1);
  final x = step == 0 ? 960.0 : 539.0 + index * 842;
  return _Leaf(
    Rect.fromCenter(center: Offset(x, 639), width: 778, height: 662),
    color,
    Column(
      children: [
        if (image != null)
          Expanded(
            flex: 5,
            child: Row(
              children: [
                for (final leading in [true, false]) ...[
                  if (!leading)
                    Expanded(
                      child: Image(
                        image: image,
                        fit: BoxFit.contain,
                        excludeFromSemantics: true,
                      ),
                    ),
                  SizedBox(
                    width: 112,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        for (var i = 0; i < 5; i++)
                          Tile(
                            shape: index == 0
                                ? TileShape.quarter
                                : TileShape.half,
                            size: 103,
                            color: theme.textOn(color),
                            turns: leading ? i : i + 2,
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 8),
            child: _type(
              theme,
              text,
              color,
              image == null ? 108 : 70,
              align: Alignment.center,
            ),
          ),
        ),
      ],
    ),
    tilt: index == 0 ? -.029 : .026,
    key: "picture$index",
  );
}

_Leaf _point(
  SlideTheme theme,
  List<String> items,
  int index,
  int place,
  int visible,
  double unit,
) {
  final active = place == visible - 1;
  final waiting = place >= visible;
  final left = waiting
      ? 117 + unit * (visible + .62) + (place - visible) * 103
      : 117 + unit * place;
  final width = waiting ? 108.0 : unit * (active ? 1.62 : 1) + 4;
  final color = theme.shape((index + 1) % 5);
  final ink = theme.textOn(color);
  final shape = [
    TileShape.quarter,
    TileShape.half,
    TileShape.ring,
    TileShape.diamond,
  ][index % 4];
  if (waiting) {
    return _Leaf(
      Rect.fromLTWH(left, 322, width, 601),
      color,
      Column(
        children: [
          for (var i = 0; i < 6; i++)
            Tile(shape: shape, size: 100, color: ink, turns: index + i),
        ],
      ),
      tilt: .017 * (place - visible + 1),
    );
  }
  return _Leaf(
    Rect.fromLTWH(left, active ? 293 : 340, width, active ? 673 : 590),
    color,
    Stack(
      children: [
        Positioned(
          top: -31,
          right: -16,
          child: Row(
            children: [
              for (var k = 0; k < 3; k++)
                Tile(
                  shape: shape,
                  size: math.min(216, width / 2.5),
                  color: ink,
                  turns: k + 1,
                ),
            ],
          ),
        ),
        Positioned(
          left: 40,
          right: 40,
          bottom: 40,
          top: 209,
          child: _type(
            theme,
            items[index],
            color,
            active ? 114 : 83,
            align: Alignment.bottomLeft,
          ),
        ),
      ],
    ),
    tilt: active ? -.019 : .014,
    key: "item$index",
  );
}

_Leaf _column(
  SlideTheme theme,
  MapEntry<String, int> value,
  int peak,
  int i,
  double pitch,
) {
  final fill = theme.shape((i + 1) % 5);
  final ink = theme.textOn(fill);
  final width = math.min(pitch * .9, 620.0);
  final height = 541 * value.value / peak;
  final size = math.min(90.0, width * .37);
  final label = theme.surface;
  final printed = height < 120 ? height + 120 : height;
  return _Leaf(
    Rect.fromLTWH(
      125 + pitch * (i + .5) - width / 2,
      855 - printed,
      width,
      printed + 119,
    ),
    label,
    Stack(
      children: [
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          bottom: 119,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              height: height,
              width: width,
              child: ColoredBox(
                color: fill,
                child: ClipRect(
                  child: Stack(
                    children: [
                      if (height >= size + 120)
                        Positioned(
                          left: 0,
                          top: 0,
                          child: Row(
                            children: [
                              for (var j = 0; j < width / size; j++)
                                Tile(
                                  shape: [
                                    TileShape.quarter,
                                    TileShape.half,
                                    TileShape.ring,
                                    TileShape.diamond,
                                  ][i % 4],
                                  turns: j + 1,
                                  size: size,
                                  color: ink,
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 14,
          right: 14,
          bottom: height < 120 ? 119 + height : 130,
          height: 111,
          child: _type(
            theme,
            "${value.value}",
            height < 120 ? label : fill,
            101,
            digits: true,
            align: Alignment.center,
          ),
        ),
        Positioned(
          left: 10,
          right: 10,
          bottom: 9,
          height: 102,
          child: _type(
            theme,
            value.key,
            label,
            63,
            digits: true,
            align: Alignment.center,
          ),
        ),
      ],
    ),
    key: "bar$i",
    bar: true,
  );
}
