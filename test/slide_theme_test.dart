import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

class _TitleSlide extends Slide {
  const _TitleSlide();

  @override
  String get id => "_TitleSlide";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {});
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topLeft,
      child: Text("Title", style: context.slide.title),
    );
  }
}

extension on WidgetTester {
  Future<BuildContext> pumpContext(ThemeData theme) async {
    late BuildContext captured;
    await pumpWidget(
      MaterialApp(
        theme: theme,
        home: Builder(
          builder: (context) {
            captured = context;
            return const SizedBox();
          },
        ),
      ),
    );
    return captured;
  }

  Future<Size> titleSize({required Size window, Size? designSize}) async {
    view.physicalSize = window;
    view.devicePixelRatio = 1;
    addTearDown(view.reset);

    await pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Presentation(
          slides: const [_TitleSlide()],
          designSize: designSize,
        ),
      ),
    );
    await pump(16.ms);
    return getSize(find.text("Title"));
  }
}

void main() {
  _colorTests();

  for (final brightness in Brightness.values) {
    testWidgets("${brightness.name} theme registers the slide look", (
      tester,
    ) async {
      final context = await tester.pumpContext(buildTheme(brightness));
      final palette = SlidePalette.of(brightness);
      final tokens = context.slide;

      expect(
        (tokens.title.fontFamily, tokens.code.fontFamily),
        equals((ibmPlexSansFamily, atkinsonMonoFamily)),
        reason: "Text should be IBM Plex Sans and code Atkinson Mono",
      );
      expect(
        (tokens.shapes, tokens.accents, tokens.card.color),
        equals((palette.shapes, palette.accents, palette.raised)),
        reason: "The tokens should use the colors of the palette",
      );
      expect(
        Theme.of(context).colorScheme.surface,
        equals(palette.paper),
        reason: "Slides should be drawn on the paper of the palette",
      );
    });
  }

  testWidgets("fallback resolves sizes for an unlocalized theme", (
    tester,
  ) async {
    final theme = ThemeData(brightness: Brightness.dark);
    final context = await tester.pumpContext(theme);

    expect(
      SlideTheme.fallback(theme).title,
      equals(context.slide.title),
      reason:
          "Tokens derived before Theme.of localizes the theme should match the ones read from a context",
    );
  });

  testWidgets("a registered SlideTheme overrides the fallback", (tester) async {
    final base = buildTheme(Brightness.dark);
    final tokens = SlideTheme.fallback(base);
    final custom = tokens.copyWith(
      title: tokens.title.copyWith(fontSize: 80),
      spacing: const SlideSpacing(xl: 64),
    );
    final context = await tester.pumpContext(
      base.copyWith(extensions: [custom]),
    );

    expect(
      context.slide.title.fontSize,
      equals(80),
      reason: "A deck should be able to change its title size in one place",
    );
    expect(
      context.slide.spacing.xl,
      equals(64),
      reason: "Spacing tokens should come from the registered SlideTheme",
    );
  });

  test("lerp blends between two token sets", () {
    final dark = SlideTheme.fallback(buildTheme(Brightness.dark));
    final light = SlideTheme.fallback(buildTheme(Brightness.light));
    final middle = dark.lerp(light, 0.5);

    expect(
      middle.accent,
      equals(Color.lerp(dark.accent, light.accent, 0.5)),
      reason: "Theme animations should blend the accent color",
    );
    expect(
      dark.lerp(light, 1).body,
      equals(light.body),
      reason: "The end of a theme animation should equal the target tokens",
    );
  });

  testWidgets("text tokens scale with the design canvas", (tester) async {
    const design = Size(1920, 1080);
    final full = await tester.titleSize(window: design);
    final scaled = await tester.titleSize(
      window: const Size(960, 540),
      designSize: design,
    );

    expect(
      scaled.height,
      moreOrLessEquals(full.height),
      reason:
          "Inside the canvas the title should keep its size in canvas units",
    );

    final painted = tester.getRect(find.text("Title"));
    expect(
      painted.height,
      moreOrLessEquals(full.height / 2),
      reason: "A half size window should paint the title at half size",
    );
  });

  test("any shape index is safe, also for themes with few shapes", () {
    final tokens = SlideTheme.fallback(ThemeData());

    expect(
      [for (var i = 0; i < 6; i++) tokens.shape(i)],
      equals([...tokens.shapes, ...tokens.shapes]),
      reason: "Shape colors should count round instead of running out",
    );
  });
}

void _colorTests() {
  for (final MapEntry(key: preset, value: colors)
      in SlideColors.presets.entries) {
    for (final brightness in Brightness.values) {
      test("${brightness.name} theme takes the $preset colors", () {
        final palette = colors.of(brightness);
        final theme = buildTheme(brightness, colors: colors);
        final tokens = theme.extension<SlideTheme>()!;

        expect(
          (theme.colorScheme.surface, tokens.card.color, tokens.shapes),
          equals((palette.paper, palette.raised, palette.shapes)),
          reason: "The $preset preset should color the paper, cards and shapes",
        );
        expect(
          theme.brightness,
          equals(brightness),
          reason: "Each palette of a preset should keep its own brightness",
        );
      });
    }
  }

  test("the default theme uses the sky colors", () {
    expect(
      buildTheme(Brightness.dark).colorScheme,
      equals(buildTheme(Brightness.dark, colors: SlideColors.sky).colorScheme),
      reason: "Without colors a deck should keep the default look",
    );
  });

  test("a deck builds both themes from its colors", () {
    const deck = Deck(title: "Oceans", slides: [], colors: SlideColors.ocean);

    expect(
      (
        deck.effectiveTheme.colorScheme.surface,
        deck.effectiveDarkTheme.colorScheme.surface,
      ),
      equals((SlideColors.ocean.light.paper, SlideColors.ocean.dark.paper)),
      reason: "Deck colors should restyle the light and the dark theme",
    );
    expect(
      deck.copyWith().colors,
      equals(SlideColors.ocean),
      reason: "A copy of the deck should keep its colors",
    );
  });

  test("a deck theme wins over its colors", () {
    final theme = buildTheme(Brightness.light, colors: SlideColors.ember);
    final deck = Deck(
      title: "Mixed",
      slides: const [],
      theme: theme,
      colors: SlideColors.ocean,
    );

    expect(
      deck.effectiveTheme,
      same(theme),
      reason: "A theme given directly should not be rebuilt from colors",
    );
  });

  test("a theme is the same after one of other colors", () {
    final first = buildTheme(Brightness.light, colors: SlideColors.ember);
    final other = buildTheme(Brightness.light, colors: SlideColors.ocean);
    final again = buildTheme(Brightness.light, colors: SlideColors.ember);

    expect(
      again.colorScheme,
      first.colorScheme,
      reason: "What stays of the last theme should not leak into the next",
    );
    expect(
      other.colorScheme.error,
      ColorScheme.fromSeed(
        seedColor: SlideColors.ocean.of(Brightness.light).shapes.first,
      ).error,
      reason: "Each theme takes the colors that go with its own first one",
    );
  });

  test("numbers have digits of one width in the code face", () {
    final tokens = buildTheme(Brightness.light).extension<SlideTheme>()!;

    expect(
      (tokens.numbers.fontFamily, tokens.numbers.fontFeatures),
      equals((atkinsonMonoFamily, const [FontFeature.tabularFigures()])),
      reason: "Counters should not shift as their digits change",
    );
    expect(
      SlideTheme.fallback(ThemeData()).numbers.fontFeatures,
      contains(const FontFeature.tabularFigures()),
      reason: "The fallback tokens should also set figures of one width",
    );
  });
}
