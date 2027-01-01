part of "fold_in_half.dart";

final _settle = Signal.constant(0.0, debugLabel: "pairing table");
final _pairs = Signal.constant(0.0, debugLabel: "pairs");
final _requested = Signal.constant(0, debugLabel: "requested doublings");
final _chosen = Signal.constant(0, debugLabel: "ticket");
final _pick = Signal.constant(0.0, debugLabel: "ticket lift");
const _run = Run(8);

Iterable<Script> _fill(AnimationRef ref) sync* {
  yield ref.stage("one", (ref) sync* {
    ref.say("Two together take us back up one size. Four take us up two.");
    ref.set(_requested, 0);
    yield _settle(1, 710.ms, curve: Curves.easeInOut);
  });
  yield ref.stage("full", (ref) sync* {
    ref.say(
      "Keep going. Sixteen across, sixteen down. Two hundred and fifty six places at the show.",
    );
    for (var i = 1; i <= 8; i++) {
      if (ref.read(_pairs) < i) {
        yield _pairs(i.toDouble(), 520.ms, curve: Curves.easeInOut);
      }
    }
  });
}

extension _Imposition on _Table {
  Offset get anchor => tall ? at(.18, .4) : at(.576, .197);
  Camera imposition(int n) {
    final r = Run(n).block;
    final room = tall ? at(.958, .951) : at(.954, .948);
    const petal = Offset(16, 20);
    final zoom = min(
      (room.dx - anchor.dx) / (r.width - petal.dx),
      (room.dy - anchor.dy) / (r.height - petal.dy),
    );
    final limit = tall ? min(9.43, h * .0046) : min(8.7, w * .00545);
    return Camera(petal, anchor, min(zoom, limit));
  }

  Camera pairing(double pairs) {
    final n = pairs.floor();
    final a = imposition(n);
    return n == 8 ? a : a.towards(imposition(n + 1), pairs - n);
  }

  void count(Canvas c, double pairs, double settle) {
    final em = tall ? min(622.0, h * .271) : min(600.0, w * .302);
    if (settle < .5) ask(c, 1 - settle * 2);
    c.type(
      "${1 << pairs.round()}",
      heading.translate(0, em * .32),
      em,
      color: _white.withValues(alpha: settle.between(.5, 1)),
    );
  }

  void tickets(Canvas c, Camera camera, double pairs, {int? skip}) {
    final n = pairs.ceil();
    final run = Run(n);
    final pressing = pairs - n + 1;
    final poster = camera.projectRect(Run.poster);
    if (poster.height < h * 2) c.contact(poster);
    c.block(poster, _white);
    c.outline(poster, weight: 2);
    final rec = ui.PictureRecorder();
    final stamp = Canvas(rec);
    stamp.printFace(Offset.zero & Run.ticket, _sky);
    final print = rec.endRecording();
    c.save();
    c.translate(camera.position.dx, camera.position.dy);
    c.scale(camera.scale);
    c.translate(-camera.anchor.dx, -camera.anchor.dy);
    final visible = camera.view(size);
    for (var index = 0; index < run.count; index++) {
      if (index == skip) continue;
      final r = run.cell(index);
      if (!visible.overlaps(r)) continue;
      c.save();
      c.translate(r.left, r.top);
      if (pressing < 1) {
        final reveal = run.block.size * ((1 + pressing) / 2);
        c.clipRect(
          Rect.fromLTWH(
            -r.left,
            -r.top,
            n.isOdd ? reveal.width : run.block.width,
            n.isEven ? reveal.height : run.block.height,
          ),
        );
      }
      c.drawPicture(print);
      c.drawRect(
        Offset.zero & Run.ticket,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .5
          ..color = const Color(0x8016180f),
      );
      c.restore();
    }
    c.restore();
    print.dispose();
  }

  Rect lifted(int index, double up) {
    final r = imposition(8).projectRect(_run.cell(index));
    return r.center
        .translate(0, -up * 55)
        .sheet(_mix(r.width, max(120, 54 / scale), up), 74 / 52);
  }

  void selected(Canvas c, int index, double up) {
    final r = lifted(index, up);
    c.block(r.translate(9 * up, 15 * up), _shade);
    c.printFace(r, _sky);
  }
}

void _count(_Table t) {
  final settle = t.ref.watch(_settle);
  t.stock = Color.lerp(_blue, _pine, settle)!;
  final pairs = t.ref.watch(_pairs);
  final ticket = t.ref.watch(_chosen);
  final up = t.ref.watch(_pick);
  final camera = t.pairing(pairs);
  final ready = pairs == 8;
  t.draw((c) {
    if (settle < 1) {
      t.blank(
        c,
        Rect.lerp(t.first, camera.projectRect(const Run(0).block), settle)!,
        1,
      );
    } else {
      t.tickets(c, camera, pairs, skip: ready ? ticket : null);
      if (ready) t.selected(c, ticket, up);
    }
    t.count(c, pairs, settle);
  });
  void choose(int i) {
    t.show?.scripts.play(
      act((tx) {
        tx.set(_chosen, i);
        return _pick(1, 210.ms, from: 0, curve: Curves.easeOut);
      }).keyed(_pick.debugLabel!),
    );
  }

  void hit(Offset p) => choose(_run.indexAt(camera.world(p)));
  if (ready) {
    t.control(
      camera.projectRect(_run.block),
      "256 Bloom tickets. Lift ticket ${ticket + 1}",
      () => choose(ticket),
      point: hit,
      drag: hit,
      adjust: (d) => choose((ticket + d) % 256),
    );
    if (up > 0) {
      t.control(t.lifted(ticket, up), "Take ticket ${ticket + 1}", t.next);
    }
    return;
  }
  void pair() {
    final show = t.show;
    if (show == null) return;
    final block = show.signals.read(_requested);
    if (block >= 7 || show.position.value.stage == 1) {
      t.next();
      return;
    }
    show.scripts.play(
      act((tx) {
        tx.set(_requested, block + 1);
        return _pairs(
          block + 1.0,
          400.ms,
          from: block.toDouble(),
          curve: Curves.easeInOut,
        );
      }),
      key: _pairs,
    );
  }

  t.control(
    camera.projectRect(Run(pairs.ceil()).block).inflate(20),
    pairs < 1
        ? "Double the first ticket"
        : "Double ${1 << pairs.floor()} tickets",
    pair,
    hold: t.next,
  );
}
