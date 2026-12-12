import "dart:math" as math;
import "dart:ui" as ui;

import "package:material_ui/material_ui.dart";
import "package:path_parsing/path_parsing.dart";
import "package:presentor/presentor.dart";
import "package:presentor_tour/logo_data.dart";

/// The AI agents whose official logos the tour shows, in the order they
/// stand in a row.
enum Agent {
  claude(claudePath, Size(248, 248)),
  codex(openaiPath, Size(716, 716)),
  gemini(geminiPath, Size(28, 28));

  const Agent(this.data, this.viewBox);

  /// The path data of the logo's SVG.
  final String data;

  /// The view box of the logo's SVG.
  final Size viewBox;

  /// The logo's outline in its view box, parsed once.
  Path get path => _paths[this] ??= _parse(data);

  static final _paths = <Agent, Path>{};
}

Path _parse(String data) {
  final proxy = _PathProxy();
  writeSvgPathDataToPath(data, proxy);
  return proxy.path;
}

class _PathProxy extends PathProxy {
  final path = Path();

  @override
  void close() => path.close();

  @override
  void cubicTo(
    double x1,
    double y1,
    double x2,
    double y2,
    double x3,
    double y3,
  ) => path.cubicTo(x1, y1, x2, y2, x3, y3);

  @override
  void lineTo(double x, double y) => path.lineTo(x, y);

  @override
  void moveTo(double x, double y) => path.moveTo(x, y);
}

/// The official logo of [agent], filled as its SVG fills it, as large as
/// [size].
class AgentLogo extends StatelessWidget {
  const AgentLogo(this.agent, {this.size = 72, super.key});

  final Agent agent;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: _LogoPainter(
        agent,
        dark: Theme.of(context).brightness == Brightness.dark,
      ),
    ),
  );
}

class _LogoPainter extends CustomPainter {
  _LogoPainter(this.agent, {required this.dark});

  final Agent agent;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.inspectAs("${agent.name} logo");
    // The files pad their shapes differently inside their view boxes, so
    // each is fitted by the shape itself, to look the same size.
    final shape = agent.path.getBounds();
    final scale = math.min(
      size.width / shape.width,
      size.height / shape.height,
    );
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..scale(scale)
      ..translate(-shape.center.dx, -shape.center.dy);
    canvas.drawPath(agent.path, _paint(agent.viewBox));
    canvas.restore();
  }

  Paint _paint(Size view) => switch (agent) {
    // The colour of claude.svg.
    Agent.claude => Paint()..color = const Color(0xFFD97757),
    // The Blossom is black on light, and white on dark as the pack's
    // white file draws it.
    Agent.codex =>
      Paint()..color = dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000),
    // The radial gradient of gemini.svg, with its gradientTransform.
    Agent.gemini =>
      Paint()
        ..shader = ui.Gradient.radial(
          Offset.zero,
          1,
          const [Color(0xFF9168C0), Color(0xFF5684D1), Color(0xFF1BA1E3)],
          const [0.0671246, 0.342551, 0.672076],
          TileMode.clamp,
          (Matrix4.identity()
                ..translateByDouble(2.77876, 11.3795, 0, 1)
                ..rotateZ(18.6832 * 3.141592653589793 / 180)
                ..scaleByDouble(29.8025, 238.737, 1, 1))
              .storage,
        ),
  };

  @override
  bool shouldRepaint(_LogoPainter old) =>
      old.agent != agent || old.dark != dark;
}

/// The three agents' logos side by side.
class AgentLogos extends StatelessWidget {
  const AgentLogos({this.size = 72, this.gap = 28, super.key});

  final double size;
  final double gap;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final (index, agent) in Agent.values.indexed) ...[
        if (index > 0) SizedBox(width: gap),
        AgentLogo(agent, size: size),
      ],
    ],
  );
}
