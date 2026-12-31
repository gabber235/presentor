import "dart:math";
import "dart:typed_data";
import "dart:ui" as ui show Image, PictureRecorder;
import "dart:ui" show VertexMode, Vertices;

import "package:flutter/foundation.dart" show listEquals;
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/src/axes.dart";
import "package:presentor_3d/src/render/space_view.dart";
import "package:presentor_3d/src/shape.dart";
import "package:presentor_3d/src/shot.dart";
import "package:presentor_3d/src/studio/handles.dart";
import "package:presentor_3d/src/studio/path_knob.dart";
import "package:vector_math/vector_math.dart" show Vector3;

/// The way of a camera from above around where it is now, over what stands
/// there. The camera and where it looks are dragged on it.
class PathMap extends StatefulWidget {
  /// Creates the map of the path of the space of [view] at [moment].
  const PathMap(this.view, this.edit, this.moment, {super.key});

  /// The space on the slide.
  final RenderSpace view;

  /// The changes of the path.
  final KnobEdit<PathEdits> edit;

  /// Where on the path the camera is.
  final PathMoment moment;

  @override
  State<PathMap> createState() => _PathMapState();
}

class _PathMapState extends State<PathMap> {
  static const _height = 168.0;

  bool _isHeld = false;
  ({Rect rect, double seconds})? _part;
  _GroundPicture? _ground;

  @override
  void dispose() {
    _ground?.dispose();
    super.dispose();
  }

  /// The part of the page around the way to the shot of now, with what the
  /// camera looks at. The next shot can be much farther away, and then only
  /// the way to it is seen. While something is dragged it stays as it is, and
  /// at one moment it does so for as long as all of that is on it.
  Rect _partOf(PathTool tool) {
    final now = widget.moment.seconds;
    if (_part case final part? when _isHeld) return part.rect;
    final path = widget.moment.path;
    final from = tool.at == 0 ? now : path.legs[tool.at - 1].start;
    final until = max(now, from);
    final eyes = [
      for (var step = 0; step <= 12; step++)
        _onPage(tool.sightAt(from + (until - from) * step / 12).eye),
      _onPage(tool.sightAt(now).eye),
      _onPage(tool.sightAt(now).middle),
      _onPage(tool.view.sightOf(tool.moment.seen(path.shots[tool.at])).eye),
    ];
    var box = Rect.fromPoints(eyes.first, eyes.first);
    for (final eye in eyes) {
      box = box.expandToInclude(Rect.fromPoints(eye, eye));
    }
    if (_part case (:final rect, :final seconds)
        when seconds == now &&
            rect.contains(box.topLeft) &&
            rect.contains(box.bottomRight)) {
      return rect;
    }
    final least = tool.sightAt(now).distance * .9 / unitsPerPixel;
    final rect = Rect.fromCenter(
      center: box.center,
      width: max(box.width * 1.35, least),
      height: max(box.height * 1.35, least),
    );
    _part = (rect: rect, seconds: now);
    return rect;
  }

  /// What stands in the space, drawn once for as long as it stands there.
  _GroundPicture _groundOf(RenderSpace view, Rect part, Size size) {
    final next = _GroundPicture(
      [
        for (final stance in view.stances)
          if (stance.presence >= .5)
            (
              Float64List.fromList(stance.onPage.storage),
              _Ground.of(stance, view),
            ),
      ],
      part,
      size,
      MediaQuery.devicePixelRatioOf(context),
    );
    if (_ground case final ground? when ground.shows(next)) return ground;
    _ground?.dispose();
    return _ground = next;
  }

  static Offset _onPage(Vector3 point) =>
      Offset(point.x, point.z) / unitsPerPixel;

  @override
  Widget build(BuildContext context) {
    final tool = PathTool(widget.view, widget.moment);
    final part = _partOf(tool);
    return Listener(
      onPointerDown: (_) => _isHeld = true,
      onPointerUp: (_) => setState(() => _isHeld = false),
      onPointerCancel: (_) => setState(() => _isHeld = false),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(7),
        child: ColoredBox(
          color: StudioColors.field,
          child: SizedBox(
            height: _height,
            child: LayoutBuilder(
              builder: (context, box) => _map(tool, part, box.biggest),
            ),
          ),
        ),
      ),
    );
  }

  Widget _map(PathTool tool, Rect part, Size size) {
    final scale = part.scaleIn(size);
    Offset at(Offset page) =>
        size.center(Offset.zero) + (page - part.center) * scale;
    final now = tool.sightAt(widget.moment.seconds);
    final eye = at(_onPage(now.eye));
    final reach = min(
      size.shortestSide * .36,
      now.distance / unitsPerPixel * scale,
    );
    final ahead = _onPage(-now.back);
    final way = ahead.distance < 1e-6 ? Offset.zero : ahead / ahead.distance;
    final level = Offset(now.right.x, now.right.z);
    return KnobGrips(
      children: [
        CustomPaint(
          painter: _MapPainter(
            ground: _groundOf(tool.view, part, size),
            path: widget.moment.path,
            seconds: widget.moment.seconds,
            tool: tool,
            at: at,
          ),
        ),
        CustomPaint(
          painter: _CameraPainter(eye, way, now.lens * 16 / 9, max(reach, 26)),
        ),
        KnobGrip(
          key: const ValueKey("place"),
          widget.edit.called("Camera"),
          icon: Icons.videocam_rounded,
          at: (_) => eye,
          move: (edits, to) {
            final by = (to - eye) / scale * unitsPerPixel;
            final aside = by.dx * level.dx + by.dy * level.dy;
            final along = by.dx * way.dx + by.dy * way.dy;
            return tool.made(edits, (now) {
              final ahead = (now.back.scaled(-1)..y = 0).normalized();
              return now.shifted(now.right.scaled(aside) + ahead.scaled(along));
            });
          },
        ),
        KnobGrip(
          key: const ValueKey("ahead"),
          widget.edit.called("Looks to"),
          anchor: Alignment.center,
          at: (_) => eye + way * max(reach, 26),
          move: (edits, to) {
            final turned = (to - eye).direction - way.direction;
            return tool.made(edits, (now) => now.turnedBy(-turned));
          },
        ),
      ],
    );
  }
}

extension on Rect {
  /// How large a pixel of the page is on a map of [size] that shows this part
  /// of it.
  double scaleIn(Size size) => min(size.width / width, size.height / height);
}

/// Draws the way of the camera over what stands in the space.
class _MapPainter extends CustomPainter {
  _MapPainter({
    required this.ground,
    required this.path,
    required this.seconds,
    required this.tool,
    required this.at,
  });

  final _GroundPicture ground;
  final ShotPath path;
  final double seconds;
  final PathTool tool;
  final Offset Function(Offset page) at;

  static const _steps = 160;

  @override
  void paint(Canvas canvas, Size size) {
    ground.paint(canvas);
    if (path.legs.isEmpty) return;
    Offset eyeAt(double second) =>
        at(_PathMapState._onPage(tool.sightAt(second).eye));
    void draw(Iterable<Offset> way, Color color, double width) =>
        canvas.drawPath(
          lineThrough(way.toList()),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = width
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..color = color,
        );
    final KnobSpan(:start, :end) = tool.nearby;
    final way = [
      for (var step = 0; step <= _steps; step++)
        if (start + (end - start) * step / _steps case final second)
          (second, eyeAt(second)),
    ];
    draw(way.map((it) => it.$2), const Color(0x59FFFFFF), 1.5);
    if (tool.at > 0) {
      final span = path.spanOf(tool.at - 1);
      draw(
        [
          eyeAt(span.start),
          for (final (second, eye) in way)
            if (second > span.start && second < span.end) eye,
          eyeAt(span.end),
        ],
        StudioColors.accent,
        2.5,
      );
    }
    for (final (index, shot) in path.shots.indexed) {
      if ((index - tool.at).abs() > 1) continue;
      final eye = tool.view.sightOf(tool.moment.seen(shot)).eye;
      final isNow = index == tool.at;
      canvas.drawCircle(
        at(_PathMapState._onPage(eye)),
        isNow ? 4 : 3,
        Paint()..color = isNow ? StudioColors.accent : const Color(0xB3FFFFFF),
      );
    }
  }

  @override
  bool shouldRepaint(_MapPainter old) => true;
}

/// All that stands in a space, seen from above, as one picture.
class _GroundPicture {
  _GroundPicture(this.all, this.part, this.size, this.sharpness);

  /// What there is, each with where it stands.
  final List<(Float64List, _Ground)> all;

  /// The part of the page that shows.
  final Rect part;

  /// How large the map is, and how many pixels of the screen one of it takes.
  final Size size;
  final double sharpness;

  late final ui.Image _image = _drawn();

  /// Whether [other] would look the same.
  bool shows(_GroundPicture other) =>
      part == other.part &&
      size == other.size &&
      sharpness == other.sharpness &&
      all.length == other.all.length &&
      all.indexed.every((it) {
        final (index, (onPage, ground)) = it;
        final (there, same) = other.all[index];
        return identical(ground, same) && listEquals(onPage, there);
      });

  void paint(Canvas canvas) => canvas.drawImageRect(
    _image,
    Offset.zero & size * sharpness,
    Offset.zero & size,
    Paint()..filterQuality = FilterQuality.low,
  );

  void dispose() => _image.dispose();

  /// Whether what is in [box] tells something on the map. What reaches far
  /// beyond it, such as the ground itself, does not.
  bool _tells(Rect box, Float64List onPage) {
    final there = MatrixUtils.transformRect(
      Matrix4.fromFloat64List(onPage),
      box,
    );
    final seen = size / part.scaleIn(size);
    return there.overlaps(
          Rect.fromCenter(
            center: part.center,
            width: seen.width,
            height: seen.height,
          ),
        ) &&
        there.shortestSide <= seen.longestSide * 3;
  }

  ui.Image _drawn() {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(sharpness)
      ..translate(size.width / 2, size.height / 2)
      ..scale(part.scaleIn(size))
      ..translate(-part.center.dx, -part.center.dy)
      // All of it once, as one shape, and then what lies over each other.
      ..saveLayer(null, Paint()..color = const Color(0x24FFFFFF));
    void draw(void Function(_Ground ground, Float64List onPage) one) {
      for (final (onPage, ground) in all) {
        canvas
          ..save()
          ..transform(onPage);
        one(ground, onPage);
        canvas.restore();
      }
    }

    draw((ground, onPage) {
      for (final (box, body) in ground.bodies) {
        if (!_tells(box, onPage)) continue;
        canvas.drawVertices(
          body,
          BlendMode.dst,
          Paint()..color = const Color(0xFFFFFFFF),
        );
      }
    });
    canvas.restore();
    draw((ground, onPage) {
      for (final (box, outline) in ground.outlines) {
        if (!_tells(box, onPage)) continue;
        canvas.drawPath(outline, Paint()..color = const Color(0x0CFFFFFF));
      }
    });
    final picture = recorder.endRecording();
    final image = picture.toImageSync(
      (size.width * sharpness).ceil(),
      (size.height * sharpness).ceil(),
    );
    picture.dispose();
    return image;
  }
}

/// What a shape covers, seen from above: its bodies as triangles, and the
/// outlines of what is flat enough to have one.
class _Ground {
  factory _Ground.of(Stance stance, RenderSpace view) {
    final shape = stance.shape;
    if (shape is! ModelShape) {
      return _known[shape] ??= _Ground._(
        [for (final form in shape.rough) _bodies[form.corners] ??= _body(form)],
        [
          for (final (outline, _) in shape.footprint)
            (outline.getBounds(), outline),
        ],
      );
    }
    final (middle, reach) = view.boundsOf(stance);
    final at = _PathMapState._onPage(middle);
    if (_models[shape] case (
      final where,
      final wide,
      final ground,
    ) when where == at && wide == reach) {
      return ground;
    }
    Offset around(int step) =>
        at + Offset.fromDirection(step * pi / 12, reach / unitsPerPixel);
    final ground = _Ground._([
      _flat([
        for (var step = 0; step < 24; step++) ...[
          at,
          around(step),
          around(step + 1),
        ],
      ]),
    ], const []);
    _models[shape] = (at, reach, ground);
    return ground;
  }

  const _Ground._(this.bodies, this.outlines);

  static final _known = Expando<_Ground>();
  static final _models = Expando<(Offset, double, _Ground)>();
  static final _bodies = Expando<(Rect, Vertices)>();

  final List<(Rect, Vertices)> bodies;
  final List<(Rect, Path)> outlines;

  static (Rect, Vertices) _body(RoughForm form) {
    final corners = form.corners;
    return _flat([
      for (var at = 0; at < corners.length; at += 3)
        Offset(corners[at], corners[at + 2]) / unitsPerPixel,
    ]);
  }

  static (Rect, Vertices) _flat(List<Offset> spots) {
    var box = Rect.fromPoints(spots.first, spots.first);
    for (final spot in spots) {
      box = box.expandToInclude(Rect.fromPoints(spot, spot));
    }
    return (box, Vertices(VertexMode.triangles, spots));
  }
}

/// Draws what the camera has in its picture.
class _CameraPainter extends CustomPainter {
  const _CameraPainter(this.eye, this.way, this.wide, this.reach);

  final Offset eye;
  final Offset way;
  final double wide;
  final double reach;

  @override
  void paint(Canvas canvas, Size size) {
    if (way == Offset.zero) return;
    final half = wide / 2 * pi / 180;
    canvas.drawPath(
      Path()
        ..moveTo(eye.dx, eye.dy)
        ..arcTo(
          Rect.fromCircle(center: eye, radius: reach),
          way.direction - half,
          half * 2,
          false,
        )
        ..close(),
      Paint()..color = StudioColors.accent.withValues(alpha: .20),
    );
  }

  @override
  bool shouldRepaint(_CameraPainter old) =>
      old.eye != eye ||
      old.way != way ||
      old.wide != wide ||
      old.reach != reach;
}
