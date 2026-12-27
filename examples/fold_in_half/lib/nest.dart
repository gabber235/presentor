part of "fold_in_half.dart";

final _posterCamera = Signal.constant(Rect.zero, debugLabel: "camera");
final _ticketCamera = Signal.constant(Rect.zero, debugLabel: "camera");
final _spread = Signal.constant(0.0, debugLabel: "spread");
final _picked = Signal.constant(-1, debugLabel: "sheet");
final _rise = Signal.constant(0.0, debugLabel: "paper height");
final _dive = Signal.constant(0.0, debugLabel: "camera dive");

class _StackOfPaper {
  _StackOfPaper({required this.tall})
    : sheets = nest(
        Offset.zero &
            (tall
                ? const Size(1000, 1000 * sqrt2)
                : const Size(1000 * sqrt2, 1000)),
        portrait: tall,
      );
  final bool tall;
  final List<Rect> sheets;
  late final paper = BoxActor(
    "Print table",
    Place.rect(sheets.first),
    (_) => ConsumerBuilder(
      builder: (context, ref) {
        final spread = ref.watch(_spread);
        final dive = ref.watch(_dive);
        final chosen = ref.watch(_picked);
        final lift = ref.watch(_rise) * (1 - dive.between(0, .15));
        return CustomPaint(
          painter: _Art(1, (c) {
            final fade = 1 - dive.between(.68, .92);
            if (fade > 0) {
              if (fade < 1) {
                c.saveLayer(
                  sheets.first.inflate(100),
                  Paint()..color = _white.withValues(alpha: fade),
                );
              }
              for (var i = 0; i < 8; i++) {
                final start = i <= 4 ? .12 : .32 + (i - 5) * .136;
                if (spread < start) continue;
                final r = sheets[i];
                final arrival = spread.between(start, start + .21);
                if (i != 4 && arrival < 1) {
                  c.saveLayer(
                    sheets.first.inflate(200),
                    Paint()..color = _white.withValues(alpha: arrival),
                  );
                }
                c.save();
                if (i > 4) c.translate(0, -r.height * .28 * (1 - arrival));
                if (i != 4 || spread >= .26) c.block(r, _stocks[i]);
                final spot = label(i);
                final em = r.shortestSide * .397;
                if (spread >= .26) {
                  c.type(
                    "A$i",
                    spot.translate(0, em * .32),
                    em,
                    color: _letters[i].withValues(
                      alpha:
                          spread.between(.26, .44) *
                          (1 - dive.between(.58, .69)),
                    ),
                  );
                }
                c.restore();
                if (i != 4 && arrival < 1) c.restore();
              }
              if (fade < 1) c.restore();
            }
            final last = sheets.last;
            final open = spread.between(.75, 1);
            if (open > 0) {
              final angle = tall ? 0.0 : (1 - dive.between(.69, .97)) * pi / 2;
              c.around(last.center, angle, () {
                c.printFace(
                  last.center.sheet(last.shortestSide * open),
                  _sky,
                  impression: dive.between(.74, 1),
                );
              });
            }
            if (chosen >= 0 && lift > 0) {
              final r = sheets[chosen];
              final raised = r.translate(
                -r.width * .04 * lift,
                -r.height * .055 * lift,
              );
              c.block(
                raised.translate(r.width * .053 * lift, r.height * .079 * lift),
                _shade,
              );
              if (chosen == 8) {
                c.block(raised, _sky);
                c.flower(raised.center, raised.shortestSide / 520);
                return;
              }
              c.block(raised, _stocks[chosen]);
              final em = raised.shortestSide * .397;
              c.type(
                "A$chosen",
                label(chosen) +
                    (raised.center - r.center) +
                    Offset(0, em * .32),
                em,
                color: _letters[chosen],
              );
            }
          }),
        );
      },
    ),
  );

  Offset label(int i) {
    final r = sheets[i];
    final child = sheets[i + 1];
    final free = r.center * 2 - child.center;
    return r.width > r.height
        ? free.translate(0, r.height * .25)
        : free.translate(-r.width * .16, 0);
  }
}

final _wideStack = _StackOfPaper(tall: false);
final _tallStack = _StackOfPaper(tall: true);

Iterable<Script> _openPoster(AnimationRef ref) sync* {
  yield ref.stage("inside", (ref) sync* {
    ref.say(
      "See the green sheet? That's A four, four halves in. The number tells you how many times we've halved the poster. Can you find the little blue one?",
    );
    ref.set(_wideStack.paper.presence, 1.0);
    ref.set(_tallStack.paper.presence, 1.0);
    yield _spread(1, 1950.ms, curve: Curves.easeInOut);
  });
}

extension _CameraView on _Table {
  _StackOfPaper get stack => tall ? _tallStack : _wideStack;
  Camera get overview {
    final r = stack.sheets.first;
    return Camera(
      r.center,
      tall ? at(.5, .427) : centre,
      min(
        (tall ? w * .923 : w - 136 / scale) / r.width,
        h * (tall ? .683 : .919) / r.height,
      ),
    );
  }

  Camera get closeUp => Camera(
    stack.sheets.last.center,
    printCentre,
    printWidth / stack.sheets.last.shortestSide,
  );

  void world(Signal<Rect> view, Camera camera) {
    final bounds = camera.view(size);
    if (ref.read(view) != bounds) ref.set(view, bounds);
    layers.add(World(camera: view, actors: [stack.paper]));
  }
}

void _nest(_Table t) {
  final spread = t.ref.watch(_spread);
  t.stock = Color.lerp(_yellow, _pine, spread.between(.09, .61))!;
  final chosen = t.ref.watch(_picked);
  final sheets = t.stack.sheets;
  final fourth = sheets[4];
  final start = t.sizeAt(4);
  final camera = Camera(
    fourth.center,
    start.center,
    start.shortestSide / fourth.shortestSide,
  ).towards(t.overview, spread.between(0, .74));
  if (spread > .34) t.draw((c) => c.contact(camera.projectRect(sheets.first)));
  t.world(_posterCamera, camera);
  if (spread < .26) {
    final a = spread.between(0, .26);
    t.draw((c) {
      final p = camera.project(fourth.center);
      c.around(
        p,
        t.tall ? pi / 2 * (1 - a) : 0,
        () => c.block(camera.projectRect(fourth), _green),
      );
      c.type(
        "A4",
        t.answer.translate(0, t.figure * .32),
        t.figure,
        color: _ink.withValues(alpha: 1 - spread.between(0, .12)),
      );
    });
  }
  if (spread < 1) return;
  void raise(int i) {
    final show = t.show;
    if (show == null) return;
    if (i == show.signals.read(_picked) && show.signals.read(_rise) > .5) {
      t.move(_rise, 0, 180);
      return;
    }
    show.scripts.play(
      act((tx) {
        tx.set(_picked, i);
        return _rise(1, 210.ms, from: 0, curve: Curves.easeOut);
      }).keyed(_rise.debugLabel!),
    );
  }

  final raised = t.ref.watch(_rise) > .5;
  final view = camera.projectRect(sheets.first);
  final small = <int>[];
  for (var i = 0; i < sheets.length; i++) {
    final r = camera.projectRect(sheets[i]);
    if (r.shortestSide * t.scale < 96) small.add(i);
  }
  t.control(
    view,
    "Lift a sheet from the poster",
    () => raise(4),
    point: (p) {
      final hit = camera.world(p);
      if (raised && chosen >= 0 && sheets[chosen].contains(hit)) {
        raise(chosen);
        return;
      }
      raise(sheets.lastIndexWhere((r) => r.contains(hit)).clamp(0, 8));
    },
  );
  for (var i = 0; i < sheets.length; i++) {
    final r = camera.projectRect(sheets[i]);
    final pos = i == 8 ? r.center : camera.project(t.stack.label(i));
    final compact = small.contains(i);
    final distance = 52 / t.scale;
    final step = (small.indexOf(i) - (small.length - 1) / 2) * distance;
    final swatch = t.tall
        ? Offset(t.centre.dx + step, t.h - (t.h - view.bottom) * .535)
        : Offset(view.right + (t.w - view.right) / 2, t.centre.dy + step);
    if (compact) {
      t.draw((c) {
        final color = swatch.sheet(distance * .793, 1);
        c.block(color.inflate(2 / t.scale), _white);
        c.block(color, _stocks[i]);
        if (raised && chosen == i) c.outline(color.inflate(8), color: _white);
      });
    }
    t.control(
      (compact ? swatch : pos).sheet(compact ? distance : 48 / t.scale, 1),
      raised && chosen == i ? "Return A$i" : "Lift A$i",
      () => raise(i),
      focus: (focus) {
        if (focus) {
          raise(i);
          return;
        }
        if (t.show?.signals.read(_picked) == i) t.move(_rise, 0);
      },
    );
  }
}
