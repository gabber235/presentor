part of "heist.dart";

/// The glass of the set around its own middle.
const _glass = Rect.fromLTRB(-960, -540, 960, 540);
final _tube = RRect.fromRectAndRadius(_glass, const Radius.circular(74));
final _cabinet = RRect.fromLTRBR(
  -1076,
  -652,
  1432,
  652,
  const Radius.circular(150),
);

/// Lets the lens look down on what stands behind and before the glass, while
/// the glass itself keeps its place.
final _fromAbove = Matrix4.identity()..setEntry(1, 2, .42);

/// The set on its table, a solid thing in the same light as the vault.
extension _Television on _Frame {
  /// Draws the set at [pose]. [picture] fills its glass, which is as bright
  /// as [power] and throws [glow] on the table. [near] is 1 when the glass
  /// fills the view and the set around it is gone.
  void television(
    Matrix4 pose, {
    required VoidCallback picture,
    required double power,
    required Color glow,
    required double tuned,
    double near = 0,
  }) {
    final solid = pose.clone()..multiply(_fromAbove);
    if (near < 1) {
      parlour(solid, glow, power);
      sides(
        solid.moved(0, 0, 60),
        _cabinet,
        560,
        const Color(0xFF3553D8),
        glow: dark ? 0 : .62,
      );
      within(solid.moved(0, _cabinet.top, 60)..rotateX(pi / 2), _lid);
    }
    within(pose, () {
      c
        ..clipRRect(_tube)
        ..drawRect(_glass, p..color = const Color(0xFF04061A));
      if (power <= .001) return;
      c
        ..save()
        ..scale(1, power);
      picture();
      c.restore();
    });
    if (near >= 1) return;
    within(pose, () => reflections(power * (1 - near)));
    final front = solid.moved(0, 0, 60);
    sides(
      front,
      _tube,
      60,
      Color.lerp(const Color(0xFF1B2470), glow, .4 * power)!,
      hollow: true,
    );
    within(front, () {
      c.drawImageRect(
        _case[dark],
        const Rect.fromLTWH(0, 0, 2540, 1336),
        Rect.fromLTRB(
          _cabinet.left - 16,
          _cabinet.top - 16,
          _cabinet.right + 16,
          _cabinet.bottom + 16,
        ),
        Paint()..filterQuality = FilterQuality.medium,
      );
    });
    knob(front.moved(1200, -372), 132, _sun, tuned);
    knob(front.moved(1200, -84), 92, _mint, .6 - tuned * .4);
  }

  /// The top of the set: lit along its front edge, with the slots that let
  /// the heat of the tube out.
  void _lid() {
    c.drawRect(
      const Rect.fromLTRB(-926, -560, 1282, 0),
      Paint()
        ..shader = ui.Gradient.radial(
          const Offset(-120, 0),
          400,
          dark
              ? const [Color(0xCC8FAFFF), Color(0x008FAFFF)]
              : const [Color(0xE6FFFFFF), Color(0x00FFFFFF)],
          null,
          TileMode.clamp,
          (Matrix4.identity()..scaleByDouble(2, 1, 1, 1)).storage,
        ),
    );
    for (var i = 0; i < 22; i++) {
      final slot = RRect.fromRectXY(
        Rect.fromLTWH(-560 + i * 68, -420, 34, 210),
        17,
        17,
      );
      c
        ..drawRRect(
          slot.shift(const Offset(0, 14)),
          p..color = dark ? const Color(0x997C9BFF) : const Color(0xCCFFFFFF),
        )
        ..drawRRect(
          slot,
          p..color = dark ? const Color(0xFF0D1147) : const Color(0xFF2B3FA8),
        );
    }
  }

  /// The wall and the table the set stands on.
  void parlour(Matrix4 pose, Color glow, double power) {
    c.drawImage(_wall[dark], Offset.zero, p..color = _white);
    final table = pose.moved(0, 700)..rotateX(pi / 2);
    within(table, () {
      const top = Rect.fromLTRB(-2300, -900, 3000, 900);
      c.drawImageRect(
        _tabletop[dark],
        const Rect.fromLTWH(0, 0, 1590, 540),
        top,
        Paint()..filterQuality = FilterQuality.low,
      );
      if (power <= 0) return;
      c.drawRect(
        const Rect.fromLTRB(-1700, 60, 1700, 900),
        Paint()
          ..shader = ui.Gradient.radial(
            const Offset(0, 60),
            840,
            [
              glow.withValues(alpha: (dark ? .62 : .3) * power),
              glow.withValues(alpha: 0),
            ],
            const [.1, 1],
            TileMode.clamp,
            (Matrix4.identity()..scaleByDouble(1.5, 1, 1, 1)).storage,
          ),
      );
    });
  }

  /// A round knob standing out of the case, turned by hand.
  void knob(Matrix4 pose, double radius, Color color, double turned) {
    final round = RRect.fromRectAndRadius(
      Rect.fromCircle(center: Offset.zero, radius: radius),
      Radius.circular(radius),
    );
    within(pose, () => shadow(round, 54));
    final top = pose.moved(0, 0, 56);
    sides(top, round, 56, Color.lerp(color, _red, .35)!);
    within(top, () {
      c
        ..drawCircle(
          Offset.zero,
          radius,
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(-radius * .6, -radius * .8),
              Offset(radius * .6, radius * .8),
              [Color.lerp(color, _white, .45)!, color],
            ),
        )
        ..drawCircle(Offset.zero, radius * .8, p..color = _ink)
        ..rotate(turned);
      for (var i = 0; i < 24; i++) {
        c
          ..drawLine(
            Offset(0, -radius * .84),
            Offset(0, -radius * .96),
            p
              ..strokeWidth = 4
              ..color = _ink,
          )
          ..rotate(pi / 12);
      }
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(-radius * .17, -radius * .7, radius * .17, radius * .7),
          Radius.circular(radius * .15),
        ),
        p..color = color,
      );
    });
  }

  /// What the curved glass gives back of the room, and its grain.
  void reflections(double amount) {
    if (amount <= 0) return;
    c
      ..save()
      ..clipRRect(_tube)
      ..drawImageRect(
        _glare[dark],
        const Rect.fromLTWH(0, 0, 1920, 1080),
        _glass,
        Paint()..color = _white.withValues(alpha: min(1, amount)),
      )
      ..restore();
  }
}

final _wall = _Kept(1920, 1080, (f) {
  f.room(.35);
  if (!f.dark) return;
  f.fill(
    const Rect.fromLTWH(0, 0, 1920, 1080),
    const Offset(150, 900),
    const Offset(690, 100),
    const [Color(0xDB090821), Color(0x92230F59)],
  );
});

/// The top of the table in half its size, with what the set presses into it.
final _tabletop = _Kept(1590, 540, (f) {
  final c = f.c
    ..scale(.3)
    ..translate(2300, 900);
  const top = Rect.fromLTRB(-2300, -900, 3000, 900);
  f.fill(
    top,
    const Offset(-2300, -900),
    const Offset(2300, 900),
    f.dark
        ? const [Color(0xFF1A1950), Color(0xFF3A3596), Color(0xFF14143E)]
        : const [Color(0xFFE9EDF9), Color(0xFFFFFCF3), Color(0xFFD3DDF5)],
    const [0, .5, 1],
  );
  for (var i = 0; i < 30; i++) {
    c.drawRect(
      Rect.fromLTWH(-2300, -900 + i * 62, 5300, f.dark ? 5 : 3),
      f.p
        ..color = f.dark
            ? const Color(0x24090E2D)
            : _cobalt.withValues(alpha: .16),
    );
  }
  if (!f.dark) {
    for (var i = 0; i < 90; i++) {
      c.drawRect(
        Rect.fromLTWH(-2300 + i * 62, -900, 3, 1800),
        f.p..color = _cobalt.withValues(alpha: .16),
      );
    }
  }
  final foot = RRect.fromLTRBR(
    -1010,
    -500,
    1370,
    50,
    const Radius.circular(60),
  );
  if (!f.dark) {
    c.drawRRect(
      foot.shift(const Offset(330, 60)),
      f.p..color = _cobalt.withValues(alpha: .4),
    );
  }
  for (final (spread, alpha) in [(130.0, .7), (30.0, .9)]) {
    c.drawRRect(
      foot.inflate(spread * .4),
      Paint()
        ..color = (f.dark ? const Color(0xFF03041A) : _cobalt).withValues(
          alpha: f.dark ? alpha : alpha * .4,
        )
        ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, spread),
    );
  }
});

/// The front of the set with a hole for its glass.
final _case = _Kept(2540, 1336, (f) {
  final c = f.c..translate(16 - _cabinet.left, 16 - _cabinet.top);
  final front = Path()
    ..fillType = PathFillType.evenOdd
    ..addRRect(_cabinet)
    ..addRRect(_tube);
  c
    ..drawPath(front, f.p..color = f.dark ? const Color(0xFF9DBEFF) : _core)
    ..drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRRect(_cabinet.deflate(7))
        ..addRRect(_tube.inflate(7)),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(-900, -640),
          const Offset(1000, 650),
          f.dark
              ? const [
                  Color(0xFF5C87FF),
                  Color(0xFF3556EA),
                  Color(0xFF2A30B4),
                  Color(0xFF1A1764),
                ]
              : const [
                  Color(0xFF6488FF),
                  Color(0xFF4C70FF),
                  Color(0xFF4065F8),
                  Color(0xFF3957E4),
                ],
          const [0, .3, .68, 1],
        ),
    );
  _tubeLip(f);
  _speaker(f);
});

void _tubeLip(_Frame f) {
  for (final (d, width, color) in [
    (30.0, 5.0, const Color(0xFF1B2599)),
    (26.0, 2.5, const Color(0xFF8CA6FF)),
    (10.0, 13.0, f.dark ? const Color(0xFF0A0D38) : const Color(0xFF2B3FA8)),
  ]) {
    f.c.drawRRect(
      _tube.inflate(d),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = color,
    );
  }
}

void _speaker(_Frame f) {
  final c = f.c;
  for (final (y, r) in [(-372.0, 156.0), (-84.0, 114.0)]) {
    c
      ..drawCircle(Offset(1200, y + 4), r, f.p..color = const Color(0xFF7C97FF))
      ..drawCircle(Offset(1200, y), r, f.p..color = const Color(0xFF161C66));
  }
  for (var i = 0; i < 11; i++) {
    final slot = RRect.fromRectAndRadius(
      Rect.fromLTWH(1080, 112 + i * 35, 240, 15),
      const Radius.circular(8),
    );
    c
      ..drawRRect(
        slot.shift(const Offset(0, 4)),
        f.p..color = const Color(0xFF6F8CFF),
      )
      ..drawRRect(slot, f.p..color = const Color(0xFF10144F));
  }
  c
    ..drawCircle(
      const Offset(1200, 560),
      26,
      Paint()
        ..color = _mint.withValues(alpha: .5)
        ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 14),
    )
    ..drawCircle(const Offset(1200, 560), 13, f.p..color = _mint);
}

/// Scan lines, the dots of the tube, a window across the room and the dark
/// of the curve towards the edge.
final _glare = _Kept(1920, 1080, (f) {
  final c = f.c;
  for (var y = 0.0; y < 1080; y += 7) {
    c.drawRect(
      Rect.fromLTWH(0, y, 1920, 3),
      f.p..color = _night.withValues(alpha: f.dark ? .1 : .045),
    );
  }
  c.drawRect(
    const Rect.fromLTWH(0, 0, 1920, 1080),
    Paint()
      ..shader = ui.Gradient.radial(
        const Offset(960, 540),
        1130,
        [
          const Color(0x00000000),
          (f.dark ? _night : _cobalt).withValues(alpha: f.dark ? .66 : .34),
        ],
        const [.5, 1],
      ),
  );
  for (final (x, width) in [(1290.0, 150.0), (1462.0, 150.0)]) {
    for (final (y, height) in [(46.0, 128.0), (194.0, 150.0)]) {
      final sag = 26 * pow((x - 960) / 960, 2) + 0.0;
      final pane = Path()
        ..moveTo(x, y + sag)
        ..quadraticBezierTo(x + width / 2, y + sag + 5, x + width, y + sag + 20)
        ..lineTo(x + width + height * .16, y + sag + 20 + height)
        ..quadraticBezierTo(
          x + width / 2 + height * .16,
          y + sag + 3 + height,
          x + height * .16,
          y + sag + height,
        )
        ..close();
      c.drawPath(
        pane,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(x, y),
            Offset(x + 90, y + height + 60),
            [
              _white.withValues(alpha: f.dark ? .19 : .5),
              _white.withValues(alpha: .03),
            ],
          ),
      );
    }
  }
  c.drawPath(
    Path()
      ..moveTo(40, 1010)
      ..quadraticBezierTo(960, 1072, 1880, 1010)
      ..lineTo(1880, 1024)
      ..quadraticBezierTo(960, 1092, 40, 1024)
      ..close(),
    f.p..color = _white.withValues(alpha: .1),
  );
});
