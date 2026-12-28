part of "heist.dart";

final _close = _Move("close", .1, 2.42, Curves.easeInQuart);
final _hide = _Move("hide", 2.04, .61, Curves.easeInOut);
final _wind = _Move("wind", 2, 1.36, Curves.easeInOutCubic);
final _slam = _Move("slam", 2.52, 1.3);
final _bolts = [
  _Move("bolt one", 2.54, .2, Curves.easeInQuad),
  _Move("bolt two", 2.765, .2, Curves.easeInQuad),
  _Move("bolt three", 2.99, .2, Curves.easeInQuad),
];
final _pull = _Move("pull", 2.6, 2.75, Curves.easeInOutCubic);
final _swing = _Move("swing", 3.88, 2.47, Curves.easeInOutSine);
final _flutter = _Move("flutter", 5.04, 1.96);
final _square = _Move("square up", 6.28, .72, Curves.easeOut);

final _vaultShot = _Shot(
  "vault",
  7,
  "A thousand dollars. And the key is on television.",
  [
    _close,
    _hide,
    _wind,
    _slam,
    ..._bolts,
    _pull,
    _swing,
    _flutter,
    _square,
  ],
);

/// The door that turns out to be a sheet of paper.
extension _Vault on _Frame {
  double get _angle =>
      .60 - .25 * this(_close) + 2.90 * this(_swing) - .18 * this(_square);

  /// How much of the weight of steel is left before the door is edge on.
  double get _steel =>
      1 - Curves.easeInOut.transform(((_angle - .88) / .67).clamp(0, 1));

  _Pose get _door {
    final close = this(_close);
    final pull = this(_pull);
    final swing = this(_swing);
    final slam = this(_slam);
    final jolt = sin(slam * 46) * exp(-7 * slam) * (slam > 0 ? 1 : 0);
    return _Pose(
      1900 - 867 * close - 87 * pull + 80 * sin(pi * swing) - 9 * jolt,
      518 + 39 * pull + 5 * jolt,
      zoom: 1.36 - .4 * pull - .09 * swing,
      roll:
          -.13 +
          .066 * close +
          .17 * sin(pi * swing) -
          .004 * swing +
          .003 * jolt,
      pitch: -.14 + .24 * pull - .13 * swing,
      yaw: _angle,
    );
  }

  void vault() {
    room(this(_swing));
    final hide = this(_hide);
    if (hide < 1) {
      c
        ..save()
        ..clipRect(const Rect.fromLTRB(-10, -10, 1120, 1090))
        ..translate(528 * hide, 0);
      cash(632 - 890 * this(_close) - 480 * hide);
      c.restore();
    }
    final door = _door.matrix;
    if (_angle < pi / 2) {
      plate(door);
      return;
    }
    flutteringSheet(door..rotateY(-pi));
  }

  /// The thousand dollars, in the shadow of the door from [shade] on.
  void cash(double shade) {
    final pose = const _Pose(
      535,
      493,
      roll: -.135,
      yaw: -.22,
      pitch: .23,
    ).matrix;
    for (final i in [3, 0]) {
      within(pose.moved(5.0 * i, -9.0 * i + 479), () {
        c
          ..rotate(.03 * i)
          ..drawRect(
            const Rect.fromLTWH(-730, -790, 1540, 730),
            p..color = dark ? const Color(0xFF502530) : const Color(0xFFB0572C),
          )
          ..drawRect(
            const Rect.fromLTWH(-730, -818, 1540, 730),
            p..color = const Color(0xFFFF9128),
          );
      });
    }
    within(pose, () {
      c.drawImageRect(
        _banknote[dark],
        const Rect.fromLTWH(0, 0, 2370, 1103),
        _note,
        Paint()..filterQuality = FilterQuality.medium,
      );
      fill(_note, Offset(shade - 320, 0), Offset(shade + 82, 180), [
        const Color(0x0010022D),
        dark ? _night : const Color(0xE61C2A78),
      ]);
    });
  }

  void plate(Matrix4 pose) {
    final face = RRect.fromRectAndRadius(_page, const Radius.circular(44));
    final steel = _steel;
    final swing = this(_swing);
    if (steel > .001) sides(pose, face, 186 * steel, const Color(0xFF3C62EE));
    within(pose, () {
      c.drawImageRect(
        _enamel[dark],
        const Rect.fromLTWH(0, 0, 1760, 1312),
        _page,
        Paint()..filterQuality = FilterQuality.medium,
      );
      final gleam = -810.0 + 1900 * swing;
      c.clipRRect(face);
      fill(_page, _page.topLeft, _page.bottomRight, [
        const Color(0x000F113E),
        (dark ? _night : _cobalt).withValues(
          alpha: (dark ? .49 : .2) + .41 * (1 - steel),
        ),
      ]);
      fill(_page, Offset(gleam, 0), Offset(gleam + 325, 160), const [
        Color(0x00A7ECFF),
        Color(0x45A7ECFF),
        Color(0x00D5F6FF),
      ], const [0, .42, 1]);
    });
    for (var i = 0; i < 3; i++) {
      bolt(pose, -201 + 201.0 * i, this(_bolts[i]), steel);
    }
    dial(pose, 2.34 * this(_wind) - .64, steel);
  }

  void bolt(Matrix4 door, double y, double shot, double steel) {
    final slot = RRect.fromRectAndRadius(
      Rect.fromLTWH(-560, y - 62, 214, 124),
      const Radius.circular(16),
    );
    within(door, () {
      c
        ..clipRRect(
          RRect.fromRectAndRadius(_page, const Radius.circular(44)),
        )
        ..drawRRect(slot, p..color = dark ? _night : const Color(0xFF14207A))
        ..drawRRect(
          slot.deflate(9),
          p..color = dark ? const Color(0xFF26236A) : const Color(0xFF2B3FA8),
        );
      shadow(slot.deflate(8), 34 * steel);
    });
    final body = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-108, -56, 179, 112),
      const Radius.circular(14),
    );
    final pose = door.moved(-432 - 84 * shot, y, 52 * steel);
    sides(pose, body, 50 * steel, const Color(0xFFD9501F));
    within(pose, () {
      c
        ..drawRRect(
          body,
          Paint()
            ..shader = ui.Gradient.linear(
              const Offset(0, -56),
              const Offset(0, 56),
              dark
                  ? const [Color(0xFFFFE08D), _sun, Color(0xFFFF842F)]
                  : const [Color(0xFFFFCE52), _sun, Color(0xFFFFB01F)],
              const [0, .53, 1],
            ),
        )
        ..drawRRect(
          body.deflate(5),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = _paper,
        )
        ..drawPath(
          Path()
            ..moveTo(-42, 0)
            ..lineTo(-18, -23)
            ..lineTo(5, 0)
            ..lineTo(-18, 23)
            ..close(),
          p..color = _ink,
        );
    });
  }

  /// The combination dial, [turned] by hand, standing out while it is
  /// [steel]. The same dial closes the vault and seats the four bars.
  void dial(Matrix4 pose, double turned, double steel) {
    const plate = 318.0;
    const cap = 188.0;
    RRect round(double r) => RRect.fromRectAndRadius(
      Rect.fromCircle(center: Offset.zero, radius: r),
      Radius.circular(r),
    );
    final ring = pose.moved(0, 0, 42 * steel);
    sides(ring, round(plate), 42 * steel, const Color(0xFF2B3FC4));
    within(ring, () {
      c
        ..save()
        ..scale(.5)
        ..drawImage(
          _dialRing[dark],
          const Offset(-640, -640),
          Paint()..filterQuality = FilterQuality.medium,
        )
        ..restore()
        ..save()
        ..rotate(turned)
        ..scale(.5)
        ..drawImage(
          _dialMarks[dark],
          const Offset(-640, -640),
          Paint()..filterQuality = FilterQuality.medium,
        )
        ..restore()
        ..drawPath(
          Path()
            ..moveTo(-24, -333)
            ..lineTo(24, -333)
            ..lineTo(0, -285)
            ..close(),
          p..color = _red,
        );
      shadow(round(cap), 82 * steel);
    });
    final top = pose.moved(0, 0, 138 * steel);
    sides(top, round(cap), 96 * steel, const Color(0xFF3A49D8));
    within(top, () {
      c
        ..save()
        ..scale(.5)
        ..drawImage(
          _dialCap[dark],
          const Offset(-380, -380),
          Paint()..filterQuality = FilterQuality.medium,
        )
        ..restore()
        ..save()
        ..rotate(turned);
      for (var j = 0; j < 3; j++) {
        c
          ..drawArc(
            const Rect.fromLTRB(-142, -142, 142, 142),
            .06,
            2 * pi / 3 - .12,
            true,
            p..color = [_grape, _mint, _blue][j],
          )
          ..rotate(2 * pi / 3);
      }
      c.restore();
    });
    final grip = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-44, -185, 44, 185),
      const Radius.circular(31),
    );
    final handle = pose.moved(0, 0, 192 * steel)..rotateZ(turned);
    sides(handle, grip, 52 * steel, const Color(0xFFC9402A));
    within(handle, () {
      c
        ..drawRRect(
          grip,
          Paint()
            ..shader = ui.Gradient.linear(
              const Offset(-44, 0),
              const Offset(44, 0),
              dark ? const [_paper, _sun, _red] : const [_paper, _sun, _sun],
              const [0, .12, 1],
            ),
        )
        ..drawCircle(Offset.zero, 26, p..color = _night)
        ..drawCircle(Offset.zero, 20, p..color = _paper)
        ..drawRect(
          const Rect.fromLTRB(-11, -4, 11, 4),
          p..color = _night,
        );
    });
  }

  /// The door from behind: the sheet, still swinging in the draught.
  void flutteringSheet(Matrix4 pose) {
    final elapsed = 1.96 * this(_flutter);
    final amplitude =
        155 *
        (1 - exp(-6 * elapsed)) *
        exp(-1.02 * elapsed) *
        (1 - Curves.easeInOut.transform(((elapsed - 1.34) / .62).clamp(0, 1)));
    sheet(
      pose,
      _page,
      _softPage[dark],
      (x, y) =>
          amplitude *
          (.55 + x.abs() / 1200) *
          sin(6 * (x / 1100) - 7.2 * elapsed + y / 1500),
      shade: .4 * (1 - Curves.easeInOut.transform((elapsed / .96).clamp(0, 1))),
    );
  }
}

const _note = Rect.fromLTWH(-720, -370, 1580, 735);

final _banknote = _Kept(2370, 1103, (f) {
  final c = f.c
    ..scale(1.5)
    ..translate(720, 370);
  f.fill(
    _note,
    const Offset(-670, -420),
    const Offset(590, 180),
    const [_paper, _sun, Color(0xFFFF8D28)],
    const [0, .54, 1],
  );
  for (var i = 0; i < 4; i++) {
    c.drawRect(
      Rect.fromLTRB(-675.0 + 9 * i, -325.0 + 9 * i, 735.0 - 9 * i, 321.0 - 9 * i),
      Paint()
        ..style = PaintingStyle.stroke
        ..color = _ink
        ..strokeWidth = i == 0 ? 6 : 1.6,
    );
  }
  c
    ..save()
    ..clipRect(const Rect.fromLTWH(-636, -286, 1350, 570));
  for (var i = 0; i < 60; i++) {
    c
      ..rotate(pi / 30)
      ..drawPath(
        Path()
          ..lineTo(0, 900)
          ..lineTo(36, 900)
          ..close(),
        f.p..color = const Color(0x38FFF8BD),
      );
  }
  c.restore();
  for (final y in [-235.0, 235.0]) {
    for (var i = -5; i < 6; i++) {
      c
        ..save()
        ..translate(i * 53, y)
        ..rotate(pi / 4)
        ..drawRect(const Rect.fromLTRB(-11, -11, 11, 11), f.p..color = _ink)
        ..restore();
    }
  }
  f.words(
    r"$1,000",
    261,
    _ink,
    -24,
    -10,
    number: true,
    weight: 800,
    spacing: -13,
  );
  if (!f.dark) return;
  f.fill(_note, const Offset(0, -370), const Offset(0, 380), const [
    Color(0x730C0E49),
    Color(0x00080E26),
    Color(0x00080E26),
    Color(0xB5110C36),
  ], const [0, .26, .7, 1]);
});

final _enamel = _Kept(1760, 1312, (f) {
  final face = RRect.fromRectAndRadius(_page, const Radius.circular(44));
  final c = f.c
    ..scale(1.6)
    ..translate(550, 410)
    ..drawRRect(
      face,
      f.p..color = f.dark ? const Color(0xFF80ABFF) : _core,
    )
    ..drawRRect(
      face.deflate(5),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(-410, -376),
          const Offset(440, 359),
          f.dark
              ? const [
                  Color(0xFF558BFF),
                  _blue,
                  Color(0xFF262ACA),
                  Color(0xFF181050),
                ]
              : const [
                  Color(0xFF5C80FF),
                  Color(0xFF4469FF),
                  Color(0xFF3A5CF5),
                  Color(0xFF3350DD),
                ],
          const [0, .35, .72, 1],
        ),
    );
  _rivetedPanel(f, face);
  for (final y in [-214.0, 214.0]) {
    _hinge(f, y);
  }
});

void _rivetedPanel(_Frame f, RRect face) {
  final c = f.c;
  for (final (inset, width, color) in [
    (27.0, 5.0, const Color(0xFF1E2B9D)),
    (30.0, 2.0, const Color(0xFF7089FD)),
  ]) {
    c.drawRRect(
      face.deflate(inset),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = color,
    );
  }
  c
    ..save()
    ..clipRRect(face.deflate(33));
  for (var x = -5; x <= 5; x++) {
    for (var y = -4; y <= 4; y++) {
      final tile = Rect.fromCenter(
        center: Offset(96.0 * x, 96.0 * y),
        width: 93,
        height: 93,
      );
      c.drawRRect(
        RRect.fromRectAndRadius(tile, const Radius.circular(8)),
        f.p
          ..color = (x + y).isEven
              ? const Color(0x120A0766)
              : const Color(0x101356EF),
      );
      if ((x.abs() + y.abs()) % 3 == 1) {
        c.drawArc(
          tile,
          .5 * pi,
          .5 * pi,
          true,
          f.p..color = const Color(0x16B0DFFF),
        );
      }
    }
  }
  c.restore();
  for (final x in [-476.0, 476.0]) {
    for (final y in [-335.0, 335.0]) {
      c
        ..drawCircle(Offset(x, y + 5), 19, f.p..color = _ink)
        ..drawCircle(Offset(x, y), 17, f.p..color = const Color(0xFF86B8FF))
        ..drawLine(
          Offset(x - 8, y + 5),
          Offset(x + 8, y - 5),
          f.p
            ..strokeWidth = 4
            ..color = _ink,
        );
    }
  }
  c
    ..save()
    ..clipRRect(face)
    ..drawCircle(
      const Offset(38, 49),
      321,
      Paint()
        ..color = f.dark ? const Color(0x950A043E) : const Color(0x6614227E)
        ..maskFilter = ui.MaskFilter.blur(
          ui.BlurStyle.normal,
          f.dark ? 13 : 3,
        ),
    )
    ..restore();
}

void _hinge(_Frame f, double y) {
  final hinge = RRect.fromRectAndRadius(
    Rect.fromCenter(center: Offset(470, y), width: 85, height: 166),
    const Radius.circular(16),
  );
  f.c
    ..drawRRect(
      hinge.shift(const Offset(11, 14)),
      f.p..color = _night.withValues(alpha: f.dark ? .7 : .3),
    )
    ..drawRRect(
      hinge,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(426, 0),
          const Offset(513, 0),
          f.dark
              ? const [
                  Color(0xFF4F72FF),
                  Color(0xFF8DAAFF),
                  _blue,
                  Color(0xFF18238D),
                ]
              : const [
                  Color(0xFF6A88FF),
                  Color(0xFF8DAAFF),
                  Color(0xFF6A88FF),
                  Color(0xFF3E57DB),
                ],
          const [0, .23, .55, 1],
        ),
    )
    ..drawRect(
      Rect.fromCenter(center: Offset(470, y), width: 85, height: 9),
      f.p..color = _ink,
    );
}

Paint _brushed(_Frame f) => Paint()
  ..shader = ui.Gradient.linear(
    const Offset(-236, -262),
    const Offset(197, 300),
    f.dark
        ? const [
            Color(0xFF486BE7),
            Color(0xFF95E5FF),
            _white,
            Color(0xFF7491F7),
            Color(0xFF3648CF),
            Color(0xFF81A5F1),
            Color(0xFF20217B),
          ]
        : const [
            _white,
            _core,
            _white,
            _core,
            Color(0xFFE6E4EA),
            _core,
            Color(0xFFCDD4EC),
          ],
    const [0, .16, .23, .47, .7, .85, 1],
  );

final _dialRing = _Kept(1280, 1280, (f) {
  f.c
    ..scale(2)
    ..translate(320, 320)
    ..drawCircle(Offset.zero, 318, _brushed(f))
    ..drawCircle(Offset.zero, 300, f.p..color = _ink)
    ..drawCircle(Offset.zero, 224, _brushed(f))
    ..drawCircle(Offset.zero, 220, f.p..color = _night);
});

final _dialMarks = _Kept(1280, 1280, (f) {
  final c = f.c
    ..scale(2)
    ..translate(320, 320);
  for (var i = 0; i < 80; i++) {
    final major = i % 5 == 0;
    if (i != 1) {
      c.drawLine(
        Offset(0, major ? 233 : 257),
        const Offset(0, 284),
        f.p
          ..strokeWidth = major ? 8 : 3
          ..color = major ? _paper : const Color(0xFF8F9CD9),
      );
    }
    c.rotate(pi / 40);
  }
});

final _dialCap = _Kept(760, 760, (f) {
  f.c
    ..scale(2)
    ..translate(190, 190)
    ..drawCircle(Offset.zero, 188, _brushed(f))
    ..drawCircle(
      Offset.zero,
      170,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(-163, -185),
          const Offset(165, 180),
          const [_mint, _blue, Color(0xFF231475)],
          const [0, .43, 1],
        ),
    )
    ..drawCircle(Offset.zero, 148, f.p..color = _ink);
});
