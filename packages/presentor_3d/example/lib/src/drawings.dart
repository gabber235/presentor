part of "../network_switch.dart";

final _card = BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(12),
  border: Border.all(color: _ink.withValues(alpha: .25), width: 2),
);

const _words = TextStyle(
  color: _ink,
  fontSize: 30,
  fontWeight: FontWeight.w600,
);

class _Name extends StatelessWidget {
  const _Name(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    decoration: _card,
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
    child: Text(text, style: _words),
  );
}

/// What is printed on the sheet: the devices of the diagram.
class _DiagramDrawing extends StatelessWidget {
  const _DiagramDrawing();

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: _paper,
    child: Stack(
      children: [
        for (final device in _devices)
          Positioned.fromRect(
            rect: Rect.fromCenter(
              center: Offset(device.x, _row),
              width: 180,
              height: 180,
            ),
            child: DecoratedBox(
              decoration: const BoxDecoration(
                color: Color(0xffdce9ea),
                shape: BoxShape.circle,
              ),
              child: Icon(device.icon, size: 92, color: _ink),
            ),
          ),
      ],
    ),
  );
}

/// The sign of a switch: arrows both ways.
class _SwitchIcon extends StatelessWidget {
  const _SwitchIcon();

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: _steel,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.arrow_back, size: 120, color: Colors.white),
        SizedBox(width: 40),
        Icon(Icons.arrow_forward, size: 120, color: Colors.white),
      ],
    ),
  );
}

class _TrafficChart extends StatelessWidget {
  const _TrafficChart();

  @override
  Widget build(BuildContext context) => Container(
    width: 330,
    height: 190,
    padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
    decoration: _card,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text("Traffic", style: _words),
        Expanded(
          child: ConsumerBuilder(
            builder: (context, ref) => CustomPaint(
              painter: _TrafficLine(ref.watch(_traffic)),
              size: Size.infinite,
            ),
          ),
        ),
      ],
    ),
  );
}

class _TrafficLine extends CustomPainter {
  const _TrafficLine(this.time);

  final double time;

  @override
  void paint(Canvas canvas, Size size) {
    final points = [
      for (var step = 0; step <= 60; step++)
        if (time * .5 - (60 - step) * .05 case final t)
          Offset(
            size.width * step / 60,
            size.height * (.5 - .28 * sin(t * 2.1) - .16 * sin(t * 5.3 + 1)),
          ),
    ];
    canvas.drawPath(
      Path()..addPolygon(points, false),
      Paint()
        ..color = _steel
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_TrafficLine old) => old.time != time;
}

/// The grain of the desk.
class _WoodDrawing extends StatelessWidget {
  const _WoodDrawing();

  @override
  Widget build(BuildContext context) => const CustomPaint(painter: _Grain());
}

class _Grain extends CustomPainter {
  const _Grain();

  static const _dark = Color(0xff6b4129);
  static const _light = Color(0xffb07a55);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(const Color(0xff8f6042), BlendMode.src);
    final random = Random(7);
    for (var at = 0; at < 1500; at++) {
      final long = 700 + random.nextDouble() * 3400;
      final sway = 14 * (random.nextDouble() - .5);
      canvas
        ..save()
        ..translate(
          random.nextDouble() * size.width - 700,
          random.nextDouble() * size.height,
        )
        ..drawPath(
          Path()..cubicTo(long / 3, sway, long * 2 / 3, -sway, long, sway / 2),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2 + random.nextDouble() * 9
            ..color = Color.lerp(
              _dark,
              _light,
              random.nextDouble(),
            )!.withValues(alpha: .16 + random.nextDouble() * .2),
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_Grain old) => false;
}
