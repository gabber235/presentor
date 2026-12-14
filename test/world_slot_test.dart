import "dart:ui" as ui;

import "package:flutter/rendering.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

import "_test_helpers.dart";

const _red = Color(0xFFFF0000);
const _black = Color(0xFF000000);

/// How large the view of [_anne] wants to be. Its height is not a whole
/// number on purpose: nobody states it anywhere else.
const _natural = Size(140, 198.8);

final _byNetwork = Slot("by network");
final _byComputers = Slot("by computers");
final _region = Slot("region");

/// How far from the left a page puts [_byNetwork].
final _inset = Signal.constant(100.0, debugLabel: "inset");

/// How far a page is moved as a whole, as a page is while it turns.
final _turned = Signal.constant(Offset.zero, debugLabel: "turned");

/// How large a page is drawn, as a page is while it scales in.
final _scaled = Signal.constant(1.0, debugLabel: "scaled");

/// How wide a page makes [_region].
final _regionWidth = Signal.constant(300.0, debugLabel: "region width");

/// Whether a page shows [_byNetwork] at all.
final _showsSlot = Signal.constant(true, debugLabel: "shows slot");

/// How often the view of an actor was painted. The copy a slot lays out to
/// measure the view is never painted, so this counts the drawn view only.
class _Counts {
  int paints = 0;
}

class _Fill extends CustomPainter {
  const _Fill(this.counts, {this.color = _red});

  final _Counts counts;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    counts.paints++;
    canvas.drawRect(Offset.zero & size, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_Fill oldDelegate) => false;
}

final _anneCounts = _Counts();

/// An actor whose view has a size of its own, as a portrait has.
final _anne = BoxActor(
  "anne",
  _byNetwork,
  (context) => SizedBox.fromSize(
    size: _natural,
    child: GestureDetector(
      key: const ValueKey("anne"),
      behavior: HitTestBehavior.opaque,
      child: CustomPaint(painter: _Fill(_anneCounts)),
    ),
  ),
);

/// An actor whose view fills whatever room it gets, as a board has.
final _board = BoxActor(
  "board",
  _region,
  (context) => const ColoredBox(key: ValueKey("board"), color: _red),
);

final _byCard = Slot("by card");

/// How wide the tile in the view of [_card] is.
final _cardWidth = Signal.constant(100.0, debugLabel: "card width");

/// An actor whose view grows by a signal, as a card that unfolds around a
/// number does: a tile of [_cardWidth] with a fixed part beside it, in a
/// row that overflows when it gets less room than it wants.
final _card = BoxActor(
  "card",
  _byCard,
  (context) => ConsumerBuilder(
    builder: (context, ref) => Row(
      key: const ValueKey("card"),
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: ref.watch(_cardWidth),
          height: 40,
          child: const ColoredBox(color: _red),
        ),
        const SizedBox(width: 52, height: 40, child: ColoredBox(color: _red)),
      ],
    ),
  ),
);

final _byFitted = Slot("by fitted card");

/// The card of [_card] with a size of its own: 152 by 40 at rest, drawn
/// scaled down in a box smaller than that.
final _fittedCard = BoxActor(
  "fitted card",
  _byFitted,
  fit: BoxFit.scaleDown,
  (context) => ConsumerBuilder(
    builder: (context, ref) => Row(
      key: const ValueKey("fitted"),
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: ref.watch(_cardWidth),
          height: 40,
          child: const ColoredBox(color: _red),
        ),
        const SizedBox(width: 52, height: 40, child: ColoredBox(color: _red)),
      ],
    ),
  ),
);

/// A page: an actor on the ground that fills the world with a layout.
class _Page extends Actor {
  _Page(super.name, this.builder) : super(order: SlidePage.ground);

  final WidgetBuilder builder;

  @override
  String? get partName => null;

  @override
  Widget build(BuildContext context) => builder(context);
}

/// A page that keeps the room of [_anne] free at ([_inset], 50), and is
/// moved and scaled as a whole by [_turned] and [_scaled].
_Page _networkPage() => _Page(
  "network page",
  (context) => ConsumerBuilder(
    builder: (context, ref) => Transform.translate(
      offset: ref.watch(_turned),
      child: Transform.scale(
        scale: ref.watch(_scaled),
        alignment: Alignment.topLeft,
        child: Padding(
          padding: EdgeInsets.only(left: ref.watch(_inset), top: 50),
          child: Align(
            alignment: Alignment.topLeft,
            child: ref.watch(_showsSlot)
                ? SlotBox(_byNetwork, of: _anne)
                : const SizedBox(),
          ),
        ),
      ),
    ),
  ),
);

/// A page that keeps the room of [_anne] free in its bottom right corner.
_Page _computersPage() => _Page(
  "computers page",
  (context) => Align(
    alignment: Alignment.bottomRight,
    child: SlotBox(_byComputers, of: _anne),
  ),
);

/// A page that gives [_region] a room of its own choosing at (40, 60).
_Page _regionPage() => _Page(
  "region page",
  (context) => ConsumerBuilder(
    builder: (context, ref) => Padding(
      padding: const EdgeInsets.only(left: 40, top: 60),
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: ref.watch(_regionWidth),
          height: 200,
          child: SlotBox(_region),
        ),
      ),
    ),
  ),
);

const _green = Color(0xFF00FF00);
const _blue = Color(0xFF0000FF);

/// How far a page shows as a whole, as a page is while it fades in.
final _pageShown = Signal.constant(1.0, debugLabel: "page shown");

final _groundCounts = _Counts();

/// Where the part of [_coveringPage] is that the page paints after the
/// room of [_anne]: over the bottom right of that room and beyond it.
const _cover = Rect.fromLTWH(200, 100, 100, 100);

/// A point of [_anne] in [_coveringPage] that the page paints nothing over.
const _onAnne = Offset(120, 150);

/// A point of [_anne] in [_coveringPage] that [_cover] is over.
const _onBoth = Offset(220, 150);

/// A page that paints a green ground, then keeps the room of [_anne] at
/// (100, 50) and draws who stands in it as [depth] says, then paints a
/// blue part at [_cover]. It fades as a whole by [_pageShown].
_Page _coveringPage(SlotDepth depth, {String name = "covering page"}) => _Page(
  name,
  (context) => ConsumerBuilder(
    builder: (context, ref) => Opacity(
      opacity: ref.watch(_pageShown),
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(painter: _Fill(_groundCounts, color: _green)),
          ),
          Positioned(
            left: 100,
            top: 50,
            child: ref.watch(_showsSlot)
                ? SlotBox(_byNetwork, of: _anne, depth: depth)
                : const SizedBox(),
          ),
          Positioned.fromRect(
            rect: _cover,
            child: GestureDetector(
              key: const ValueKey("cover"),
              behavior: HitTestBehavior.opaque,
              child: const ColoredBox(color: _blue),
            ),
          ),
        ],
      ),
    ),
  ),
);

/// A page that draws nothing and keeps the room of [_anne] in its bottom
/// right corner, in its own paint order.
_Page _cornerPage() => _Page(
  "corner page",
  (context) => Align(
    alignment: Alignment.bottomRight,
    child: SlotBox(_byNetwork, of: _anne, depth: SlotDepth.inPage),
  ),
);

final _bySign = Slot("by sign");

/// An actor that shows a word, for layout checks to read.
final _sign = BoxActor(
  "sign",
  _bySign,
  (context) =>
      const Text("Anne", style: TextStyle(fontSize: 40, color: _black)),
);

/// A slide whose page keeps the room of [_sign] and then paints a box over
/// all of it; the sign comes on stage in the room.
class _SignSlide extends Slide {
  const _SignSlide(this.depth);

  @override
  String get id => "_SignSlide";

  final SlotDepth depth;

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned(
        left: 100,
        top: 50,
        child: SlotBox(_bySign, of: _sign, depth: depth),
      ),
      const Positioned(
        left: 50,
        top: 20,
        width: 400,
        height: 200,
        child: ColoredBox(color: Color(0xFFEEEEEE)),
      ),
    ],
  );

  @override
  Turn turn(AnimationRef ref) =>
      Turn.slide(beside: [_sign.fadeIn(duration: 200.ms)]);

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {});
  }
}

Deck _signDeck(SlotDepth depth) => Deck(
  title: "Depth",
  slides: [const _NetworkSlide(), _SignSlide(depth)],
  designSize: const Size(800, 450),
);

extension on Signals {
  /// Puts [actors] on stage in this order, fully there.
  void stage(List<Actor> actors) {
    set(Cast.onStage, Cast(actors));
    for (final actor in actors) {
      set(actor.presence, 1.0);
    }
  }
}

extension on WidgetTester {
  /// Shows a world of the staged actors over black, filling the 800 by 600
  /// test view.
  Future<void> pumpWorld(Signals signals) {
    final shown = presentationHarness(
      signals,
      const RepaintBoundary(
        child: ColoredBox(color: _black, child: World()),
      ),
    );
    final cast = signals.read(Cast.onStage);
    signals.set(
      Cast.onStage,
      Cast([
        for (final actor in cast.actors)
          if (actor is! SlidePage) actor,
      ]),
    );
    return pumpWidget(shown);
  }

  /// The view an actor draws, which takes hits, as opposed to the copy a
  /// slot lays out to measure it.
  Finder drawn(String name) => find.byKey(ValueKey(name)).hitTestable();

  Rect rectOf(String name) => getRect(drawn(name));

  /// Which of the views called "anne" and "cover" takes a hit at [point]
  /// first, or null when neither does.
  String? hitAt(Offset point) {
    for (final entry in hitTestOnBinding(point).path) {
      for (final name in ["anne", "cover"]) {
        final views = find.byKey(ValueKey(name)).evaluate();
        if (views.any((view) => view.renderObject == entry.target)) {
          return name;
        }
      }
    }
    return null;
  }

  /// The room on the canvas of the box that shows [slot].
  Rect roomOf(Slot slot) => getRect(
    find.byWidgetPredicate(
      (widget) => widget is SlotBox && widget.slot == slot,
    ),
  );

  /// The colour drawn at [point] of the view.
  Future<Color> colorAt(Offset point) async {
    final boundary = renderObject<RenderRepaintBoundary>(
      find.byType(RepaintBoundary).first,
    );
    final pixel = await runAsync(() async {
      final image = await boundary.toImage();
      try {
        final data = await image.toByteData(
          format: ui.ImageByteFormat.rawStraightRgba,
        );
        final at = (point.dy.toInt() * image.width + point.dx.toInt()) * 4;
        return Color.fromARGB(
          data!.getUint8(at + 3),
          data.getUint8(at),
          data.getUint8(at + 1),
          data.getUint8(at + 2),
        );
      } finally {
        image.dispose();
      }
    });
    return pixel!;
  }
}

/// A slide whose page keeps Anne's room free top left; she comes on stage
/// in it.
class _NetworkSlide extends Slide {
  const _NetworkSlide();

  @override
  String get id => "_NetworkSlide";

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 100, top: 50),
    child: Align(
      alignment: Alignment.topLeft,
      child: SlotBox(_byNetwork, of: _anne),
    ),
  );

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {
      yield* ref(
        _anne.slideIn(_byNetwork, 200.ms, offset: const Offset(-18, 0)),
      );
    });
  }
}

/// A slide whose page keeps Anne's room free bottom right; she walks there
/// while the page turns.
class _ComputersSlide extends Slide {
  const _ComputersSlide();

  @override
  String get id => "_ComputersSlide";

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.bottomRight,
    child: SlotBox(_byComputers, of: _anne),
  );

  @override
  Turn turn(AnimationRef ref) =>
      Turn.slide(beside: [_anne.to(_byComputers, 600.ms)]);

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {});
  }
}

final _deck = Deck(
  title: "Slots",
  slides: const [_NetworkSlide(), _ComputersSlide()],
  designSize: const Size(800, 450),
);

extension on Presentor {
  /// Plays frames until nothing moves by itself any more.
  void rest() {
    for (var frame = 0; awake.value && frame < 600; frame++) {
      tick(Animator.frameAfter(elapsed));
    }
    expect(awake.value, isFalse, reason: "The stage should come to rest");
  }

  /// Where Anne stands and how far she is there.
  (Place, double) get anne =>
      (signals.read(_anne.place), signals.read(_anne.presence));
}

Presentor _present(int slide) {
  final presentor = Presentor(
    signals: Signals(),
    slides: _deck.slides,
    start: PresentationPosition(slide),
  );
  addTearDown(presentor.dispose);
  return presentor
    ..tick(Duration.zero)
    ..rest();
}

void main() {
  group("a place", () {
    const rect = Place.rect(Rect.fromLTWH(0, 0, 100, 50));
    const other = Place.rect(Rect.fromLTWH(100, 0, 200, 50));

    test("part of the way between two rects is a rect", () {
      expect(
        Place.lerp(rect, other, 0.5),
        const Place.rect(Rect.fromLTWH(50, 0, 150, 50)),
      );
    });

    test("part of the way to a slot names both ends and how far", () {
      expect(
        Place.lerp(rect, _byNetwork, 0.25),
        BetweenPlaces(rect, _byNetwork, 0.25),
      );
      expect(
        Place.lerp(_byNetwork, _byComputers, 0.25),
        BetweenPlaces(_byNetwork, _byComputers, 0.25),
      );
    });

    test("a move leaves the plain place behind at both ends", () {
      expect(Place.lerp(rect, _byNetwork, 0), same(rect));
      expect(Place.lerp(rect, _byNetwork, 1), same(_byNetwork));
    });

    test("a shifted rect is a rect, a shifted slot stays beside its slot", () {
      const offset = Offset(10, 20);
      expect(
        rect.shift(offset),
        const Place.rect(Rect.fromLTWH(10, 20, 100, 50)),
      );
      expect(_byNetwork.shift(offset), ShiftedPlace(_byNetwork, offset));
      expect(
        _byNetwork.shift(offset).shift(offset),
        ShiftedPlace(_byNetwork, offset * 2),
      );
    });

    test("a move to a slot ends in the slot itself", () {
      final harness = AnimationHarness((ref) sync* {
        ref.set(_anne.place, rect);
        yield* ref(_anne.to(_byComputers, 200.ms, curve: Curves.linear));
      })..run(100.ms);

      expect(
        harness.read(_anne.place),
        isA<BetweenPlaces>()
            .having((place) => place.from, "from", rect)
            .having((place) => place.to, "to", _byComputers)
            .having((place) => place.t, "t", inExclusiveRange(0, 1)),
      );

      harness.run(200.ms);
      expect(harness.read(_anne.place), same(_byComputers));
    });

    test("a pose names slots and rects alike", () {
      final harness = AnimationHarness((ref) sync* {
        yield* ref(Pose([_anne.at(_byComputers), _board.at(rect)])(100.ms));
      })..run(200.ms);

      expect(harness.read(_anne.place), same(_byComputers));
      expect(harness.read(_board.place), rect);
    });

    test("an actor slides in from beside its place", () {
      final harness = AnimationHarness((ref) sync* {
        yield* ref(
          _anne.slideIn(_byNetwork, 200.ms, offset: const Offset(-18, 0)),
        );
      })..tick();

      expect(
        harness.read(_anne.place),
        ShiftedPlace(_byNetwork, const Offset(-18, 0)),
      );
      expect(harness.read(Cast.onStage).contains(_anne), isTrue);

      harness.run(300.ms);
      expect(harness.read(_anne.place), same(_byNetwork));
      expect(harness.read(_anne.presence), 1);
    });

    test("an actor slides out to beside its place and stands there again "
        "off stage", () {
      final harness = AnimationHarness((ref) sync* {
        yield* ref(
          _anne.slideIn(_byNetwork, 200.ms, offset: const Offset(-18, 0)),
        );
        yield* ref(_anne.slideOut(200.ms, offset: const Offset(24, 0)));
      })..run(300.ms);

      // Halfway out: beside its place, half faded.
      expect(harness.read(_anne.place), isNot(same(_byNetwork)));
      expect(harness.read(_anne.presence), inExclusiveRange(0, 1));

      harness.run(200.ms);
      expect(harness.read(Cast.onStage).contains(_anne), isFalse);
      expect(harness.read(_anne.place), same(_byNetwork));
      expect(harness.read(_anne.presence), 0);
    });
  });

  testWidgets("a slot sized by an actor is as large as the actor's view, "
      "whether or not the actor is on stage", (tester) async {
    final signals = Signals()..stage([_networkPage()]);
    await tester.pumpWorld(signals);

    expect(
      tester.roomOf(_byNetwork),
      const Offset(100, 50) & _natural,
      reason: "The page should keep the room free before the actor enters",
    );
    expect(tester.drawn("anne"), findsNothing);
  });

  testWidgets("an actor in a slot stands exactly on the slot", (tester) async {
    final signals = Signals()..stage([_networkPage(), _anne]);
    await tester.pumpWorld(signals);

    expect(tester.rectOf("anne"), tester.roomOf(_byNetwork));
    expect(
      tester.getSize(tester.drawn("anne")),
      _natural,
      reason: "The view should be laid out at exactly the size it asked for",
    );
    expect(await tester.colorAt(const Offset(101, 51)), _red);
    expect(await tester.colorAt(const Offset(239, 247)), _red);
    expect(await tester.colorAt(const Offset(99, 51)), _black);
    expect(await tester.colorAt(const Offset(241, 51)), _black);
  });

  testWidgets("a slot without an actor fills the room the page gives it, "
      "and the actor is laid out at that size", (tester) async {
    final signals = Signals()..stage([_regionPage(), _board]);
    await tester.pumpWorld(signals);

    expect(tester.roomOf(_region), const Rect.fromLTWH(40, 60, 300, 200));
    expect(tester.rectOf("board"), const Rect.fromLTWH(40, 60, 300, 200));
  });

  testWidgets("an actor follows its slot when the page lays it out elsewhere, "
      "in the same frame and without being painted again", (tester) async {
    final signals = Signals()..stage([_networkPage(), _anne]);
    await tester.pumpWorld(signals);
    final paints = _anneCounts.paints;

    signals.set(_inset, 400.0);
    await tester.pump();

    expect(tester.rectOf("anne"), const Offset(400, 50) & _natural);
    expect(await tester.colorAt(const Offset(401, 51)), _red);
    expect(await tester.colorAt(const Offset(101, 51)), _black);
    expect(_anneCounts.paints, paints);
  });

  testWidgets("an actor follows the slot of a page that is moved as a whole, "
      "as a page is while it turns", (tester) async {
    final signals = Signals()..stage([_networkPage(), _anne]);
    await tester.pumpWorld(signals);
    final paints = _anneCounts.paints;

    signals.set(_turned, const Offset(-50, 20));
    await tester.pump();

    expect(tester.rectOf("anne"), const Offset(50, 70) & _natural);
    expect(await tester.colorAt(const Offset(51, 71)), _red);
    expect(await tester.colorAt(const Offset(191, 71)), _black);
    expect(_anneCounts.paints, paints);
  });

  testWidgets("an actor in the slot of a page that is drawn scaled is drawn "
      "scaled with it, not laid out again", (tester) async {
    final signals = Signals()..stage([_networkPage(), _anne]);
    await tester.pumpWorld(signals);
    final paints = _anneCounts.paints;

    signals.set(_scaled, 0.5);
    await tester.pump();

    final drawn = tester.rectOf("anne");
    expect(drawn.topLeft, const Offset(50, 25));
    expect(drawn.width, moreOrLessEquals(_natural.width / 2));
    expect(drawn.height, moreOrLessEquals(_natural.height / 2));
    expect(await tester.colorAt(const Offset(51, 26)), _red);
    expect(await tester.colorAt(const Offset(122, 26)), _black);
    expect(
      tester.renderObject<RenderBox>(tester.drawn("anne")).size,
      _natural,
      reason: "The view should keep the layout of the size it asked for",
    );
    expect(_anneCounts.paints, paints);
  });

  testWidgets("between two slots an actor stands part of the way from where "
      "the one is to where the other is", (tester) async {
    final signals = Signals()
      ..stage([_networkPage(), _computersPage(), _anne])
      ..set(_anne.place, BetweenPlaces(_byNetwork, _byComputers, 0.25));
    await tester.pumpWorld(signals);

    final from = tester.roomOf(_byNetwork);
    final to = tester.roomOf(_byComputers);
    expect(to.bottomRight, const Offset(800, 600));
    expect(tester.rectOf("anne"), Rect.lerp(from, to, 0.25));

    // The slot she heads for moves: she heads for where it is now.
    signals.set(_inset, 200.0);
    await tester.pump();
    expect(
      tester.rectOf("anne"),
      Rect.lerp(const Offset(200, 50) & _natural, to, 0.25),
    );
  });

  testWidgets("between a rect and a slot an actor stands part of the way in "
      "position and in size", (tester) async {
    const rect = Rect.fromLTWH(500, 300, 280, 100);
    final signals = Signals()
      ..stage([_networkPage(), _anne])
      ..set(
        _anne.place,
        BetweenPlaces(const Place.rect(rect), _byNetwork, 0.5),
      );
    await tester.pumpWorld(signals);

    final drawn = tester.rectOf("anne");
    final expected = Rect.lerp(rect, const Offset(100, 50) & _natural, 0.5)!;
    expect(drawn.topLeft, expected.topLeft);
    expect(drawn.width, moreOrLessEquals(expected.width));
    expect(drawn.height, moreOrLessEquals(expected.height));
  });

  group("an actor with a fit", () {
    testWidgets("is laid out at its own size and drawn scaled down in a "
        "smaller box, without overflowing it", (tester) async {
      final page = _Page(
        "fitted page",
        (context) => Align(
          alignment: Alignment.topLeft,
          child: SlotBox(_byFitted, of: _fittedCard),
        ),
      );
      final signals = Signals()
        ..stage([page, _fittedCard])
        ..set(
          _fittedCard.place,
          BetweenPlaces(
            const Place.rect(Rect.fromLTWH(400, 300, 0, 0)),
            _byFitted,
            0.5,
          ),
        );
      await tester.pumpWorld(signals);

      // Half way from no size to its room of 152 by 40, its box is 76 by
      // 20, half its size: the card is drawn at half its size.
      expect(tester.takeException(), isNull);
      expect(
        tester.renderObject<RenderBox>(tester.drawn("fitted")).size,
        const Size(152, 40),
      );
      expect(tester.rectOf("fitted"), const Rect.fromLTWH(200, 150, 76, 20));
    });

    testWidgets("is at its own size in a room it sizes, also the frame it "
        "grows", (tester) async {
      final page = _Page(
        "fitted page",
        (context) => Align(
          alignment: Alignment.topLeft,
          child: SlotBox(_byFitted, of: _fittedCard),
        ),
      );
      final signals = Signals()..stage([page, _fittedCard]);
      await tester.pumpWorld(signals);
      expect(tester.rectOf("fitted"), const Rect.fromLTWH(0, 0, 152, 40));

      signals.set(_cardWidth, 320.0);
      await tester.pump();

      expect(tester.roomOf(_byFitted), const Rect.fromLTWH(0, 0, 372, 40));
      expect(
        tester.rectOf("fitted"),
        const Rect.fromLTWH(0, 0, 372, 40),
        reason:
            "The view should not be scaled down to the room of the frame "
            "before",
      );
    });
  });

  testWidgets("an actor stands beside its slot by the offset of its place", (
    tester,
  ) async {
    final signals = Signals()
      ..stage([_networkPage(), _anne])
      ..set(_anne.place, _byNetwork.shift(const Offset(-18, 4)));
    await tester.pumpWorld(signals);

    expect(tester.rectOf("anne"), const Offset(82, 54) & _natural);
  });

  testWidgets("an actor whose slot nothing shows is not drawn and takes no "
      "hits, and is drawn in the frame the slot shows", (tester) async {
    final signals = Signals()..stage([_computersPage(), _anne]);
    await tester.pumpWorld(signals);

    expect(tester.drawn("anne"), findsNothing);
    expect(
      await tester.colorAt(const Offset(1, 1)),
      _black,
      reason: "She should not be drawn at the origin or anywhere else",
    );
    expect(await tester.colorAt(const Offset(799, 599)), _black);

    signals.stage([_networkPage(), _anne]);
    await tester.pump();

    expect(tester.rectOf("anne"), const Offset(100, 50) & _natural);
    expect(await tester.colorAt(const Offset(101, 51)), _red);
  });

  testWidgets("an actor on its way to a slot that nothing shows is not "
      "drawn", (tester) async {
    final signals = Signals()
      ..stage([_networkPage(), _anne])
      ..set(_anne.place, BetweenPlaces(_byNetwork, _byComputers, 0.5));
    await tester.pumpWorld(signals);

    expect(tester.drawn("anne"), findsNothing);
    expect(await tester.colorAt(const Offset(101, 51)), _black);
  });

  testWidgets("an actor is gone the frame its page stops showing the slot", (
    tester,
  ) async {
    final signals = Signals()..stage([_networkPage(), _anne]);
    await tester.pumpWorld(signals);
    expect(await tester.colorAt(const Offset(101, 51)), _red);

    signals.set(_showsSlot, false);
    await tester.pump();

    expect(tester.drawn("anne"), findsNothing);
    expect(await tester.colorAt(const Offset(101, 51)), _black);
  });

  testWidgets("of two pages that show a slot, the one drawn last counts", (
    tester,
  ) async {
    final beneath = _Page(
      "beneath",
      (context) => Align(
        alignment: Alignment.topLeft,
        child: SlotBox(_byNetwork, of: _anne),
      ),
    );
    final signals = Signals()..stage([beneath, _networkPage(), _anne]);
    await tester.pumpWorld(signals);

    expect(tester.rectOf("anne"), const Offset(100, 50) & _natural);

    signals.stage([_networkPage(), beneath, _anne]);
    await tester.pump();

    expect(tester.rectOf("anne"), Offset.zero & _natural);
  });

  testWidgets("when a page changes the size of a slot by itself, the actor "
      "is laid out at the new size in that frame", (tester) async {
    final signals = Signals()..stage([_regionPage(), _board]);
    await tester.pumpWorld(signals);

    signals.set(_regionWidth, 450.0);
    await tester.pump();

    const room = Rect.fromLTWH(40, 60, 450, 200);
    expect(tester.roomOf(_region), room);
    expect(tester.rectOf("board"), room);
    expect(await tester.colorAt(const Offset(480, 100)), _red);
    expect(await tester.colorAt(const Offset(495, 100)), _black);
    expect(
      tester.renderObject<RenderBox>(tester.drawn("board")).size,
      room.size,
      reason: "The view should be laid out at its room, not stretched to it",
    );
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets("when the view of an actor grows by a signal, its room and the "
      "view are laid out at the new size in that frame", (tester) async {
    final page = _Page(
      "card page",
      (context) => Align(
        alignment: Alignment.topLeft,
        child: SlotBox(_byCard, of: _card),
      ),
    );
    final signals = Signals()..stage([page, _card]);
    await tester.pumpWorld(signals);
    expect(tester.rectOf("card"), const Rect.fromLTWH(0, 0, 152, 40));

    signals.set(_cardWidth, 320.0);
    await tester.pump();

    const room = Rect.fromLTWH(0, 0, 372, 40);
    expect(
      tester.takeException(),
      isNull,
      reason:
          "The view should never be laid out in the room of the frame before",
    );
    expect(tester.roomOf(_byCard), room);
    expect(tester.rectOf("card"), room);
    expect(
      tester.renderObject<RenderBox>(tester.drawn("card")).size,
      room.size,
    );
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets("when a page starts showing a slot by itself, the actor is "
      "drawn in it in that frame", (tester) async {
    final signals = Signals()
      ..stage([_networkPage(), _anne])
      ..set(_showsSlot, false);
    await tester.pumpWorld(signals);
    expect(tester.drawn("anne"), findsNothing);

    signals.set(_showsSlot, true);
    await tester.pump();

    expect(tester.rectOf("anne"), const Offset(100, 50) & _natural);
    expect(await tester.colorAt(const Offset(101, 51)), _red);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets("an actor in a slot asks for no frames while nothing moves", (
    tester,
  ) async {
    final signals = Signals()..stage([_networkPage(), _anne]);
    await tester.pumpWorld(signals);
    expect(tester.binding.hasScheduledFrame, isFalse);

    signals.set(_turned, const Offset(30, 0));
    await tester.pump();
    expect(
      tester.binding.hasScheduledFrame,
      isFalse,
      reason: "Following a slot should not ask for a frame of its own",
    );

    for (var frame = 0; frame < 10; frame++) {
      await tester.pump(16.ms);
      expect(tester.binding.hasScheduledFrame, isFalse);
    }
  });

  group("a slot in the page's paint order", () {
    testWidgets("draws its actor over what the page paints before the slot "
        "and under what it paints after", (tester) async {
      final signals = Signals()
        ..stage([_coveringPage(SlotDepth.inPage), _anne]);
      await tester.pumpWorld(signals);

      expect(tester.rectOf("anne"), const Offset(100, 50) & _natural);
      expect(await tester.colorAt(_onAnne), _red);
      expect(await tester.colorAt(_onBoth), _blue);
      expect(await tester.colorAt(const Offset(280, 150)), _blue);
      expect(await tester.colorAt(const Offset(50, 300)), _green);
    });

    testWidgets("a slot over the pages draws its actor over every part of "
        "the page", (tester) async {
      final signals = Signals()
        ..stage([_coveringPage(SlotDepth.overPages), _anne]);
      await tester.pumpWorld(signals);

      expect(await tester.colorAt(_onAnne), _red);
      expect(await tester.colorAt(_onBoth), _red);
      expect(tester.hitAt(_onBoth), "anne");
    });

    testWidgets("hits are tested in the order the picture is painted", (
      tester,
    ) async {
      final signals = Signals()
        ..stage([_coveringPage(SlotDepth.inPage), _anne]);
      await tester.pumpWorld(signals);

      expect(tester.hitAt(_onAnne), "anne");
      expect(tester.hitAt(_onBoth), "cover");
      expect(tester.hitAt(const Offset(50, 300)), isNull);
    });

    testWidgets("an actor on the move is drawn over the pages, from the "
        "first frame of the move until the frame it stands in the slot", (
      tester,
    ) async {
      const start = Place.rect(Rect.fromLTWH(300, 300, 140, 198.8));
      final signals = Signals()
        ..stage([_coveringPage(SlotDepth.inPage), _anne]);
      await tester.pumpWorld(signals);
      expect(await tester.colorAt(_onBoth), _blue);
      final paints = _anneCounts.paints;

      // Leaving: still on the slot, and already over the page.
      signals.set(_anne.place, BetweenPlaces(_byNetwork, start, 0));
      await tester.pump();
      expect(tester.rectOf("anne"), const Offset(100, 50) & _natural);
      expect(await tester.colorAt(_onBoth), _red);
      expect(tester.hitAt(_onBoth), "anne");

      signals.set(_anne.place, start);
      await tester.pump();
      expect(await tester.colorAt(_onBoth), _blue);
      expect(await tester.colorAt(const Offset(310, 310)), _red);

      // Arriving: on the slot, and over the page until she stands in it.
      signals.set(_anne.place, BetweenPlaces(start, _byNetwork, 1));
      await tester.pump();
      expect(tester.rectOf("anne"), const Offset(100, 50) & _natural);
      expect(await tester.colorAt(_onBoth), _red);

      signals.set(_anne.place, _byNetwork);
      await tester.pump();
      expect(tester.rectOf("anne"), const Offset(100, 50) & _natural);
      expect(await tester.colorAt(_onBoth), _blue);
      expect(tester.hitAt(_onBoth), "cover");
      expect(
        _anneCounts.paints,
        paints,
        reason: "Who draws the view changed, what it shows did not",
      );
    });

    testWidgets("an actor beside its slot is drawn over the pages", (
      tester,
    ) async {
      final signals = Signals()
        ..stage([_coveringPage(SlotDepth.inPage), _anne])
        ..set(_anne.place, _byNetwork.shift(const Offset(10, 0)));
      await tester.pumpWorld(signals);

      expect(tester.rectOf("anne"), const Offset(110, 50) & _natural);
      expect(await tester.colorAt(_onBoth), _red);
    });

    testWidgets("the actor fades with its page, and one over the pages "
        "does not", (tester) async {
      for (final (depth, seen) in [
        (SlotDepth.inPage, 128),
        (SlotDepth.overPages, 255),
      ]) {
        final signals = Signals()
          ..stage([_coveringPage(depth), _anne])
          ..set(_pageShown, 0.5);
        await tester.pumpWorld(signals);

        final color = await tester.colorAt(_onAnne);
        expect((color.r * 255).round(), closeTo(seen, 1), reason: "$depth");
        expect(color.g, 0, reason: "The actor should hide the ground: $depth");
      }
    });

    testWidgets("the actor fades by its own presence in the page, without "
        "the page or its own view being painted again", (tester) async {
      final signals = Signals()
        ..stage([_coveringPage(SlotDepth.inPage), _anne]);
      await tester.pumpWorld(signals);
      final ground = _groundCounts.paints;
      final paints = _anneCounts.paints;

      signals.set(_anne.presence, 0.5);
      await tester.pump();

      final color = await tester.colorAt(_onAnne);
      expect((color.r * 255).round(), closeTo(128, 1));
      expect((color.g * 255).round(), closeTo(127, 1));
      expect(await tester.colorAt(_onBoth), _blue);
      expect(_groundCounts.paints, ground);
      expect(_anneCounts.paints, paints);

      signals.set(_anne.presence, 0.0);
      await tester.pump();
      expect(await tester.colorAt(_onAnne), _green);
      expect(tester.hitAt(_onAnne), isNull);
    });

    testWidgets("the actor is drawn in the frame its page shows the slot "
        "and gone in the frame the page stops showing it", (tester) async {
      final signals = Signals()..stage([_computersPage(), _anne]);
      await tester.pumpWorld(signals);
      expect(tester.drawn("anne"), findsNothing);

      signals.stage([_coveringPage(SlotDepth.inPage), _anne]);
      await tester.pump();
      expect(await tester.colorAt(_onAnne), _red);
      expect(await tester.colorAt(_onBoth), _blue);

      signals.set(_showsSlot, false);
      await tester.pump();
      expect(tester.drawn("anne"), findsNothing);
      expect(await tester.colorAt(_onAnne), _green);
    });

    testWidgets("of two pages that show the slot, the one on top draws the "
        "actor, once", (tester) async {
      final signals = Signals()
        ..stage([_coveringPage(SlotDepth.inPage), _cornerPage(), _anne]);
      await tester.pumpWorld(signals);

      expect(tester.rectOf("anne").bottomRight, const Offset(800, 600));
      expect(await tester.colorAt(const Offset(700, 500)), _red);
      expect(await tester.colorAt(_onAnne), _green);

      // The page on top leaves, as the page before does when a turn ends.
      signals.stage([_coveringPage(SlotDepth.inPage), _anne]);
      await tester.pump();

      expect(await tester.colorAt(const Offset(700, 500)), _green);
      expect(await tester.colorAt(_onAnne), _red);
      expect(await tester.colorAt(_onBoth), _blue);
    });

    testWidgets("when the page changes how deep the slot is, the actor is "
        "drawn there in that frame", (tester) async {
      final depth = Signal.constant(SlotDepth.overPages, debugLabel: "depth");
      final page = _Page(
        "page",
        (context) => ConsumerBuilder(
          builder: (context, ref) => Stack(
            children: [
              Positioned(
                left: 100,
                top: 50,
                child: SlotBox(_byNetwork, of: _anne, depth: ref.watch(depth)),
              ),
              Positioned.fromRect(
                rect: _cover,
                child: const ColoredBox(color: _blue),
              ),
            ],
          ),
        ),
      );
      final signals = Signals()..stage([page, _anne]);
      await tester.pumpWorld(signals);
      expect(await tester.colorAt(_onBoth), _red);

      signals.set(depth, SlotDepth.inPage);
      await tester.pump();
      expect(await tester.colorAt(_onBoth), _blue);
      expect(await tester.colorAt(_onAnne), _red);

      signals.set(depth, SlotDepth.overPages);
      await tester.pump();
      expect(await tester.colorAt(_onBoth), _red);
    });

    testWidgets("when the page changes the size of the slot by itself, the "
        "actor is laid out at the new size in that frame", (tester) async {
      final page = _Page(
        "region page",
        (context) => ConsumerBuilder(
          builder: (context, ref) => Padding(
            padding: const EdgeInsets.only(left: 40, top: 60),
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: ref.watch(_regionWidth),
                height: 200,
                child: SlotBox(_region, depth: SlotDepth.inPage),
              ),
            ),
          ),
        ),
      );
      final signals = Signals()..stage([page, _board]);
      await tester.pumpWorld(signals);
      expect(tester.rectOf("board"), const Rect.fromLTWH(40, 60, 300, 200));

      signals.set(_regionWidth, 450.0);
      await tester.pump();

      const room = Rect.fromLTWH(40, 60, 450, 200);
      expect(tester.rectOf("board"), room);
      expect(await tester.colorAt(const Offset(480, 100)), _red);
      expect(await tester.colorAt(const Offset(495, 100)), _black);
      expect(
        tester.renderObject<RenderBox>(tester.drawn("board")).size,
        room.size,
      );
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets("an actor in such a slot asks for no frames while nothing "
        "moves", (tester) async {
      final signals = Signals()
        ..stage([_coveringPage(SlotDepth.inPage), _anne]);
      await tester.pumpWorld(signals);
      final ground = _groundCounts.paints;

      for (var frame = 0; frame < 10; frame++) {
        expect(tester.binding.hasScheduledFrame, isFalse);
        await tester.pump(16.ms);
      }
      expect(_groundCounts.paints, ground);
    });

    for (final (depth, covered) in [
      (SlotDepth.inPage, true),
      (SlotDepth.overPages, false),
    ]) {
      testWidgets("a frame lists the actor of a slot that is ${depth.name} "
          "where it is painted, and lint knows what covers what", (
        tester,
      ) async {
        final take = await tester.take(_signDeck(depth), 1);
        await take.seek(stage: 0, time: 2.seconds);
        final frame = take.frame();

        final sign = frame.shapes.indexWhere((shape) => shape.label == "Anne");
        final box = frame.shapes.indexWhere(
          (shape) => shape.kind == ShapeKind.box,
        );
        expect(
          frame.named("sign").single.bounds.topLeft,
          const Offset(100, 50),
        );
        expect(sign < box, covered);

        final overlaps = frame.lint().where(
          (finding) => finding.rule == "overlap",
        );
        if (covered) {
          expect(overlaps.single.message, contains('"Anne"'));
          expect(overlaps.single.message, contains("in front of it"));
        } else {
          expect(overlaps, isEmpty);
        }
      });
    }

    test("jumping to the slide leaves the actor standing in the slot, as "
        "playing to it does", () {
      Presentor present(int slide) {
        final presentor = Presentor(
          signals: Signals(),
          slides: _signDeck(SlotDepth.inPage).slides,
          start: PresentationPosition(slide),
        );
        addTearDown(presentor.dispose);
        return presentor
          ..tick(Duration.zero)
          ..rest();
      }

      (Place, double, bool) sign(Presentor presentor) => (
        presentor.signals.read(_sign.place),
        presentor.signals.read(_sign.presence),
        presentor.signals.read(Cast.onStage).contains(_sign),
      );

      final played = present(0)
        ..nextStage()
        ..rest();
      final jumped = present(1);

      expect(sign(jumped), (_bySign, 1.0, true));
      expect(sign(jumped), sign(played));
    });

    testWidgets("a box that leaves with the parent of the actor around "
        "another box is no trouble", (tester) async {
      final hostSlot = Slot("host slot");
      final leaving = Slot("leaving");
      final holder = BoxActor(
        "holder",
        const Place.rect(Rect.fromLTWH(0, 0, 400, 300)),
        (context) => const SizedBox.expand(),
      );
      final host = BoxActor(
        "host",
        Place.fill.inside(holder),
        (context) => Center(child: SlotBox(hostSlot, depth: SlotDepth.inPage)),
      );
      final guest = BoxActor(
        "guest",
        hostSlot,
        (context) => const SizedBox.square(dimension: 20),
      );
      final toggler = BoxActor(
        "toggler",
        const Place.rect(Rect.fromLTWH(400, 0, 400, 300)),
        (context) => SlotBox(leaving, depth: SlotDepth.inPage),
      );
      final signals = Signals()..stage([holder, host, guest, toggler]);
      await tester.pumpWorld(signals);

      // The world drops the holder before the toggler, whose box then
      // leaves, so the world works out who draws the guest while the host
      // still names the holder it stood in.
      signals.set(Cast.onStage, Cast([host, guest]));
      await tester.pump();

      expect(tester.takeException(), isNull);
    });
  });

  group("in a deck", () {
    test("jumping to a slide leaves an actor in the slot playing to it "
        "does", () {
      final played = _present(0)
        ..nextStage()
        ..rest();
      final jumped = _present(1);

      expect(played.position.value, const PresentationPosition(1));
      expect(jumped.anne, (_byComputers, 1.0));
      expect(jumped.anne, played.anne);
    });

    test("stepping back puts an actor in the slot it stood in", () {
      final presentor = _present(1)
        ..previousSlide()
        ..rest();

      expect(presentor.position.value.slide, 0);
      expect(presentor.anne, (_byNetwork, 1.0));
    });

    test("a deck is played without laying out any slot", () {
      final playthrough = Playthrough(_deck.slides);
      final world = playthrough.worldAt(1);

      expect(world[_anne.place]?.value, same(_byNetwork));
      expect(playthrough.steps(1), hasLength(1));
    });

    testWidgets("a frame sees the actor where it is drawn: on its slot, "
        "once", (tester) async {
      final take = await tester.take(_deck, 0);
      await take.seek(stage: 0, time: 1.seconds);
      final frame = take.frame();

      expect(
        frame.named("anne").single.bounds,
        const Offset(100, 50) & _natural,
      );
      expect(
        frame.shapes.where((shape) => shape.source == "_Fill"),
        hasLength(1),
        reason: "The copy a slot lays out to measure is not on the canvas",
      );
      expect(
        frame.shapes.map((shape) => shape.label),
        isNot(contains("by network")),
        reason: "A slot is not a named part by itself",
      );
    });

    testWidgets("after a jump the first frame shows the actor in its slot", (
      tester,
    ) async {
      final take = await tester.take(_deck, 1);
      await take.seek(stage: 0, time: 1.seconds);

      expect(
        take.frame().named("anne").single.bounds,
        const Offset(660, 251.2) & _natural,
      );
    });

    testWidgets("while the page turns an actor heads for where the slot of "
        "the entering page is at that moment", (tester) async {
      final take = await tester.take(_deck, 1);
      await take.seek(stage: 0, time: 300.ms);

      final place = take.read(_anne.place) as BetweenPlaces;
      expect(place.from, same(_byNetwork));
      expect(place.to, same(_byComputers));

      Rect onCanvas(Slot slot) {
        final box = tester.renderObject<RenderBox>(
          find.byWidgetPredicate(
            (widget) => widget is SlotBox && widget.slot == slot,
          ),
        );
        return box.localToGlobal(Offset.zero, ancestor: take.canvas) & box.size;
      }

      final entering = onCanvas(_byComputers);
      expect(
        entering.left,
        lessThan(660),
        reason: "The entering page should still be on its way in",
      );
      final drawn = take.frame().named("anne").single.drawn;
      final expected = Rect.lerp(onCanvas(_byNetwork), entering, place.t)!;
      expect(drawn.left, moreOrLessEquals(expected.left, epsilon: 0.001));
      expect(drawn.top, moreOrLessEquals(expected.top, epsilon: 0.001));
      expect(drawn.size.width, moreOrLessEquals(_natural.width));
    });
  });
}
