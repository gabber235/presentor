part of "fold_in_half.dart";

final _offer = Signal.constant(0.0, debugLabel: "offer");
final _take = Signal.constant(0.0, debugLabel: "take");
final _compare = Signal.constant(0.0, debugLabel: "original in front");

Iterable<Script> _give(AnimationRef ref) sync* {
  yield ref.stage("admit", (ref) sync* {
    ref.say("Here's yours.");
    yield _offer(1, 1510.ms, curve: Curves.easeInOutSine);
  });
  yield ref.stage("petals", (ref) sync* {
    ref.say("All ten petals made it.");
    yield _take(1, 960.ms, curve: Curves.easeInOut);
  });
}

extension _Printer on Canvas {
  void hand(
    Offset centre,
    double scaleBy,
    double reach, {
    required bool front,
    required bool tall,
  }) {
    if (reach <= 0) return;
    save();
    translate(centre.dx, centre.dy);
    scale(scaleBy);
    if (tall) {
      translate(-164, 238);
      rotate(-.72);
      translate(168, 187);
    } else {
      translate(-63, 76);
    }
    translate(-1010 * (1 - reach), 330 * (1 - reach));
    translate(-1014, -529);
    if (front) {
      drawPath(
        Path()
          ..moveTo(389, 579)
          ..quadraticBezierTo(461, 515, 580, 453)
          ..lineTo(769, 312)
          ..quadraticBezierTo(838, 282, 846, 342)
          ..quadraticBezierTo(851, 378, 784, 426)
          ..lineTo(689, 522)
          ..lineTo(620, 699)
          ..lineTo(524, 695)
          ..close(),
        Paint()..color = _thumb,
      );
      drawPath(
        Path()
          ..moveTo(741, 352)
          ..lineTo(781, 319)
          ..quadraticBezierTo(827, 300, 834, 337)
          ..quadraticBezierTo(834, 365, 784, 386)
          ..close(),
        Paint()..color = _nail,
      );
      restore();
      return;
    }
    drawPath(
      Path()
        ..moveTo(-40, 716)
        ..lineTo(411, 534)
        ..quadraticBezierTo(533, 429, 753, 389)
        ..quadraticBezierTo(823, 390, 812, 439)
        ..lineTo(694, 505)
        ..lineTo(874, 489)
        ..quadraticBezierTo(937, 505, 906, 555)
        ..lineTo(729, 611)
        ..lineTo(856, 618)
        ..quadraticBezierTo(895, 663, 834, 690)
        ..lineTo(690, 710)
        ..lineTo(774, 741)
        ..quadraticBezierTo(809, 788, 754, 800)
        ..lineTo(546, 826)
        ..lineTo(-40, 1070)
        ..close(),
      Paint()..color = _hand,
    );
    final sleeve = Path()
      ..moveTo(-2000, 1587)
      ..lineTo(270, 564)
      ..lineTo(449, 912)
      ..lineTo(-2000, 2053)
      ..close();
    drawPath(sleeve, Paint()..color = _blue);
    clipPath(sleeve);
    for (var i = 0; i < 36; i++) {
      final a = Offset(235 - 50.0 * i, 520 + 22.0 * i);
      drawLine(
        a,
        a + const Offset(211, 471),
        Paint()
          ..strokeWidth = 17
          ..color = const Color(0xff132d6d),
      );
    }
    restore();
  }

  void again(Offset at, double radius) {
    final pen = Paint()
      ..color = _ink
      ..strokeWidth = radius * .138
      ..style = PaintingStyle.stroke;
    drawArc(
      Rect.fromCircle(center: at, radius: radius),
      -pi / 2,
      1.66 * pi,
      false,
      pen,
    );
    drawPath(
      Path()
        ..moveTo(at.dx + radius * .17, at.dy - radius * 1.52)
        ..relativeLineTo(-.56 * radius, .52 * radius)
        ..relativeLineTo(.56 * radius, .49 * radius),
      pen,
    );
  }
}

extension _Door on _Table {
  Offset get palm => tall ? at(.5, .378) : at(.528, .49);
  Offset get restart =>
      at(.5, .91).translate(tall ? 0 : w * .36, tall ? 0 : -h * .41);
  Rect get offered => palm.sheet(printWidth);
  double get comparisonWidth => tall ? printWidth * .92 : printWidth * .80;
  Offset get gap => Offset(
    tall ? 0 : comparisonWidth * .101,
    comparisonWidth * (tall ? .185 : .224),
  );
  Rect get taken => (centre + gap).sheet(comparisonWidth);
  Rect get behind => (centre - gap).sheet(comparisonWidth);
  void door(
    Canvas c,
    double offer,
    double take,
    double compare,
    int ticket,
    double lift,
  ) {
    final flight = offer.between(0, .84);
    final reach = offer.between(.55, 1) * (1 - take.between(0, .63));
    final cell = _run.cell(ticket);
    final camera = imposition(
      8,
    ).towards(Camera(cell.center, palm, printWidth / cell.width), flight);
    if (offer < .74) {
      c.saveLayer(
        Offset.zero & size,
        Paint()..color = _white.withValues(alpha: 1 - offer.between(.17, .74)),
      );
      tickets(c, camera, 8, skip: ticket);
      if (offer < .07) count(c, 8, 1 - .5 * offer / .07);
      c.restore();
    }
    c.hand(palm, printWidth / 600, reach, front: false, tall: tall);
    final source = lifted(ticket, lift);
    final landing = Camera(
      cell.center,
      source.center,
      source.width / cell.width,
    ).towards(Camera(cell.center, palm, printWidth / cell.width), flight);
    final r = Rect.lerp(
      landing.position.sheet(
        cell.width * landing.scale,
        _mix(74 / 52, sqrt2, flight),
      ),
      Rect.lerp(taken, behind, compare),
      take,
    )!;
    final angle = _mix(-11 * flight, 7 - 14 * compare, take) * pi / 180;
    void print(Rect paper, Color color, double tilt) {
      c.around(paper.center, tilt, () {
        c.contact(paper, lift: 54 * flight * (1 - take));
        c.printFace(paper, color);
        c.light(paper);
      });
    }

    final past = Rect.lerp(
      offered,
      Rect.lerp(behind, taken, compare),
      take,
    )!.translate(-printWidth * .54 * sin(compare * pi), 0);
    final tilt = _mix(-.12, .12, compare);
    if (take > 0 && compare < .5) print(past, _yellow, tilt);
    print(r.translate(printWidth * .54 * sin(compare * pi), 0), _sky, angle);
    if (compare >= .5) print(past, _yellow, tilt);
    c.hand(palm, printWidth / 600, reach, front: true, tall: tall);
    if (take == 1) c.again(restart, max(32, 13 / scale));
  }
}

void _door(_Table t) {
  final offer = t.ref.watch(_offer);
  t.stock = Color.lerp(_pine, _cream, offer.between(.17, .79))!;
  final take = t.ref.watch(_take);
  final compare = t.ref.watch(_compare);
  final ticket = t.ref.watch(_chosen);
  final lift = t.ref.watch(_pick);
  t.draw((c) => t.door(c, offer, take, compare, ticket, lift));
  if (take < 1) {
    t.control(t.offered, "Take Bloom ticket ${ticket + 1}", t.next);
    return;
  }
  t.control(
    t.behind.expandToInclude(t.taken),
    compare < .5 ? "Compare the poster" : "Compare the ticket",
    () => t.move(_compare, compare < .5 ? 1 : 0, 570),
  );
  t.control(
    t.restart.sheet(120, 1),
    "Begin again",
    () => t.show?.jumpTo(PresentationPosition.start),
  );
}
