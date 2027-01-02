import "dart:io";
import "dart:math";
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter/rendering.dart";
import "package:flutter/scheduler.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";
import "package:presentor_3d/src/render/pace.dart";
import "package:presentor_cli/presentor_cli.dart";
import "package:presentor_test/src/deck/deck_film.dart";
import "package:presentor_test/src/deck/deck_session.dart";
import "package:presentor_test/src/shared_work.dart";

final _room = Space(
  "room",
  camera: const Shot.at(80, 45, height: 95, tilt: 40),
  light: const Light(turn: -30),
);
const _paint = Surface(Color(0xff3b82f6));

/// A floor, a box that turns and a page that counts.
final _floor = Solid(
  "floor",
  const Spot(80, 45),
  (_) => const Shape.box(150, 80, 4, surface: Surface(Color(0xffd9d2c5))),
  space: _room,
);
final _box = Solid(
  "box",
  const Spot(60, 45, z: 20),
  (_) => const Shape.box(40, 30, 24, surface: _paint),
  space: _room,
);
final _count = Signal.constant(0.0, debugLabel: "count");
final _card = Solid(
  "card",
  const Spot(115, 45, z: 14),
  (_) => const Shape.box(40, 30, 3, surface: _paint),
  space: _room,
  page: (_) => const _Page(),
);

class _Page extends ConsumerWidget {
  const _Page();

  @override
  Widget build(BuildContext context, WidgetRef ref) => ColoredBox(
    color: HSVColor.fromAHSV(
      1,
      ref.watch(_count).floor() * 40 % 360,
      1,
      1,
    ).toColor(),
  );
}

class _Moving extends Slide {
  const _Moving();

  @override
  String get id => "moving";

  @override
  bool get hasFooter => false;

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("turn", (ref) sync* {
      yield [
        for (final actor in [_room, _floor, _box, _card])
          actor.fadeIn(duration: 0.ms),
      ].all();
      yield [
        _box.to(const Spot(64, 45, z: 20, turn: 40), 2000.ms),
        _room.shine(const Light(turn: -14, power: .8), 2000.ms),
        _count(6.0, 2000.ms),
      ].all();
      yield _room.look(
        const Shot.at(80, 45, height: 88, tilt: 44, turn: 6),
        1000.ms,
      );
    });
  }
}

const _deck = Deck(
  title: "Film",
  slides: [_Moving()],
  designSize: Size(160, 90),
);

/// Shows [child], and from half a second on the picture it took of it then.
class _Freeze extends StatefulWidget {
  const _Freeze(this.child);

  final Widget child;

  @override
  State<_Freeze> createState() => _FreezeState();
}

class _FreezeState extends State<_Freeze> {
  final _frozen = GlobalKey();
  ui.Image? _picture;
  Duration? _since;

  @override
  void initState() {
    super.initState();
    _look();
  }

  void _look() => SchedulerBinding.instance.addPostFrameCallback((now) {
    if (!mounted) return;
    if (now - (_since ??= now) < 500.ms) return _look();
    final boundary =
        _frozen.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    setState(() => _picture = boundary.toImageSync());
  });

  @override
  void dispose() {
    _picture?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    textDirection: TextDirection.ltr,
    children: [
      DrawingFor(
        DrawnFor.of(context),
        child: RepaintBoundary(key: _frozen, child: widget.child),
      ),
      if (_picture != null) RawImage(image: _picture, fit: BoxFit.fill),
    ],
  );
}

Widget _freeze(BuildContext context, Widget child) => _Freeze(child);

const _fps = 5;

/// Films [deck] into pictures of raw dots, by workers that take turns: each
/// draws the stretches of [shares] with its number, and the first joins them.
Future<List<Uint8List>> _film(
  WidgetTester tester, {
  String? range,
  List<Set<int>> shares = const [{}],
  Deck deck = _deck,
}) async {
  final folder = Directory.systemTemp.createTempSync("film_with_depth");
  addTearDown(() => folder.deleteSync(recursive: true));
  final shared = Directory("${folder.path}/shared")..createSync();
  final request = DeckRequest.parse([
    ...["film", "talk", "--fps", "$_fps"],
    ...["--output", "${folder.path}/film.mkv"],
    if (range != null) ...["--range", range],
  ]).forRun(deck: "talk", out: "${folder.path}/out", hasDepth: true);
  Directory(request.out!).createSync();
  for (var worker = shares.length - 1; worker >= 0; worker--) {
    final kept = [
      for (final (other, stretches) in shares.indexed)
        if (other < worker)
          for (final stretch in stretches)
            File("${shared.path}/stretch_${"$stretch".padLeft(5, "0")}.claim")
              ..writeAsStringSync("$other"),
    ];
    final work = SharedWork(shared, worker);
    await DeckSession(
      tester,
      deck,
      request,
      Directory(request.out!),
      work,
    ).filmLoop();
    work.close();
    for (final claim in kept) {
      claim.deleteSync();
    }
    await tester.pumpWidget(const SizedBox());
  }
  final raw = await tester.runAsync(
    () => Process.run("ffmpeg", [
      ...["-v", "error", "-i", "${folder.path}/film.mkv"],
      ...["-f", "rawvideo", "-pix_fmt", "rgb24", "-"],
    ], stdoutEncoding: null),
  );
  final dots = Uint8List.fromList(raw!.stdout as List<int>);
  const size = 160 * 90 * 3;
  expect(dots, isNotEmpty, reason: "${raw.stderr}");
  return [
    for (var at = 0; at < dots.length; at += size)
      Uint8List.sublistView(dots, at, at + size),
  ];
}

/// How far the most different dots of two pictures are apart, of 255.
int _apart(Uint8List a, Uint8List b) {
  var most = 0;
  for (var at = 0; at < a.length; at++) {
    most = max(most, (a[at] - b[at]).abs());
  }
  return most;
}

void main() {
  testWidgets("a film of 3D is the same whoever draws which part of it", (
    tester,
  ) async {
    Pace.shared.open(refreshes: 60, dots: 160 * 90);
    for (var frame = 0; frame < 15; frame++) {
      Pace.shared.asked(frame: frame, isBehind: true);
    }
    expect(
      Pace.shared.step.dots,
      lessThan(1),
      reason: "The card has to have been too slow for full detail before",
    );

    final whole = await _film(tester);
    expect(
      whole,
      hasLength(greaterThanOrEqualTo(3 * _fps)),
      reason: "The film has to last as long as its moves",
    );
    for (final (index, frame) in whole.skip(1).take(8).indexed) {
      expect(
        _apart(frame, whole[index]),
        greaterThan(8),
        reason: "Something moves between frame $index and the next",
      );
    }

    const skip = 2;
    final shared = await _film(
      tester,
      range: "${skip * 1000 ~/ _fps}ms..3s",
      shares: [
        {0},
        {1},
      ],
    );
    expect(
      shared,
      hasLength(3 * _fps - skip),
      reason: "Two workers should leave no frame of the range out",
    );
    for (final (index, frame) in shared.indexed) {
      expect(
        _apart(frame, whole[skip + index]),
        0,
        reason:
            "Frame $index of a range that two workers share should be frame "
            "${skip + index} of the film that one made",
      );
    }
  }, timeout: const Timeout(Duration(minutes: 30)));

  testWidgets("a film of 3D that starts later has the same pictures", (
    tester,
  ) async {
    final whole = await _film(tester, range: "0s..2.4s");
    final part = await _film(tester, range: "2s..2.4s");
    for (final (index, frame) in part.indexed) {
      expect(
        _apart(frame, whole[2 * _fps + index]),
        lessThanOrEqualTo(2),
        reason: "Frame $index should be as in the film from the start",
      );
    }
  }, timeout: const Timeout(Duration(minutes: 30)));

  testWidgets("a film that starts later has a picture of 3D taken before", (
    tester,
  ) async {
    const deck = Deck(
      title: "Film",
      slides: [_Moving()],
      designSize: Size(160, 90),
      builder: _freeze,
    );
    final whole = await _film(tester, range: "0s..2.2s", deck: deck);
    final part = await _film(tester, range: "2s..2.2s", deck: deck);
    final frozen = whole[2 * _fps];
    const middle = (45 * 160 + 80) * 3;
    expect(
      frozen.sublist(middle, middle + 3),
      isNot(frozen.sublist(0, 3)),
      reason: "Setup: the picture should show the solids",
    );
    expect(
      _apart(frozen, whole[2 * _fps - 1]),
      0,
      reason: "Setup: the picture should stand still",
    );
    expect(
      _apart(part.first, frozen),
      0,
      reason: "It should be the same picture as in the whole film",
    );
  }, timeout: const Timeout(Duration(minutes: 30)));
}
