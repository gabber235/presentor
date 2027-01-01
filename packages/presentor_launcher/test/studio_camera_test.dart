import "dart:math";

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

import "knob_studio.dart";

const _canvas = Size(320, 180);

typedef _Point = ({double x, double y, double z});

extension on _Point {
  _Point operator +(_Point other) =>
      (x: x + other.x, y: y + other.y, z: z + other.z);
  _Point operator -(_Point other) => this + other * -1;
  _Point operator *(double by) => (x: x * by, y: y * by, z: z * by);
  double dot(_Point other) => x * other.x + y * other.y + z * other.z;
  _Point cross(_Point other) => (
    x: y * other.z - z * other.y,
    y: z * other.x - x * other.z,
    z: x * other.y - y * other.x,
  );
  _Point get unit => this * (1 / sqrt(dot(this)));
}

/// Where a camera stands, what it looks at, and how wide it sees: seven
/// numbers that are one value.
class _Camera {
  const _Camera(this.eye, this.target, this.angle);

  final _Point eye;
  final _Point target;
  final double angle;

  _Point get _ahead => (target - eye).unit;
  _Point get _right => _ahead.cross((x: 0, y: 1, z: 0)).unit;
  _Point get _up => _right.cross(_ahead);
  double get _scale => _canvas.height / 2 / tan(angle * pi / 360);

  /// Where [point] shows on the slide.
  Offset project(_Point point) {
    final from = point - eye;
    final depth = from.dot(_ahead);
    return _canvas.center(Offset.zero) +
        Offset(from.dot(_right), -from.dot(_up)) * (_scale / depth);
  }

  /// The camera moved sideways, so [point] shows at [at].
  _Camera showing(_Point point, Offset at) {
    final depth = (point - eye).dot(_ahead);
    final by = (project(point) - at) * (depth / _scale);
    final shift = _right * by.dx - _up * by.dy;
    return _Camera(eye + shift, target + shift, angle);
  }
}

const _satellite = (x: 1.0, y: 0.5, z: 0.0);

class _CameraKind extends KnobKind<_Camera> {
  const _CameraKind();

  @override
  _Camera load(Object saved) => switch (saved) {
    [
      final num a,
      final num b,
      final num c,
      final num d,
      final num e,
      final num f,
      final num angle,
    ] =>
      _Camera(
        (x: a.toDouble(), y: b.toDouble(), z: c.toDouble()),
        (x: d.toDouble(), y: e.toDouble(), z: f.toDouble()),
        angle.toDouble(),
      ),
    _ => throw const FormatException("A camera has seven numbers"),
  };

  @override
  Object save(_Camera camera) => [
    for (final point in [camera.eye, camera.target]) ...[
      point.x,
      point.y,
      point.z,
    ],
    camera.angle,
  ];

  @override
  Widget control(BuildContext context, KnobEdit<_Camera> edit) {
    Widget point(
      String label,
      _Point Function(_Camera) read,
      _Camera Function(_Camera, _Point) write,
    ) {
      final part = edit.part(read, write, label: label);
      return KnobControl(
        part,
        child: Row(
          spacing: 4,
          children: [
            for (final (axis, read, write)
                in <
                  (
                    String,
                    double Function(_Point),
                    _Point Function(_Point, double),
                  )
                >[
                  ("X", (p) => p.x, (p, to) => (x: to, y: p.y, z: p.z)),
                  ("Y", (p) => p.y, (p, to) => (x: p.x, y: to, z: p.z)),
                  ("Z", (p) => p.z, (p, to) => (x: p.x, y: p.y, z: to)),
                ])
              Expanded(
                child: KnobNumber(
                  part.part(read, write, label: axis),
                  lead: axis,
                  step: 0.1,
                ),
              ),
          ],
        ),
      );
    }

    return Column(
      children: [
        point(
          "Stands",
          (c) => c.eye,
          (c, to) => _Camera(to, c.target, c.angle),
        ),
        point(
          "Looks at",
          (c) => c.target,
          (c, to) => _Camera(c.eye, to, c.angle),
        ),
        KnobControl(
          edit.part(
            (c) => c.angle,
            (c, to) => _Camera(c.eye, c.target, to),
            label: "Sees",
            kind: const NumberKind(min: 10, max: 90, unit: "°"),
          ),
          beside: true,
        ),
      ],
    );
  }

  @override
  Widget handle(BuildContext context, KnobEdit<_Camera> edit) => KnobGrip(
    edit,
    at: (camera) => camera.project(_satellite),
    move: (camera, to) => camera.showing(_satellite, to),
    anchor: Alignment.center,
  );
}

final _camera = Knob(
  "camera",
  const _Camera((x: 3, y: 2, z: 8), (x: 0, y: 0, z: 0), 40),
  kind: const _CameraKind(),
);

class _Orbit extends Slide {
  const _Orbit();

  @override
  String get id => "Orbit";

  @override
  List<StudioControl> get controls => [_camera];

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("start", (ref) => [wait(1.seconds)]);
  }

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) {
      final at = ref.watch(_camera).project(_satellite);
      return Stack(
        children: [
          Positioned(
            key: const ValueKey("satellite"),
            left: at.dx,
            top: at.dy,
            child: const SizedBox.square(dimension: 4),
          ),
        ],
      );
    },
  );
}

void main() {
  late TalkFolder folder;

  setUp(() => folder = TalkFolder());
  tearDown(() => folder.delete());

  testWidgets("a camera is aimed by dragging what it sees", (tester) async {
    await tester.openControls(folder, const [_Orbit()], canvas: _canvas);
    final scale = tester.slideScale;
    Offset satellite() =>
        tester.getTopLeft(find.byKey(const ValueKey("satellite")));
    final start = satellite();
    final gesture = await tester.startGesture(
      tester.getCenter(
        find.descendant(
          of: gripOf("Camera"),
          matching: find.byType(CustomPaint),
        ),
      ),
    );
    for (var step = 1; step <= 4; step++) {
      await gesture.moveBy(Offset(12, -5) * scale);
      await tester.pump(16.ms);
      expect(
        satellite() - start,
        within(
          distance: 0.01,
          from: Offset(12.0, -5) * scale * step.toDouble(),
        ),
        reason: "the satellite should stay under the pointer at move $step",
      );
    }
    await gesture.up();
    await tester.pumpAndSettle();
    final aimed = _camera.valueIn(folder.read().settings);
    final line = aimed.eye - aimed.target;
    expect(
      [aimed.angle, line.x, line.y, line.z],
      [40, closeTo(3, 1e-9), closeTo(2, 1e-9), closeTo(8, 1e-9)],
      reason: "it should only move sideways",
    );
  });

  testWidgets("each of the seven numbers can be typed", (tester) async {
    await tester.openControls(folder, const [_Orbit()], canvas: _canvas);
    final fields = inLine("Camera", find.byType(TextField));
    expect(fields, findsNWidgets(7), reason: "a camera has seven numbers");
    for (final (index, text) in [
      "1",
      "2",
      "9",
      "0.5",
      "0",
      "0",
      "55",
    ].indexed) {
      await tester.tap(fields.at(index));
      await tester.enterText(fields.at(index), text);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
    }
    expect(folder.saved("camera"), [
      1.0,
      2.0,
      9.0,
      0.5,
      0.0,
      0.0,
      55.0,
    ], reason: "all of them should be saved as one value");
  });
}
