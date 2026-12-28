part of "heist.dart";

class _Broadcast {
  _Broadcast(this.c, this.s, this.dark);
  final Canvas c;
  final double s;
  final bool dark;
  final p = Paint();
  late final wide = Curves.easeInOutCubic.transform(((s - 7) / 3).clamp(0, 1));
  late final offer = Curves.easeOutCubic.transform(
    ((s - 9.36) / 1.35).clamp(0, 1),
  );
  late final inspect = Curves.easeInOut.transform(((s - 13) / 2.2).clamp(0, 1));
  late final letter = Curves.easeInOutCubic.transform(
    ((s - 17.35) / 1.44).clamp(0, 1),
  );
  late final pressDown = Curves.easeInCubic.transform(
    ((s - 20.88) / .76).clamp(0, 1),
  );
  late final pullUp = Curves.easeInCubic.transform(
    ((s - 21.83) / .64).clamp(0, 1),
  );
  late final rewind = Curves.easeInOut.transform(
    ((s - 25.43) / 1.06).clamp(0, 1),
  );
  late final resume = Curves.easeOutCubic.transform(
    ((s - 26.42) / 1.33).clamp(0, 1),
  );
  late final play = Curves.easeInOutCubic.transform(
    ((s - 32) / 1.57).clamp(0, 1),
  );
  late final brake = Curves.easeOutQuad.transform(
    ((s - 36.5) / .33).clamp(0, 1),
  );
  late final macro = Curves.easeInOutCubic.transform(
    ((s - 40.2) / 4.78).clamp(0, 1),
  );
  late final lift = Curves.easeOutBack.transform(((s - 41) / 1.8).clamp(0, 1));
  late final pass =
      ((s - 33.42) / 3.3).clamp(0, 1) -
      .10 * Curves.easeInOut.transform(((s - 37.26) / .48).clamp(0, 1)) -
      .19 * Curves.easeInOut.transform(((s - 38.05) / .63).clamp(0, 1));
  late final signal =
      Curves.easeInOut.transform(((pass - .596) / .045).clamp(0, 1)) *
      (1 - Curves.easeInOut.transform(((pass - .795) / .044).clamp(0, 1)));
  late final target = Curves.easeInOut.transform(
    ((s - 38.95) / 1.08).clamp(0, 1),
  );
  late final double power =
      1 -
      Curves.easeInCubic.transform(((s - 25) / .54).clamp(0, 1)) +
      Curves.easeOutCubic.transform(((s - 26.13) / .37).clamp(0, 1));
  late final shot = inspect - letter + play;
  late final zoom = 1 - .36 * wide + .215 * shot + .55 * target + 1.6 * macro;
  late final dx = 960 - 120 * wide - 66 * shot + 270 * target - 86 * macro;
  late final dy = 540 - 19 * wide + 16 * shot - 124 * target + 127 * macro;
  late final television = Matrix4.identity()
    ..translateByDouble(dx, dy, 0, 1)
    ..rotateZ(-.039 * wide + .065 * shot - .29 * macro)
    ..multiply(Matrix4.identity()..setEntry(3, 2, -1 / 2600))
    ..rotateY(-.147 * wide + .106 * shot + .39 * macro)
    ..rotateX(.068 * wide - .03 * shot + .60 * macro)
    ..scaleByDouble(zoom, zoom, zoom, 1)
    ..translateByDouble(-960, -540 - 248 * macro, 0, 1);

  void paint() {
    if (wide > 0 && target < 1) cabinet();
    if (target == 1) c.drawPaint(p..color = _night);
    c
      ..save()
      ..transform(television.storage)
      ..clipRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(0, 0, 1920, 1080),
          Radius.circular(65 * wide),
        ),
      );
    if (power < 1) c.drawPaint(p..color = _night);
    if (power > .001) {
      c
        ..save()
        ..translate(0, 540)
        ..scale(1, power)
        ..translate(0, -540)
        ..drawImage(
          _studio[dark] ??= _light(dark),
          Offset.zero,
          Paint()..filterQuality = FilterQuality.low,
        );
      picture();
      if (wide > 0) glass();
      c.restore();
    }
    c.restore();
    if (s >= 25.4 && target < 1) remote();
  }

  static final _studio = <bool, ui.Image>{};
  static ui.Image _light(bool dark) {
    final take = ui.PictureRecorder();
    _Set(Canvas(take), dark).room(1);
    final scene = take.endRecording();
    final image = scene.toImageSync(1920, 1080);
    scene.dispose();
    return image;
  }

  static final _backdrop = <bool, ui.Image>{};
  static final _case = _bezel();

  static ui.Image _wall(bool dark) {
    final take = ui.PictureRecorder();
    final c = Canvas(take);
    _Set(c, dark).room(.35);
    c
      ..drawPaint(
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(150, 900),
            const Offset(690, 100),
            [
              const Color(0xDB090821),
              if (dark) const Color(0x92330F59) else const Color(0x365466CF),
            ],
          ),
      )
      ..save()
      ..translate(0, 930)
      ..rotate(-.05)
      ..drawRect(
        const Rect.fromLTWH(-200, 0, 2400, 500),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            const Offset(1580, 18),
            dark
                ? [
                    const Color(0xFF141539),
                    const Color(0xFF5146B2),
                    const Color(0xFF14152F),
                  ]
                : [const Color(0xFFBABFE0), _paper, const Color(0xFF6D88CB)],
            [0, .47, 1],
          ),
      )
      ..drawOval(
        const Rect.fromLTRB(96, -30, 1800, 120),
        Paint()
          ..color = _night.withValues(alpha: .75)
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 18),
      )
      ..restore();
    final film = take.endRecording();
    final image = film.toImageSync(1920, 1080);
    film.dispose();
    return image;
  }

  static ui.Image _bezel() {
    final take = ui.PictureRecorder();
    final c = Canvas(take)..translate(108, 108);
    final p = Paint();
    final body = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-108, -108, 2308, 1188),
      const Radius.circular(167),
    );
    c
      ..drawRRect(
        body,
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(-130, -80),
            const Offset(2160, 990),
            [
              const Color(0xFFA9D0FF),
              const Color(0xFF4A65E1),
              const Color(0xFF3638B3),
              const Color(0xFF202464),
            ],
            [0, .26, .7, 1],
          ),
      )
      ..drawRRect(
        body.deflate(12),
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(0, -80),
            const Offset(460, 1080),
            [
              const Color(0xFF425ED4),
              const Color(0xFF222778),
              const Color(0xFF181543),
            ],
            [0, .56, 1],
          ),
      );
    for (final d in [38.0, 24.0, 13.0]) {
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(-d, -d, 1920 + 2 * d, 1080 + 2 * d),
          Radius.circular(64 + d),
        ),
        p
          ..color = d == 38
              ? const Color(0xFF6776DB)
              : d == 24
              ? _night
              : const Color(0xFF050819),
      );
    }
    final film = take.endRecording();
    final image = film.toImageSync(2416, 1296);
    film.dispose();
    return image;
  }

  void cabinet() {
    c.drawImage(
      _backdrop[dark] ??= _wall(dark),
      Offset.zero,
      p..color = _white,
    );
    final body = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-108, -108, 2308, 1188),
      const Radius.circular(167),
    );
    for (final i in [180.0, 85.0]) {
      c
        ..save()
        ..transform(
          (television.clone()..translateByDouble(0, 0, -i, 1)).storage,
        )
        ..drawRRect(
          body,
          Paint()
            ..shader = ui.Gradient.linear(
              const Offset(0, -100),
              const Offset(0, 1180),
              [const Color(0xFF6975DB), const Color(0xFF262665), _night],
              [0, .16, 1],
            ),
        )
        ..restore();
    }
    c
      ..save()
      ..transform(television.storage)
      ..drawImage(
        _case,
        const Offset(-108, -108),
        Paint()..filterQuality = FilterQuality.low,
      )
      ..translate(2128, 54);
    for (final col in [_sun, _paper]) {
      c
        ..translate(0, 124)
        ..drawCircle(const Offset(9, 20), 117, p..color = _night)
        ..drawCircle(
          Offset.zero,
          116,
          Paint()
            ..shader = ui.Gradient.linear(
              const Offset(-80, -85),
              const Offset(84, 101),
              [col, _ink],
            ),
        )
        ..drawCircle(Offset.zero, 100, p..color = _ink)
        ..save()
        ..rotate(col == _sun ? .82 + rewind * 2.7 : -.2 + inspect * 1.1);
      for (var i = 0; i < 24; i++) {
        c
          ..drawLine(
            const Offset(0, -84),
            const Offset(0, -96),
            p
              ..strokeWidth = 4
              ..color = col,
          )
          ..rotate(pi / 12);
      }
      c
        ..drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(-26, -83, 26, 83),
            const Radius.circular(12),
          ),
          p..color = col,
        )
        ..restore()
        ..translate(0, 146);
    }
    for (var i = 0; i < 10; i++) {
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(-102, 33.0 * i, 204, 13),
          const Radius.circular(7),
        ),
        p..color = _night,
      );
    }
    c
      ..drawCircle(
        const Offset(0, 420),
        15,
        p..color = power < .8 ? _red : _mint,
      )
      ..restore();
  }

  void picture() {
    final pose =
        offer *
        (1 - Curves.easeInOut.transform(((s - 12.72) / .66).clamp(0, 1)));
    final reading = letter * (1 - resume);
    final recorded = sin(pi * pass);
    final drift = sin(2 * pi * pass);
    final x = 946 + 350 * pose - 148 * shot - 40 * recorded + 14 * reading;
    final y = 557 - 20 * reading + 61 * recorded - 28 * drift;
    final size = .87 - .086 * pose + .126 * shot + .28 * reading;
    final roll =
        -.068 + .15 * pose + .09 * reading + .108 * recorded - .04 * drift;
    final camera = Matrix4.identity()
      ..translateByDouble(x, y, 0, 1)
      ..rotateZ(roll)
      ..scaleByDouble(size, size, 1, 1)
      ..multiply(Matrix4.identity()..setEntry(3, 2, -1 / 2230))
      ..rotateX(-.03 + reading * pi)
      ..rotateY(3.07 - pi + .13 * pose + .09 * recorded);
    c
      ..save()
      ..transform(camera.storage);
    if (reading < .50) {
      if (target < 1) {
        c.drawRect(
          const Rect.fromLTWH(-514, -368, 1110, 833),
          Paint()
            ..color = _night.withValues(alpha: .47 * wide)
            ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 15),
        );
      }
      c
        ..drawImageRect(
          _Wallet.face,
          const Rect.fromLTWH(0, 0, 2200, 1640),
          const Rect.fromLTRB(-550, -410, 550, 410),
          Paint()..filterQuality = FilterQuality.low,
        )
        ..drawRect(
          const Rect.fromLTRB(-550, -410, 550, 410),
          Paint()
            ..shader = ui.Gradient.linear(
              const Offset(-550, 0),
              const Offset(550, 0),
              [const Color(0x00091229), const Color(0x1B090F2C)],
            ),
        );
      if (signal > 0) strip();
      if (inspect > 0 && s < 18.1) focus();
    } else {
      c.scale(1, -1);
      answer();
    }
    c.restore();
    if (pose > 0) {
      c
        ..save()
        ..translate(425, 527 + 250 * (1 - pose))
        ..scale(pose)
        ..rotate(-.06);
      _Engraving("First to", 146, dark ? _white : _ink).stamp(c, 0, -153);
      _Engraving(
        "scan",
        203,
        dark ? _sun : _blue,
        italic: true,
      ).stamp(c, 0, -3);
      _Engraving("keeps it.", 142, dark ? _white : _ink).stamp(c, 0, 172);
      c.restore();
    }
  }

  void focus() {
    final hunt =
        sin((s - 14) * 6.7) *
        Curves.easeInOut.transform(((s - 13) / 1.8).clamp(0, 1)) *
        Curves.easeOut.transform(((16.2 - s) / 1.2).clamp(0, 1));
    final failed = Curves.easeOut.transform(((s - 16.05) / .36).clamp(0, 1));
    c
      ..save()
      ..translate(209, -34);
    for (var i = 0; i < 4; i++) {
      final d = 310 - 22 * inspect + 23 * hunt + 16 * failed;
      c
        ..drawPath(
          Path()
            ..moveTo(-d, -d + 98)
            ..lineTo(-d, -d)
            ..lineTo(-d + 98, -d),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 14
            ..color = Color.lerp(
              const Color(0x000E2754),
              failed > 0 ? _red : _ink,
              inspect,
            )!,
        )
        ..rotate(pi / 2);
    }
    if (failed > 0) {
      c
        ..scale(failed)
        ..drawCircle(Offset.zero, 105, p..color = _red)
        ..rotate(pi / 4)
        ..drawLine(
          const Offset(-55, 0),
          const Offset(55, 0),
          p
            ..color = _paper
            ..strokeWidth = 24,
        )
        ..drawLine(const Offset(0, -55), const Offset(0, 55), p);
    }
    c.restore();
  }

  void answer() {
    c
      ..drawRect(
        const Rect.fromLTRB(-518, -364, 595, 469),
        Paint()
          ..color = _night.withValues(alpha: .5)
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 30),
      )
      ..drawRect(const Rect.fromLTRB(-550, -410, 550, 410), p..color = _paper)
      ..drawRect(const Rect.fromLTRB(-550, -410, 550, -332), p..color = _sun);
    for (var i = 0; i < 20; i++) {
      c.drawRect(Rect.fromLTWH(-529.0 + i * 55, -388, 20, 20), p..color = _ink);
    }
    c
      ..drawPath(
        Path()
          ..moveTo(-550, -332)
          ..lineTo(0, 23)
          ..lineTo(550, -332)
          ..lineTo(550, 410)
          ..lineTo(-550, 410)
          ..close(),
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(-320, 96),
            const Offset(411, 390),
            [const Color(0xFFDFB475), _paper, const Color(0xFFE6C68B)],
            [0, .33, 1],
          ),
      )
      ..drawLine(
        const Offset(-550, 410),
        const Offset(0, 23),
        p
          ..color = const Color(0xFFC5996C)
          ..strokeWidth = 4,
      )
      ..drawLine(const Offset(550, 410), const Offset(0, 23), p);
    if (pressDown < 1) {
      _Engraving("Kept a copy?", 135, _ink).stamp(c, 0, -139);
      c
        ..drawCircle(
          const Offset(15, 76),
          97,
          p..color = const Color(0x6006103A),
        )
        ..drawCircle(
          const Offset(0, 57),
          95,
          p..color = const Color(0xFFC53635),
        )
        ..drawCircle(const Offset(0, 45), 95, p..color = _red)
        ..drawCircle(
          const Offset(0, 45),
          75,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5
            ..color = _sun,
        )
        ..save()
        ..translate(0, 45)
        ..rotate(pi / 4)
        ..drawRect(const Rect.fromLTRB(-36, -36, 36, 36), p..color = _paper)
        ..drawRect(const Rect.fromLTRB(-22, -22, 22, 22), p..color = _red)
        ..restore();
    } else {
      c
        ..save()
        ..rotate(-.108)
        ..drawRect(const Rect.fromLTRB(-464, 28, 463, 41), p..color = _blue)
        ..drawRect(const Rect.fromLTRB(-453, 54, 484, 60), p..color = _blue);
      _Engraving(
        "“I deleted it.”",
        157,
        const Color(0xFF20298F),
        italic: true,
      ).stamp(c, 0, -99);
      _Engraving("Roger Ver", 81, _ink).stamp(c, 130, 148);
      c.restore();
    }
    if (pressDown == 0 || pullUp == 1) return;
    final air = 1 - pressDown + pullUp;
    final foot = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-600, -243, 600, 178),
      const Radius.circular(70),
    );
    c
      ..save()
      ..translate(-550 * air, -38 - 1390 * air)
      ..rotate(-.108 - .25 * air)
      ..scale(1 + .39 * air)
      ..drawRRect(
        foot.shift(Offset(40 + 102 * air, 75 + 160 * air)),
        Paint()
          ..color = const Color(0x8805062C)
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 32),
      )
      ..drawRRect(foot.shift(const Offset(0, 30)), p..color = _night)
      ..drawRRect(foot, p..color = const Color(0xFF282189))
      ..drawRRect(
        foot.shift(const Offset(0, -60)),
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(-524, -241),
            const Offset(525, 160),
            [const Color(0xFFACC9FF), _blue, const Color(0xFF2724A5)],
            [0, .3, 1],
          ),
      )
      ..drawOval(const Rect.fromLTRB(-205, -175, 232, 54), p..color = _ink)
      ..drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTRB(-162, -870, 164, 1),
          const Radius.circular(84),
        ),
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(-160, 0),
            const Offset(163, 0),
            [_red, _sun, _red, const Color(0xFF852446)],
            [0, .26, .56, 1],
          ),
      )
      ..restore();
  }

  void glass() {
    final lit = wide * (1 - target);
    if (lit <= 0) return;
    c
      ..save()
      ..skew(-.55, 0)
      ..drawRect(
        Rect.fromLTWH(460 - 300 * inspect, -30, 245, 1140),
        p..color = _white.withValues(alpha: .053 * lit),
      )
      ..drawRect(
        Rect.fromLTWH(733 - 300 * inspect, -30, 47, 1140),
        p..color = _white.withValues(alpha: .06 * lit),
      )
      ..restore();
    for (var y = 0.0; y < 1080; y += 9) {
      c.drawLine(
        Offset(0, y),
        Offset(1920, y),
        p
          ..color = _night.withValues(alpha: .096 * lit)
          ..strokeWidth = 2,
      );
    }
    c.drawRect(
      const Rect.fromLTWH(0, 0, 1920, 1080),
      Paint()
        ..shader = ui.Gradient.radial(
          const Offset(942, 568),
          1190,
          [const Color(0x00000000), _night.withValues(alpha: .62 * lit)],
          [.53, 1],
        ),
    );
    if (s < 13.93 && wide > .04) {
      final show =
          wide *
          (1 - Curves.easeInOut.transform(((s - 12.77) / 1).clamp(0, 1)));
      if (show == 0) return;
      c
        ..save()
        ..translate(389, -58 + 159 * show)
        ..drawCircle(const Offset(-272, 0), 16, p..color = _red);
      _Engraving(
        "FRANCE 2",
        58,
        dark ? _paper : _ink,
        spacing: 4,
      ).stamp(c, -70, 0);
      _Engraving(
        "12 OCT 2017",
        49,
        dark ? _white : _ink,
        number: true,
      ).stamp(c, 1225, 0);
      c.restore();
    }
    if (s >= 26 && s < 34) {
      final jog = Curves.easeInOut.transform(((s - 32.23) / 1.2).clamp(0, 1));
      c
        ..save()
        ..translate(117, 135 - 250 * jog)
        ..scale(s >= 32.2 ? 1 : -1, 1);
      if (s < 32.2) c.translate(-118, 0);
      for (var i = 0; i < (s < 32.2 ? 2 : 1); i++) {
        c
          ..drawPath(
            Path()
              ..moveTo(0, -41)
              ..lineTo(59, 0)
              ..lineTo(0, 41)
              ..close(),
            p..color = dark ? _white : _night,
          )
          ..translate(61, 0);
      }
      c.restore();
    }
  }

  void remote() {
    final ready = Curves.easeOutCubic.transform(
      ((s - 25.4) / 2.41).clamp(0, 1),
    );
    final press = Curves.easeOutCubic.transform(((s - 32) / .34).clamp(0, 1));
    final jog = Curves.easeInOut.transform(((s - 37.28) / 1.45).clamp(0, 1));
    c
      ..save()
      ..translate(
        1432 + 151 * play + 890 * target,
        1520 - 1010 * ready + 262 * play,
      )
      ..scale(1 - .27 * play)
      ..rotate(-.36 + .24 * play)
      ..transform(
        (Matrix4.identity()
              ..setEntry(3, 2, -1 / 1700)
              ..rotateX(.46))
            .storage,
      );
    final body = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-395, -326, 395, 1020),
      const Radius.circular(96),
    );
    c
      ..drawRRect(body.shift(const Offset(20, 46)), p..color = _night)
      ..drawRRect(
        body,
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(-408, -295),
            const Offset(408, 1020),
            [const Color(0xFFB4CCFF), _blue, const Color(0xFF17194B)],
            [0, .16, 1],
          ),
      )
      ..drawRRect(
        body.deflate(14),
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(-322, -218),
            const Offset(174, 624),
            [const Color(0xFF343E82), _night],
          ),
      );
    _Engraving("Find one", 85, _white).stamp(c, 0, -219);
    _Engraving("sharp square.", 86, _sun).stamp(c, 0, -125);
    c.translate(0, 30);
    final button = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-285, -51, 285, 73),
      const Radius.circular(30),
    );
    c
      ..drawRRect(
        button.shift(const Offset(0, 20)),
        p..color = const Color(0xFF842843),
      )
      ..save()
      ..translate(0, 18 * (press - brake))
      ..drawRRect(button, p..color = _red);
    _Engraving("STOP", 79, _night, number: true).stamp(c, 39, 5);
    c
      ..drawRect(const Rect.fromLTRB(-162, -15, -111, 36), p..color = _night)
      ..restore()
      ..translate(0, 332)
      ..rotate(5 * resume - 1.6 * play + 1.4 * jog - .88 * pass)
      ..drawCircle(Offset.zero, 195, p..color = const Color(0xFF627CCD))
      ..drawCircle(Offset.zero, 184, p..color = _night);
    for (var i = 0; i < 48; i++) {
      if (i == 1) {
        c.rotate(pi / 24);
        continue;
      }
      c
        ..drawLine(
          const Offset(0, -152),
          const Offset(0, -174),
          p
            ..strokeWidth = 5
            ..color = i == 0 ? _red : _white,
        )
        ..rotate(pi / 24);
    }
    c
      ..drawCircle(Offset.zero, 125, p..color = _sun)
      ..drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTRB(-27, -110, 27, 110),
          const Radius.circular(22),
        ),
        p..color = _red,
      )
      ..restore();
  }

  void strip() {
    c
      ..save()
      ..translate(-57, 116 + 117 * (1 - signal));
    if (signal < 1) c.clipRect(Rect.fromLTWH(0, 0, 533, 117 * signal));
    c.translate(0, -117 * (1 - signal));
    if (lift > 0) {
      c
        ..drawPaint(
          Paint()
            ..shader = ui.Gradient.linear(
              const Offset(50, -180),
              const Offset(145, 186),
              [
                _night.withValues(alpha: .95 * macro),
                _ink.withValues(alpha: .54 * macro),
                _night.withValues(alpha: .94 * macro),
              ],
              [0, .58, 1],
            ),
        )
        ..drawRect(const Rect.fromLTWH(0, 0, 533, 117), p..color = _ink)
        ..drawRect(
          Rect.fromLTWH(0, 26 * lift, 533, 117),
          Paint()
            ..color = _night.withValues(alpha: .64)
            ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 16),
        )
        ..translate(0, -29 * lift)
        ..drawRect(
          Rect.fromLTWH(0, 11 * lift, 533, 117),
          p..color = const Color(0xFFCA5228),
        )
        ..drawRect(
          Rect.fromLTWH(0, 9 * lift, 533, 117),
          Paint()
            ..shader = ui.Gradient.linear(
              Offset.zero,
              const Offset(495, 0),
              [_sun, _paper, _sun, _red],
              [0, .21, .53, 1],
            ),
        );
    }
    c.drawRect(const Rect.fromLTWH(0, 0, 533, 117), p..color = _paper);
    final tiles = _Wallet.printed;
    for (var y = 32; y <= 40; y++) {
      for (var x = 40; x >= 0; x--) {
        if (tiles[y][x] == 0) continue;
        final rise =
            lift *
            Curves.easeOutCubic.transform(
              ((s - 41.08 - .017 * (40 - x) - .08 * (40 - y)) / 1.07).clamp(
                0,
                1,
              ),
            );
        final tile = Rect.fromLTWH(x * 13.0, (y - 32) * 13.0, 13, 13);
        if (rise > 0) {
          c.drawRect(
            Rect.fromLTRB(
              tile.left,
              tile.top - 9 * rise,
              tile.right,
              tile.bottom,
            ),
            p..color = Color.lerp(_blue, const Color(0xFF2E247D), x / 41)!,
          );
        }
        c.drawRect(tile.shift(Offset(0, -9 * rise)), p..color = _night);
        if (rise > 0) {
          c.drawLine(
            tile.topLeft.translate(0, -9 * rise),
            tile.topRight.translate(0, -9 * rise),
            p
              ..strokeWidth = .57 * rise
              ..color = y > 32 && tiles[y - 1][x] != 0
                  ? const Color(0xFF1F2956)
                  : _mint,
          );
        }
      }
    }
    c.restore();
  }
}
