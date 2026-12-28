part of "heist.dart";

class _Vault {
  _Vault(this.c, this.s, this.dark);
  final Canvas c;
  final double s;
  final bool dark;
  final p = Paint();

  late final slide = Curves.easeInCubic.transform(
    ((s - 1.0) / 1.52).clamp(0, 1),
  );
  late final pull = Curves.easeInOutCubic.transform(
    ((s - 2.6) / 2.75).clamp(0, 1),
  );
  late final swing = Curves.easeInOutSine.transform(
    ((s - 3.88) / 2.47).clamp(0, 1),
  );
  late final angle =
      .60 -
      .25 * slide +
      2.90 * swing -
      .18 * Curves.easeOut.transform(((s - 6.28) / .72).clamp(0, 1));
  late final steel =
      1 - Curves.easeInOut.transform(((angle - .88) / .67).clamp(0, 1));
  late final zoom = 1.36 - .4 * pull - .09 * swing;
  late final Matrix4 camera = Matrix4.identity()
    ..translateByDouble(
      1900 - 867 * slide - 87 * pull + 80 * sin(pi * swing),
      518 + 39 * pull,
      0,
      1,
    )
    ..rotateZ(-.13 + .066 * slide + .17 * sin(pi * swing) - .004 * swing)
    ..scaleByDouble(zoom, zoom, 1, 1)
    ..multiply(Matrix4.identity()..setEntry(3, 2, -1 / 2230))
    ..rotateX(-.14 + .24 * pull - .13 * swing)
    ..rotateY(angle);
  void paint() {
    _Set(c, dark).room(swing);
    final bank = Curves.easeInOut.transform(((s - 2.04) / .61).clamp(0, 1));
    if (bank < 1) {
      c
        ..save()
        ..clipRect(const Rect.fromLTRB(-900, -260, 1340, 1320))
        ..translate(528 * bank, 0);
      cash();
      c.restore();
    }
    if (angle < pi / 2) {
      plate();
    } else {
      paper();
    }
  }

  void cash() {
    c
      ..save()
      ..transform(
        (Matrix4.identity()
              ..translateByDouble(535, 493, 0, 1)
              ..rotateZ(-.135)
              ..multiply(Matrix4.identity()..setEntry(3, 2, -1 / 1800))
              ..rotateY(-.22)
              ..rotateX(.23))
            .storage,
      );
    for (final i in [3, 0]) {
      c
        ..save()
        ..translate(5.0 * i, -9.0 * i + 479)
        ..rotate(.03 * i)
        ..drawRect(
          const Rect.fromLTWH(-730, -790, 1540, 730),
          p..color = const Color(0xFF502530),
        )
        ..drawRect(
          const Rect.fromLTWH(-730, -818, 1540, 730),
          p..color = const Color(0xFFFF9128),
        )
        ..restore();
    }
    c.drawRect(
      const Rect.fromLTWH(-720, -370, 1580, 735),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(-670, -420),
          const Offset(590, 180),
          [_paper, _sun, const Color(0xFFFF8D28)],
          [0, .54, 1],
        ),
    );
    for (var i = 0; i < 4; i++) {
      c.drawRect(
        Rect.fromLTWH(
          -675.0 + 9 * i,
          -325.0 + 9 * i,
          1410.0 - 18 * i,
          646.0 - 18 * i,
        ),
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
          p..color = const Color(0x38FFF8BD),
        );
    }
    c.restore();
    for (final y in [-235.0, 235.0]) {
      for (var i = -5; i < 6; i++) {
        c
          ..save()
          ..translate(i * 53, y)
          ..rotate(pi / 4)
          ..drawRect(const Rect.fromLTRB(-11, -11, 11, 11), p..color = _ink)
          ..restore();
      }
    }
    _Engraving(
      r"$1,000",
      261,
      _ink,
      number: true,
      weight: 800,
      spacing: -13,
    ).stamp(c, -24, -10);
    c
      ..clipRect(const Rect.fromLTWH(-720, -370, 1580, 735))
      ..drawPaint(
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(0, -370),
            const Offset(0, 380),
            [
              const Color(0x730C0E49),
              const Color(0x00080E26),
              const Color(0x00080E26),
              const Color(0xB5110C36),
            ],
            [0, .26, .7, 1],
          ),
      );
    final x =
        632 -
        890 * slide -
        480 * Curves.easeInOut.transform(((s - 2.04) / .61).clamp(0, 1));
    c
      ..drawPaint(
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(x - 320, 0),
            Offset(x + 82, 180),
            [const Color(0x0010022D), _night],
          ),
      )
      ..restore();
  }

  static final _enamel = _fire();
  static ui.Image _fire() {
    final recorder = ui.PictureRecorder();
    final p = Paint();
    final face = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-550, -410, 550, 410),
      const Radius.circular(44),
    );
    final c = Canvas(recorder)
      ..scale(1.6)
      ..translate(550, 410)
      ..drawRRect(face, p..color = const Color(0xFF80ABFF))
      ..drawRRect(
        face.deflate(5),
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(-410, -376),
            const Offset(440, 359),
            [
              const Color(0xFF558BFF),
              _blue,
              const Color(0xFF262ACA),
              const Color(0xFF181050),
            ],
            [0, .35, .72, 1],
          ),
      )
      ..drawRRect(
        face.deflate(27),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..color = const Color(0xFF1E2B9D),
      )
      ..drawRRect(
        face.deflate(30),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0xFF7089FD),
      )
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
          p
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
            p..color = const Color(0x16B0DFFF),
          );
        }
      }
    }
    c.restore();
    for (final x in [-476.0, 476.0]) {
      for (final y in [-335.0, 335.0]) {
        c
          ..drawCircle(Offset(x, y + 5), 19, p..color = _ink)
          ..drawCircle(Offset(x, y), 17, p..color = const Color(0xFF86B8FF))
          ..drawLine(
            Offset(x - 8, y + 5),
            Offset(x + 8, y - 5),
            p
              ..strokeWidth = 4
              ..color = _ink,
          );
      }
    }
    c
      ..clipRRect(face)
      ..drawCircle(
        const Offset(38, 49),
        321,
        Paint()
          ..color = const Color(0x950A043E)
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 13),
      );
    for (final y in [-214.0, 214.0]) {
      final hinge = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(470, y), width: 85, height: 166),
        const Radius.circular(16),
      );
      c
        ..drawRRect(
          hinge.shift(const Offset(11, 14)),
          p..color = _night.withValues(alpha: .7),
        )
        ..drawRRect(
          hinge,
          Paint()
            ..shader = ui.Gradient.linear(
              const Offset(426, 0),
              const Offset(513, 0),
              [
                const Color(0xFF4F72FF),
                const Color(0xFF8DAAFF),
                _blue,
                const Color(0xFF18238D),
              ],
              [0, .23, .55, 1],
            ),
        )
        ..drawRect(
          Rect.fromCenter(center: Offset(470, y), width: 85, height: 9),
          p..color = _ink,
        );
    }
    final film = recorder.endRecording();
    final stock = film.toImageSync(1760, 1312);
    film.dispose();
    return stock;
  }

  void sidewall() {
    final rim = camera.clone()..translateByDouble(0, 0, -186 * steel, 1);
    final curve = [
      for (var i = 0; i <= 10; i++)
        Offset(-506 - 44 * sin(i * pi / 20), -366 - 44 * cos(i * pi / 20)),
      for (var i = 0; i <= 10; i++)
        Offset(-506 - 44 * cos(i * pi / 20), 366 + 44 * sin(i * pi / 20)),
    ];
    final side = Path()
      ..addPolygon([
        for (final v in curve) MatrixUtils.transformPoint(rim, v),
        for (final v in curve.reversed) MatrixUtils.transformPoint(camera, v),
      ], true);
    final top = MatrixUtils.transformPoint(camera, const Offset(-550, -410));
    final bottom = MatrixUtils.transformPoint(camera, const Offset(-550, 410));
    c.drawPath(
      side,
      Paint()
        ..shader = ui.Gradient.linear(
          top,
          bottom,
          [
            const Color(0xFF91B7FF),
            const Color(0xFF233FBD),
            const Color(0xFF11184E),
            const Color(0xFF22207D),
          ],
          [0, .12, .87, 1],
        ),
    );
    for (final i in [0.0, .92]) {
      final lip = Path()
        ..addPolygon([
          for (final v in curve)
            Offset.lerp(
              MatrixUtils.transformPoint(rim, v),
              MatrixUtils.transformPoint(camera, v),
              i,
            )!,
          for (final v in curve.reversed)
            Offset.lerp(
              MatrixUtils.transformPoint(rim, v),
              MatrixUtils.transformPoint(camera, v),
              i + .046,
            )!,
        ], true);
      c.drawPath(
        lip,
        Paint()..shader = ui.Gradient.linear(top, bottom, [_mint, _blue]),
      );
    }
  }

  void plate() {
    final edge = Rect.fromLTRB(-550, -410, 550, 410);
    final face = RRect.fromRectAndRadius(edge, const Radius.circular(44));
    if (steel > .001) sidewall();
    c
      ..save()
      ..transform(camera.storage)
      ..drawImageRect(
        _enamel,
        const Rect.fromLTWH(0, 0, 1760, 1312),
        edge,
        Paint()..filterQuality = FilterQuality.low,
      )
      ..save()
      ..clipRRect(face.deflate(33))
      ..skew(-.6, 0)
      ..drawRect(
        Rect.fromLTWH(-575 + 2250 * swing, -440, 190, 900),
        p..color = const Color(0x23D1EEFF),
      )
      ..drawRect(
        Rect.fromLTWH(-368 + 2250 * swing, -440, 20, 900),
        p..color = const Color(0x33C6F5FF),
      )
      ..restore();
    final gleam = -810.0 + 1900 * swing;
    c
      ..drawRRect(
        face,
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(-550, -410),
            const Offset(450, 410),
            [
              const Color(0x000F113E),
              _night.withValues(alpha: .49 + .41 * (1 - steel)),
            ],
          ),
      )
      ..drawRRect(
        face,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(gleam, 0),
            Offset(gleam + 325, 160),
            [
              const Color(0x00A7ECFF),
              const Color(0x45A7ECFF),
              const Color(0x00D5F6FF),
            ],
            [0, .42, 1],
          ),
      )
      ..restore();
    for (var i = 0; i < 3; i++) {
      final bolt = Curves.easeInQuad.transform(
        ((s - 2.54 - .225 * i) / .2).clamp(0, 1),
      );
      final x = -432 - 84 * bolt;
      final y = -201 + 201.0 * i;
      c
        ..save()
        ..transform(camera.storage)
        ..clipRRect(face);
      final slot = RRect.fromRectAndRadius(
        Rect.fromLTWH(-560, y - 62, 214, 124),
        const Radius.circular(16),
      );
      c
        ..drawRRect(slot, p..color = _night)
        ..drawRRect(slot.deflate(9), p..color = const Color(0xFF26236A))
        ..drawRRect(
          slot.shift(Offset(19, 24) * steel),
          Paint()
            ..color = const Color(0x66070135)
            ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 7),
        )
        ..restore();
      for (final j in [0, 2, 4]) {
        c
          ..save()
          ..transform(
            (camera.clone()..translateByDouble(x, y, (12 * j + 3) * steel, 1))
                .storage,
          );
        final body = RRect.fromRectAndRadius(
          const Rect.fromLTWH(-108, -56, 179, 112),
          const Radius.circular(14),
        );
        c.drawRRect(
          body,
          Paint()
            ..shader = ui.Gradient.linear(
              const Offset(0, -56),
              const Offset(0, 56),
              j == 4
                  ? [const Color(0xFFFFE08D), _sun, const Color(0xFFFF842F)]
                  : [const Color(0xFFDA5523), const Color(0xFF58174A), _night],
              [0, .53, 1],
            ),
        );
        if (j == 4) {
          c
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
        }
        c.restore();
      }
    }
    dial();
  }

  void dial() {
    final turn =
        Curves.easeInOutCubic.transform(((s - 2.0) / 1.36).clamp(0, 1)) * 2.34;
    final spin = turn - .64;
    final metal = Paint()
      ..shader = ui.Gradient.linear(
        const Offset(-236, -262),
        const Offset(197, 300),
        [
          const Color(0xFF486BE7),
          const Color(0xFF95E5FF),
          _white,
          const Color(0xFF7491F7),
          const Color(0xFF3648CF),
          const Color(0xFF81A5F1),
          const Color(0xFF20217B),
        ],
        [0, .16, .23, .47, .7, .85, 1],
      );
    for (final i in [0, 7]) {
      c
        ..save()
        ..transform(
          (camera.clone()..translateByDouble(0, 0, i * 6 * steel, 1)).storage,
        )
        ..drawCircle(Offset.zero, 318, i == 7 ? metal : (p..color = _night));
      if (i == 7) {
        c
          ..drawCircle(Offset.zero, 300, p..color = _ink)
          ..drawCircle(Offset.zero, 224, metal)
          ..drawCircle(Offset.zero, 220, p..color = _night)
          ..save()
          ..rotate(spin);
        for (var i = 0; i < 80; i++) {
          if (i == 1) {
            c.rotate(pi / 40);
            continue;
          }
          final major = i % 5 == 0;
          c
            ..drawLine(
              Offset(0, major ? 233 : 257),
              const Offset(0, 284),
              p
                ..strokeWidth = major ? 8 : 3
                ..color = major ? _paper : const Color(0xFF8F9CD9),
            )
            ..rotate(pi / 40);
        }
        c
          ..restore()
          ..drawPath(
            Path()
              ..moveTo(-24, -333)
              ..lineTo(24, -333)
              ..lineTo(0, -285)
              ..close(),
            p..color = _red,
          )
          ..drawCircle(
            Offset(38 * steel, 49 * steel),
            205,
            Paint()
              ..color = const Color(0xC2060631)
              ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 13),
          );
      }
      c.restore();
    }
    for (final i in [0, 5, 8, 9, 10, 11, 12]) {
      c
        ..save()
        ..transform(
          (camera.clone()..translateByDouble(0, 0, (42 + 8 * i) * steel, 1))
              .storage,
        )
        ..drawCircle(
          Offset.zero,
          188,
          i == 12
              ? metal
              : (p
                  ..color = (i == 8 || i == 10)
                      ? const Color(0xFF737EE5)
                      : const Color(0xFF161C64)),
        );
      if (i == 12) {
        c
          ..drawCircle(
            Offset.zero,
            170,
            Paint()
              ..shader = ui.Gradient.linear(
                const Offset(-163, -185),
                const Offset(165, 180),
                [_mint, _blue, const Color(0xFF231475)],
                [0, .43, 1],
              ),
          )
          ..drawCircle(Offset.zero, 148, p..color = _ink)
          ..save()
          ..rotate(spin);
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
      }
      c.restore();
    }
    for (final i in [0, 3, 6, 9]) {
      c
        ..save()
        ..transform(
          (camera.clone()
                ..translateByDouble(0, 0, (138 + 6 * i) * steel, 1)
                ..rotateZ(spin))
              .storage,
        );
      final grip = RRect.fromRectAndRadius(
        const Rect.fromLTRB(-44, -185, 44, 185),
        const Radius.circular(31),
      );
      c.drawRRect(
        grip,
        i < 9
            ? (p..color = const Color(0xFF761952))
            : (Paint()
                ..shader = ui.Gradient.linear(
                  const Offset(-44, 0),
                  const Offset(44, 0),
                  [_paper, _sun, _red],
                  [0, .12, 1],
                )),
      );
      if (i == 9) {
        c
          ..drawCircle(Offset.zero, 26, p..color = _night)
          ..drawCircle(Offset.zero, 20, p..color = _paper)
          ..drawRect(const Rect.fromLTRB(-11, -4, 11, 4), p..color = _night);
      }
      c.restore();
    }
  }

  void paper() {
    final elapsed = max(0.0, s - 5.04);
    final amplitude =
        155 *
        (1 - exp(-6 * elapsed)) *
        exp(-1.02 * elapsed) *
        (1 - Curves.easeInOut.transform(((s - 6.38) / .62).clamp(0, 1)));
    const count = 44;
    final base = camera.clone()..rotateY(-pi);
    final turnLight = Curves.easeInOut.transform(
      ((s - 5.04) / .96).clamp(0, 1),
    );
    double curl(double u) =>
        amplitude *
        (.55 + u.abs() / 1200) *
        sin(6 * (u / 1100) - 7.2 * elapsed);
    for (var i = 0; i < count; i++) {
      final x = -550 + 25.0 * i;
      final rise = curl(x);
      final pitch = (curl(x + 25) - rise) / 25;
      final patch = base.clone()..translateByDouble(x, 0, rise, 1);
      final tangent = Matrix4.identity()..setEntry(2, 0, pitch);
      patch.multiply(tangent);
      c
        ..save()
        ..transform(patch.storage)
        ..drawImageRect(
          _Wallet.face,
          Rect.fromLTWH((x + 550) * 2, 0, 51, 1640),
          const Rect.fromLTWH(0, -410, 25.55, 820),
          Paint()
            ..isAntiAlias = false
            ..filterQuality = FilterQuality.low,
        );
      final ink = .51 * (1 - turnLight) + .54 * pitch + .04 + x / 8300;
      final slope = .54 * ((curl(x + 50) - rise) / 50 - pitch);
      c
        ..drawRect(
          const Rect.fromLTWH(0, -410, 25, 820),
          Paint()
            ..isAntiAlias = false
            ..shader = ui.Gradient.linear(Offset.zero, const Offset(25, 0), [
              _night.withValues(alpha: (ink - slope).clamp(0, .82)),
              _night.withValues(alpha: (ink + slope).clamp(0, .82)),
            ]),
        )
        ..restore();
    }
  }
}

class _Set {
  const _Set(this.c, this.dark);
  final Canvas c;
  final bool dark;
  void room(double swing) {
    final lamp = Offset(462 + 220 * swing, 210 + 184 * swing);
    c
      ..drawPaint(
        Paint()
          ..shader = ui.Gradient.radial(
            lamp,
            1530,
            dark
                ? [
                    const Color(0xFF4272BC),
                    const Color(0xFF29296B),
                    _night,
                    const Color(0xFF04051D),
                  ]
                : [
                    const Color(0xFFFFF1CF),
                    const Color(0xFFC9D8FA),
                    const Color(0xFF91A9DD),
                    const Color(0xFF455CAD),
                  ],
            [0, .32, .72, 1],
          ),
      )
      ..save()
      ..translate(-170 * swing, 0)
      ..skew(-.74, 0);
    for (final x in [490.0, 600.0, 1180.0, 2040.0]) {
      c.drawRect(
        Rect.fromLTWH(x, -20, x == 600 ? 505 : 60, 1140),
        Paint()..color = Color.fromRGBO(136, 210, 255, dark ? .078 : .23),
      );
    }
    c
      ..restore()
      ..drawOval(
        Rect.fromCenter(
          center: Offset(992, 1060),
          width: 1180 - 680 * sin(swing * pi),
          height: 160,
        ),
        Paint()
          ..color = _night.withValues(alpha: .45)
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 58),
      );
  }
}
