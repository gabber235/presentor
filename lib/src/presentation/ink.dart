import "package:flutter/foundation.dart" show internal;
import "package:flutter/gestures.dart";
import "package:flutter/scheduler.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// What pointing at the slides does, besides nothing.
enum PresenterTool {
  /// Shows a red dot where the mouse or a finger points.
  laser,

  /// Draws red lines on the slide.
  pen,
}

/// The lines drawn on each slide with the [PresenterTool.pen], so each
/// slide shows its own drawing again when the presenter comes back to it,
/// and where the [PresenterTool.laser] points.
///
/// Points are in the coordinates of the [InkLayer], which uses the canvas
/// units of the slides, so drawings stay in place when the window resizes.
/// Every [InkLayer] of the same ink shows the same lines and laser dot, such
/// as the slides and the live picture in the presenter view, and drawing or
/// pointing in either shows in both.
class SlideInk extends ChangeNotifier {
  final _strokes = <int, List<List<Offset>>>{};
  final _laser = _Laser();

  /// Where the laser points, or `null` while it points nowhere.
  Offset? get laserPoint => _laser.point;

  /// Tells when the laser moves and while its trail fades.
  Listenable get laser => _laser;

  /// Has the laser point at [point], or nowhere, as when it is pointed in
  /// another window of the talk.
  void pointAt(Offset? point) =>
      point == null ? _laser.lift() : _laser.moveTo(point);

  @override
  void dispose() {
    _laser.dispose();
    super.dispose();
  }

  /// The lines on [slide], each a list of points in the order drawn.
  List<List<Offset>> strokesOf(int slide) => _strokes[slide] ?? const [];

  /// Clears what is drawn at [slide] of a talk of [slides] slides. Past the
  /// last one it clears the last when nothing is drawn on the end itself,
  /// since the presenter view goes on showing that slide with its drawing.
  @internal
  void clearShown(int slide, {required int slides}) {
    final isPastLast = slide >= slides && strokesOf(slide).isEmpty;
    clear(isPastLast ? slides - 1 : slide);
  }

  /// Starts a new line on [slide] at [point].
  void startStroke(int slide, Offset point) {
    _strokes.putIfAbsent(slide, () => []).add([point]);
    notifyListeners();
  }

  /// Adds [point] to the line on [slide] that was started last.
  void extendStroke(int slide, Offset point) {
    final stroke = _strokes[slide]?.lastOrNull;
    if (stroke == null) return;
    stroke.add(point);
    notifyListeners();
  }

  /// Removes every line from [slide].
  void clear(int slide) {
    if (_strokes.remove(slide) == null) return;
    notifyListeners();
  }
}

/// Shows the [ink] of [slide] and, while a [tool] is picked, turns mouse,
/// pen and touch input into a laser dot or new lines.
///
/// Without a tool, input passes through to the slide. With one, this layer
/// takes all pointer input, so place it on top of the slides and turn off
/// anything else that reacts to drags, such as the [Swiper].
class InkLayer extends StatefulWidget {
  /// Creates the layer for [slide].
  const InkLayer({
    required this.ink,
    required this.slide,
    this.tool,
    super.key,
  });

  /// The drawings of every slide.
  final SlideInk ink;

  /// The index of the slide whose drawing is shown.
  final int slide;

  /// The tool picked, or `null` to let pointers through to the slide.
  final PresenterTool? tool;

  @override
  State<InkLayer> createState() => _InkLayerState();
}

class _InkLayerState extends State<InkLayer>
    with SingleTickerProviderStateMixin {
  late final _ticker = createTicker(_tick);

  _Laser get _laser => widget.ink._laser;

  @override
  void initState() {
    super.initState();
    _laser.addListener(_fade);
  }

  @override
  void didUpdateWidget(InkLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ink != widget.ink) {
      oldWidget.ink._laser.removeListener(_fade);
      _laser.addListener(_fade);
    }
    if (widget.tool != PresenterTool.laser) _laser.clear();
  }

  @override
  void dispose() {
    _laser.removeListener(_fade);
    _ticker.dispose();
    super.dispose();
  }

  /// Fades the trail of a laser pointed anywhere, also in another tab.
  void _fade() {
    if (_laser.isMoving && !_ticker.isActive) _ticker.start();
  }

  void _tick(Duration elapsed) {
    _laser.age();
    if (!_laser.isMoving) _ticker.stop();
  }

  void _point(PointerEvent event) => _laser.moveTo(event.localPosition);

  /// A finger or a pen leaves no dot behind when lifted; a mouse keeps it
  /// until it leaves the slides.
  void _lift(PointerEvent event) {
    if (event.kind == PointerDeviceKind.mouse) return;
    _laser.lift();
  }

  @override
  Widget build(BuildContext context) {
    final paint = CustomPaint(
      size: Size.infinite,
      painter: _InkPainter(ink: widget.ink, slide: widget.slide),
    );
    final ink = widget.ink;
    final slide = widget.slide;
    return switch (widget.tool) {
      null => IgnorePointer(child: paint),
      PresenterTool.laser => MouseRegion(
        cursor: SystemMouseCursors.none,
        onHover: _point,
        onExit: (_) => _laser.lift(),
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _point,
          onPointerMove: _point,
          onPointerUp: _lift,
          onPointerCancel: _lift,
          child: paint,
        ),
      ),
      PresenterTool.pen => MouseRegion(
        cursor: SystemMouseCursors.precise,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (event) => ink.startStroke(slide, event.localPosition),
          onPointerMove: (event) =>
              ink.extendStroke(slide, event.localPosition),
          child: paint,
        ),
      ),
    };
  }
}

/// Where the laser points, and the recent points of its path, which fade
/// out over [_trailTime] so the audience can follow a moving dot.
///
/// Its time is the time stamp of the last frame, which all windows share, so
/// the trail fades the same whichever [InkLayer] is pointed at.
class _Laser extends ChangeNotifier {
  Offset? point;
  final trail = <({Offset point, Duration at})>[];

  Duration get _now => SchedulerBinding.instance.currentSystemFrameTimeStamp;

  /// Whether the trail is still fading, so it needs frames.
  bool get isMoving => trail.isNotEmpty;

  /// How far each trail point has faded, from 0 (new) to 1 (gone).
  double fadeOf(Duration at) =>
      ((_now - at).inMicroseconds / _trailTime.inMicroseconds).clamp(0, 1);

  void moveTo(Offset next) {
    point = next;
    trail.add((point: next, at: _now));
    notifyListeners();
  }

  void lift() {
    point = null;
    notifyListeners();
  }

  void clear() {
    point = null;
    trail.clear();
    notifyListeners();
  }

  /// Drops the points of the trail that have faded out by this frame.
  void age() {
    final now = _now;
    trail.removeWhere((entry) => now - entry.at > _trailTime);
    notifyListeners();
  }
}

const _trailTime = Duration(milliseconds: 280);

/// The width of a drawn line and the radius of the laser dot, in canvas
/// units.
const _penWidth = 6.0;
const _laserRadius = 11.0;

class _InkPainter extends CustomPainter {
  _InkPainter({required this.ink, required this.slide})
    : super(repaint: Listenable.merge([ink, ink._laser]));

  final SlideInk ink;
  final int slide;

  _Laser get laser => ink._laser;

  @override
  void paint(Canvas canvas, Size size) {
    _paintInk(canvas);
    _paintLaser(canvas);
  }

  /// Every line in [ChromeColors.ink] over a faint light halo, so it reads
  /// on dark slides as well as light ones.
  void _paintInk(Canvas canvas) {
    Paint stroke(Color color, double width) => Paint()
      ..color = color
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final halo = stroke(Colors.white.withValues(alpha: 0.55), _penWidth + 4);
    final pen = stroke(ChromeColors.ink, _penWidth);
    for (final line in ink.strokesOf(slide)) {
      final path = line.length == 1
          ? (Path()..addOval(
              Rect.fromCircle(center: line.single, radius: _penWidth / 4),
            ))
          : line.smoothPath;
      canvas
        ..drawPath(path, halo)
        ..drawPath(path, pen);
    }
  }

  /// A fading trail, a soft glow, the red dot and a bright core.
  void _paintLaser(Canvas canvas) {
    final trail = laser.trail;
    if (trail.length > 1) {
      // One translucent layer, so the overlapping ends of the segments do
      // not add up into beads.
      canvas.saveLayer(
        null,
        Paint()..color = Colors.white.withValues(alpha: 0.45),
      );
      for (var index = 1; index < trail.length; index++) {
        final fade = laser.fadeOf(trail[index].at);
        canvas.drawLine(
          trail[index - 1].point,
          trail[index].point,
          Paint()
            ..color = ChromeColors.ink
            ..strokeWidth = _laserRadius * 1.4 * (1 - fade)
            ..strokeCap = StrokeCap.round,
        );
      }
      canvas.restore();
    }

    final point = laser.point;
    if (point == null) return;
    canvas
      ..drawCircle(
        point,
        _laserRadius * 2.2,
        Paint()
          ..color = ChromeColors.ink.withValues(alpha: 0.3)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
      )
      ..drawCircle(point, _laserRadius, Paint()..color = ChromeColors.ink)
      ..drawCircle(
        point,
        _laserRadius * 0.4,
        Paint()..color = Colors.white.withValues(alpha: 0.85),
      );
  }

  @override
  bool shouldRepaint(_InkPainter oldDelegate) =>
      oldDelegate.ink != ink || oldDelegate.slide != slide;
}

extension on List<Offset> {
  /// A path through these points that curves through the middle of each
  /// pair, so a line drawn from a few pointer events looks smooth.
  Path get smoothPath {
    final path = Path()..moveTo(first.dx, first.dy);
    for (var index = 1; index < length - 1; index++) {
      final point = this[index];
      final middle = Offset.lerp(point, this[index + 1], 0.5)!;
      path.quadraticBezierTo(point.dx, point.dy, middle.dx, middle.dy);
    }
    return path..lineTo(last.dx, last.dy);
  }
}
