part of "heist.dart";

/// The remote control: the dial of the vault again, now the replay wheel,
/// under a key to stop the tape.
extension _Remote on _Frame {
  void remote(
    Matrix4 pose, {
    required double wound,
    required double pressed,
    double lit = 0,
  }) {
    final body = RRect.fromLTRBR(
      -390,
      -400,
      390,
      900,
      const Radius.circular(110),
    );
    sides(pose, body, 120, const Color(0xFF3148C8));
    within(pose, () {
      c.drawImageRect(
        _handset[dark],
        const Rect.fromLTWH(0, 0, 800, 1320),
        const Rect.fromLTRB(-400, -410, 400, 910),
        Paint()..filterQuality = FilterQuality.medium,
      );
    });
    final key = RRect.fromLTRBR(-288, -64, 288, 64, const Radius.circular(38));
    final cap = pose.moved(0, -262, 44 - 34 * pressed);
    within(pose.moved(0, -262), () => shadow(key, 30 - 26 * pressed));
    sides(cap, key, 44 - 34 * pressed, const Color(0xFFB8301F));
    within(cap, () {
      c.drawRRect(
        key,
        Paint()
          ..shader =
              ui.Gradient.linear(const Offset(0, -64), const Offset(0, 64), [
                Color.lerp(const Color(0xFFFF8A55), _white, .5 * lit)!,
                Color.lerp(_red, _sun, .5 * lit)!,
              ]),
      );
      words("STOP", 92, _night, 46, -2, number: true, weight: 800);
      c.drawRect(const Rect.fromLTRB(-164, -30, -104, 30), p..color = _night);
    });
    dial(pose.moved(0, 176)..scaleByDouble(.84, .84, .84, 1), wound, .62);
  }
}

final _handset = _Kept(800, 1320, (f) {
  final body = RRect.fromLTRBR(
    -390,
    -400,
    390,
    900,
    const Radius.circular(110),
  );
  f.c
    ..translate(400, 410)
    ..drawRRect(body, f.p..color = f.dark ? const Color(0xFFB4CCFF) : _core)
    ..drawRRect(
      body.deflate(6),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(-300, -400),
          const Offset(300, 800),
          f.dark
              ? const [Color(0xFF4A6BF5), Color(0xFF2B37B0), Color(0xFF181A5C)]
              : const [Color(0xFF6488FF), Color(0xFF4A6EFF), Color(0xFF3C5CEB)],
          const [0, .4, 1],
        ),
    )
    ..drawRRect(
      body.deflate(30),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = const Color(0xFF1F2B9C),
    )
    ..drawRRect(
      body.deflate(34),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0x887F9BFF),
    );
});

/// What the presenter works on the remote: the key that stops the tape and
/// the wheel that moves it by hand.
class _TapeControls extends StatelessWidget {
  const _TapeControls(this.presentor);

  final Presentor presentor;

  void _hold(double? Function(double at, {required bool held}) decide) =>
      presentor.scripts.play(
        act((tx) {
          final held = tx.read(_held);
          tx.set(
            _held,
            decide(held ?? tx.read(_play.done), held: held != null),
          );
          return nothing;
        }),
      );

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned(
        left: 1480,
        top: 580,
        width: 400,
        height: 116,
        child: SlideButton(
          label: "Stop the tape or let it run",
          onTap: () => _hold((at, {required held}) => held ? null : at),
        ),
      ),
      Positioned(
        left: 1500,
        top: 720,
        width: 400,
        height: 360,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragUpdate: (drag) => _hold(
            (at, {required held}) => (at + drag.delta.dx / 1400).clamp(0, 1),
          ),
        ),
      ),
    ],
  );
}
