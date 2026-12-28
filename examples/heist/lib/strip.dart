part of "heist.dart";

final _shutter = _Move("shutter", .2, .3);
final _lift = _Move("lift", .7, 1.5, Curves.easeOutBack);
final _stand = _Move("tiles stand", .85, 2.5);
final _descend = _Move("descend", .35, 4.7, Curves.easeInOutCubic);

final _stripShot = _Shot(
  "strip",
  6,
  "Remember which end has the big square. You’re looking after this.",
  [_shutter, _lift, _stand, _descend],
);

/// Down at the level of the glass, along the strip.
const _macroPose = _Pose(958, 540, zoom: 3, roll: -.36, pitch: .66, yaw: .35);

extension _Strip on _Frame {
  double get _descent => .12 * this(_found) + .88 * this(_descend);

  static const _hole = Rect.fromLTWH(-57, 116, 533, 117);

  /// The space the strip leaves in the page, with its shadow in it.
  void _holeInThePage() {
    c.drawRect(_hole, p..color = dark ? _ink : const Color(0xFF33489F));
    fill(
      _hole,
      _hole.topLeft,
      _hole.bottomLeft,
      [_night.withValues(alpha: .7), _night.withValues(alpha: 0)],
      const [0, .6],
    );
    c
      ..save()
      ..clipRect(_page);
    shadow(RRect.fromRectXY(_hole, 1, 1), 40 * this(_lift));
    c.restore();
  }

  /// The strip in front of the glass, where the audience can hold it.
  void _liftedStrip() =>
      evidence(_stripPlane, 13, thick: 12 * this(_lift), rise: _standing);

  Matrix4 get _stripPlane {
    final lift = this(_lift);
    final plane = _pagePlane.flattened..setEntry(2, 2, 1);
    return (_screen..multiply(plane)).moved(_hole.left, _hole.top, 34 * lift)
      ..rotateX(-.08 * lift);
  }

  double _standing(int x, int y) =>
      13 *
      Curves.easeOutBack.transform(
        ((this(_stand) * 2.5 - .021 * (40 - x) - .1 * (8 - y)) / .75).clamp(
          0,
          1,
        ),
      );

  /// The strip the audience looks after: nine rows of the code on a sliver
  /// of card, its corner at [pose], [unit] to a tile.
  void evidence(
    Matrix4 pose,
    double unit, {
    required double thick,
    required double Function(int x, int y) rise,
    bool smooth = true,
  }) {
    final card = RRect.fromLTRBR(0, 0, 41 * unit, 9 * unit, Radius.zero);
    if (thick > .2) sides(pose, card, thick, _sun, glow: .7);
    within(pose, () => c.drawRRect(card, p..color = _paper));
    tiles(pose, unit, _Wallet.evidence.strip, rise, smooth: smooth);
  }

  void strip() {
    broadcast();
    if (this(_lift) > 0) _liftedStrip();
    final descent = this(_descend);
    if (descent > 0) _depth(descent);
    final shut = sin(pi * this(_shutter));
    if (shut <= 0) return;
    for (final side in [-1, 1]) {
      c.drawRect(
        Rect.fromLTWH(0, side < 0 ? 0 : 1080 - 540 * shut, 1920, 540 * shut),
        p..color = const Color(0xFF02030F),
      );
    }
  }

  /// What is far or very near goes out of focus and dark.
  void _depth(double amount) {
    final deep = dark ? const Color(0xFF03051C) : const Color(0xFF20349A);
    fill(
      const Rect.fromLTWH(0, 0, 1920, 1080),
      const Offset(860, 0),
      const Offset(1010, 1080),
      [
        deep.withValues(alpha: (dark ? .93 : .5) * amount),
        deep.withValues(alpha: (dark ? .3 : .06) * amount),
        deep.withValues(alpha: 0),
        deep.withValues(alpha: (dark ? .88 : .3) * amount),
      ],
      const [0, .3, .52, 1],
    );
  }
}
