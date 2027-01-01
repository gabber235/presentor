import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/takes.dart";

const _canvas = Size(1280, 720);

/// What the frame around a slide tells the widgets in it.
typedef _Frame = ({
  Size size,
  Brightness brightness,
  Color seed,
  bool credit,
  bool secretsHidden,
  bool live,
});

/// Notes what its place in the tree sees in [seen], under [name], from the
/// outermost to the innermost.
class _Look extends StatelessWidget {
  const _Look(this.name, this.seen, {this.child = const SizedBox()});

  final String name;
  final Map<String, _Frame> seen;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    seen[name] = (
      size: MediaQuery.sizeOf(context),
      brightness: Theme.of(context).brightness,
      seed: Theme.of(context).colorScheme.primary,
      credit: PresentorCreditScope.enabledAt(context),
      secretsHidden: SecretMode.hiddenOf(context),
      live: LiveMode.of(context),
    );
    return child;
  }
}

class _Page extends Slide {
  const _Page(this.seen);

  final Map<String, _Frame> seen;

  @override
  String get id => "page";

  @override
  Iterable<Script> script(AnimationRef ref) => const [];

  @override
  Widget build(BuildContext context) => _Look("slide", seen);
}

class _Around extends PresentationExtension {
  const _Around(this.name, this.seen);

  final String name;
  final Map<String, _Frame> seen;

  @override
  Widget build(
    BuildContext context, {
    required Presentor presentor,
    required String? title,
    required Widget child,
  }) => child;

  @override
  Widget preview(
    BuildContext context, {
    required Deck deck,
    required Widget child,
  }) => _Look(name, seen, child: child);
}

Deck _deck(
  Map<String, _Frame> seen, {
  bool secrets = false,
  bool credit = true,
}) => Deck(
  title: "Framed",
  slides: [_Page(seen)],
  designSize: _canvas,
  theme: ThemeData(
    colorScheme: const ColorScheme.light(primary: Color(0xFF112233)),
  ),
  darkTheme: ThemeData(
    colorScheme: const ColorScheme.dark(primary: Color(0xFF445566)),
  ),
  secrets: secrets,
  credit: credit,
  extensions: [_Around("first", seen), _Around("second", seen)],
  builder: (context, child) => _Look("builder", seen, child: child),
);

Widget _still(Deck deck) =>
    Builder(builder: (context) => deck.buildSlide(context, 0));

Widget _recorded(Deck deck) => TakeSlide(
  deck: deck,
  slide: 0,
  stage: 0,
  time: Duration.zero,
  playthrough: Playthrough(deck.slides),
  resolved: ResolvedTake(
    PerformanceTake(
      TakeManifest(
        id: "framed",
        talk: "framed",
        title: "Framed",
        started: DateTime.utc(2030),
        slides: const ["page"],
        played: Overrides.none,
        studio: StudioLayer.none,
      ),
      const [],
    ),
  ),
  at: Duration.zero,
);

void main() {
  for (final (name, draw, live) in [
    ("a still", _still, true),
    ("a slide of a recorded performance", _recorded, false),
  ]) {
    Future<Map<String, _Frame>> frame(
      WidgetTester tester, {
      Brightness around = Brightness.light,
      bool secrets = false,
      bool credit = true,
      Widget Function(Widget child)? within,
    }) async {
      final seen = <String, _Frame>{};
      final slide = draw(_deck(seen, secrets: secrets, credit: credit));
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: around),
          home: Center(
            child: FittedBox(child: within == null ? slide : within(slide)),
          ),
        ),
      );
      return seen;
    }

    group(name, () {
      testWidgets("is wrapped by the builder, then by each extension", (
        tester,
      ) async {
        final seen = await frame(tester);

        expect(
          seen.keys,
          ["builder", "first", "second", "slide"],
          reason:
              "The builder should be outermost and the first extension next",
        );
      });

      testWidgets("gives everything in it the canvas and theme of the deck", (
        tester,
      ) async {
        final seen = await frame(tester, around: Brightness.dark);

        for (final MapEntry(key: place, value: frame) in seen.entries) {
          expect(
            frame.size,
            _canvas,
            reason: "$place should see the canvas of the deck as the screen",
          );
          expect(
            (frame.brightness, frame.seed),
            (Brightness.dark, const Color(0xFF445566)),
            reason:
                "$place should see the deck's theme for the brightness around",
          );
        }
      });

      testWidgets("shows the secrets of a deck that keeps none", (
        tester,
      ) async {
        final seen = await frame(
          tester,
          within: (child) => SecretMode(hidden: true, child: child),
        );

        expect(
          seen.values.map((it) => it.secretsHidden),
          everyElement(isFalse),
          reason: "Without secrets in the deck, nothing should be hidden",
        );
      });

      testWidgets("follows the secrets around it in a deck that keeps them", (
        tester,
      ) async {
        final hidden = await frame(tester, secrets: true);
        final shown = await frame(
          tester,
          secrets: true,
          within: (child) => SecretMode(hidden: false, child: child),
        );

        expect(
          hidden.values.map((it) => it.secretsHidden),
          everyElement(isTrue),
          reason: "Secrets should be hidden when nothing around shows them",
        );
        expect(
          shown.values.map((it) => it.secretsHidden),
          everyElement(isFalse),
          reason: "Secrets should show when what is around shows them",
        );
      });

      testWidgets("carries whether the deck shows its credit", (tester) async {
        final off = await frame(tester, credit: false);
        final on = await frame(tester);

        expect(
          off.values.map((it) => it.credit),
          everyElement(isFalse),
          reason: "A deck without the credit should turn it off in the frame",
        );
        expect(
          on.values.map((it) => it.credit),
          everyElement(isTrue),
          reason: "A deck with the credit should leave it on in the frame",
        );
      });

      testWidgets(live ? "leaves live content on" : "turns live content off", (
        tester,
      ) async {
        final seen = await frame(tester);

        expect(
          [
            for (final place in ["builder", "first", "second"])
              seen[place]?.live,
          ],
          everyElement(live),
          reason: "Only a recorded performance should turn live content off",
        );
      });
    });
  }
}
