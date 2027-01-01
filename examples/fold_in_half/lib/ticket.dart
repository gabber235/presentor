part of "fold_in_half.dart";

final _dimensions = Signal.constant(0.0, debugLabel: "millimetres");
final _question = Signal.constant(0.0, debugLabel: "blank stock");

Iterable<Script> _ticketScript(AnimationRef ref) sync* {
  yield ref.stage("a8", (ref) sync* {
    ref.say("Eight halves.");
    yield _dive(1, 2700.ms, curve: Curves.easeInOutSine);
  });
  yield ref.stage("size", (ref) sync* {
    ref.say(
      "Fifty two millimetres across and seventy four tall. That's our ticket.",
    );
    yield _dimensions(1, 460.ms, curve: Curves.easeInOut);
  });
  yield ref.stage("question", (ref) sync* {
    ref.say(
      "How many tickets could we lay out on a sheet the size of our poster?",
    );
    yield _question(1, 980.ms, curve: Curves.easeInOut);
  });
}

extension _Ticket on _Table {
  Rect get first => printCentre.sheet(printWidth * .67, 74 / 52);
  void blank(Canvas c, Rect ticket, double reveal) {
    final factor = ticket.width / 52;
    final poster = Rect.fromLTWH(
      ticket.left - 4.5 * factor,
      ticket.top - 2.5 * factor,
      841 * factor,
      1189 * factor,
    );
    if (reveal > 0) {
      final paper = poster.translate((1 - reveal) * w, 0);
      c.block(paper, _white);
      c.outline(paper);
    }
    c.printFace(ticket, _sky);
  }

  void ask(Canvas c, double alpha) {
    final em = tall ? min(h * .131, 238.0) : min(w * .124, 240.0);
    final color = _white.withValues(alpha: alpha);
    c.type("How", heading.translate(0, -em * .17), em, color: color);
    c.type(
      "many?",
      heading.translate(0, em * .74),
      em,
      italic: true,
      color: color,
    );
  }
}

void _ticket(_Table t) {
  final dive = t.ref.watch(_dive);
  t.stock = Color.lerp(_pine, _blue, dive.between(.15, .81))!;
  final dimensions = t.ref.watch(_dimensions);
  final question = t.ref.watch(_question);
  final ticket = Rect.lerp(t.original, t.first, question)!;
  if (question == 0) {
    final camera = t.overview.towards(t.closeUp, dive);
    if (dive < .17) {
      t.draw((c) => c.contact(camera.projectRect(t.stack.sheets.first)));
    }
    if (dive > .97) {
      final sheet = camera.projectRect(t.stack.sheets.last);
      t.draw((c) => c.contact(sheet.center.sheet(sheet.shortestSide)));
    }
    t.world(_ticketCamera, camera);
  }
  t.draw((c) {
    if (question > 0) t.blank(c, ticket, question);
    final em = t.figure;
    final size = t.tall ? 165.0 : min(t.w * .083, 159.0);
    if (dimensions < 1) {
      c.type(
        "A8",
        t.heading.translate(0, em * .32),
        em,
        color: _white.withValues(
          alpha: dive.between(.9, 1) * (1 - dimensions.between(0, .5)),
        ),
      );
    }
    if (dimensions > 0 && question < .5) {
      c.type(
        "52 × 74 mm",
        t.heading.translate(0, size * .32),
        size,
        width: t.tall ? t.w * .89 : t.w * .427,
        color: _white.withValues(
          alpha: dimensions.between(.5, 1) * (1 - question.between(0, .5)),
        ),
      );
    }
    if (question > .5) t.ask(c, question.between(.5, 1));
  });
  t.control(
    ticket.inflate(24),
    question == 1
        ? "How many tickets fit? Start pairing"
        : dimensions == 1
        ? "Bloom. 52 by 74 millimetres. Bring in the poster"
        : "A8. Measure the ticket",
    t.next,
  );
}
