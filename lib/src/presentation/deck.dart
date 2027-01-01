import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Wraps the [Presentation] of a [Deck], for example to add providers or an
/// extra [Theme] around it.
typedef DeckBuilder =
    Widget Function(BuildContext context, Widget presentation);

/// Everything needed to show a list of slides as an app: its title, theme and
/// slides.
///
/// A deck is a plain description. Run it on its own with [run], or let a host
/// app such as a lesson launcher show it with [DeckApp] or [build].
class Deck {
  /// Creates a deck of [slides].
  const Deck({
    required this.title,
    required this.slides,
    this.theme,
    this.darkTheme,
    this.colors = SlideColors.sky,
    this.background,
    this.designSize = const Size(1920, 1080),
    this.group,
    this.builder,
    this.plannedDuration,
    this.rehearsals,
    this.credit = true,
    this.autoplay,
    this.reviewAdvance = ReviewAdvance.resume,
    this.overrides = Overrides.none,
    this.studio,
    this.extensions = const [],
    this.secrets = false,
    this.reducesMotion,
    this.presenter = PresenterInterface.standard,
    this.controls = const [],
  });

  Deck._copy(
    Deck deck, {
    required this.colors,
    required this.background,
    required this.studio,
    RehearsalLog? rehearsals,
    Autoplay? autoplay,
    Overrides? overrides,
    bool? secrets,
  }) : title = deck.title,
       slides = deck.slides,
       theme = deck.theme,
       darkTheme = deck.darkTheme,
       designSize = deck.designSize,
       group = deck.group,
       builder = deck.builder,
       plannedDuration = deck.plannedDuration,
       rehearsals = rehearsals ?? deck.rehearsals,
       credit = deck.credit,
       autoplay = autoplay ?? deck.autoplay,
       reviewAdvance = deck.reviewAdvance,
       overrides = overrides ?? deck.overrides,
       extensions = deck.extensions,
       secrets = secrets ?? deck.secrets,
       reducesMotion = deck.reducesMotion,
       presenter = deck.presenter,
       controls = deck.controls;

  /// The name of the deck, used as the app title.
  final String title;

  /// The slides, in the order they are presented.
  final List<Slide> slides;

  /// The theme the deck is shown with in light mode. Defaults to
  /// `buildTheme(Brightness.light, colors: colors)`.
  final ThemeData? theme;

  /// The theme the deck is shown with in dark mode. Defaults to
  /// `buildTheme(Brightness.dark, colors: colors)`.
  final ThemeData? darkTheme;

  /// The colors of the default themes, such as [SlideColors.ocean]. A
  /// [theme] or [darkTheme] given directly wins over them.
  final SlideColors colors;

  /// What every page is painted with behind its slide, such as
  /// [SlideBackground.sky], or `null` for the theme's plain paper. It is
  /// added to [effectiveTheme] and [effectiveDarkTheme], also when [theme]
  /// or [darkTheme] is given.
  final SlideBackground? background;

  /// The logical size every slide is designed for, 1920 by 1080 unless the
  /// deck says otherwise, so it looks the same on a projector, a laptop and
  /// a phone. With `null` the slides fill the window directly and each has to
  /// fit every size by itself. See [Presentation.designSize].
  final Size? designSize;

  /// The time planned for the whole deck. See
  /// [Presentation.plannedDuration].
  final Duration? plannedDuration;

  /// Where rehearsals of this deck are recorded. See
  /// [Presentation.rehearsals].
  final RehearsalLog? rehearsals;

  /// Whether the deck says which tool made it: a small "Made with
  /// Presentor" line ([PresentorCredit]) at the bottom edge of a
  /// [ClosingSlide] and on the last page of an exported handout. No other
  /// slide shows it.
  ///
  /// On by default; `Deck(credit: false)` turns it off everywhere.
  final bool credit;

  /// Presses next by itself when the deck is presented, so it plays on its
  /// own, such as a film or a loop on a screen. See [Autoplay].
  final Autoplay? autoplay;

  /// What Forward does on reaching the saved visit unless a slide overrides it.
  final ReviewAdvance reviewAdvance;

  /// The values of the deck's knobs and the times of its stages, beats and
  /// marks, by key, in place of those of their code, as its code gives
  /// them. See [Overrides].
  final Overrides overrides;

  /// What the talk's studio file gives the deck, or `null` for none: its
  /// settings, which win over [overrides], its voice, sound and music
  /// clips, and the holds its voices give. A host app, such as the
  /// launcher or the deck tool, reads it from the file or from what a build
  /// carries ([withStudio]). Kept apart from [overrides], so a report can
  /// tell what comes from the code and what from the studio.
  final StudioLayer? studio;

  /// Optional domain behavior attached to this presentation.
  final List<PresentationExtension> extensions;

  /// Whether the deck keeps secrets: content marked with [Secret], such as
  /// photos or the answers of a quiz, that the presenter must not see yet.
  ///
  /// With secrets, every [Secret] shows a stand-in each time the app
  /// starts, so the presenter can run the deck to feel its flow; Shift + H,
  /// pressed twice, reveals them, and once more hides them again. Stills,
  /// thumbnails and golden tests draw them hidden; `presentor deck --reveal`
  /// draws them as they are ([copyWith] with `secrets: false`). Without
  /// secrets, the default, every [Secret] shows its content.
  final bool secrets;

  /// Whether moves are cut to their end ([Presentor.reducesMotion]), or null,
  /// the default, to follow what the system asks for
  /// ([MediaQueryData.disableAnimations]).
  final bool? reducesMotion;

  /// What the deck adds to the presenter's tools: actions with a button and
  /// a shortcut, panels in the presenter view, or a layout of its own.
  final PresenterInterface presenter;

  /// What the presenter can change in Studio of the talk as a whole, such as
  /// an accent colour. What belongs to one slide is in its
  /// [Slide.controls].
  final List<StudioControl> controls;

  /// Every knob Studio offers, each once: those of the talk and then those of
  /// each slide.
  Set<Knob<Object>> get knobs => {
    for (final control in [
      ...controls,
      for (final slide in slides) ...slide.controls,
    ])
      ...control.knobs,
  };

  /// What the deck plays with: [overrides] with the overrides of [studio]
  /// ([StudioLayer.overrides]) merged over them.
  Overrides get playedOverrides => switch (studio) {
    final studio? => overrides.merge(studio.overrides),
    null => overrides,
  };

  /// What the deck plays with when it is presented ([build]):
  /// [playedOverrides], but without the waits of [studio] when the presenter
  /// presses next. Those waits line the beats up with a recorded voice, so
  /// live they would only hold up the motion a press asks for. With
  /// [autoplay] the deck paces itself, as its film does, and keeps them.
  Overrides get presentedOverrides => switch (studio) {
    final studio? when autoplay == null => overrides.merge(
      studio.overrides.without(StudioSetting.wait),
    ),
    _ => playedOverrides,
  };

  /// This deck with [rehearsals], [autoplay], [overrides] or [secrets] in
  /// place of its own, such as the [RehearsalFile] a host app records it
  /// in, the autoplay `presentor deck film` films it with, knobs to try, or
  /// its secrets shown. What it is not given stays as it is.
  Deck copyWith({
    RehearsalLog? rehearsals,
    Autoplay? autoplay,
    Overrides? overrides,
    bool? secrets,
  }) => Deck._copy(
    this,
    colors: colors,
    background: background,
    rehearsals: rehearsals,
    autoplay: autoplay,
    overrides: overrides,
    studio: studio,
    secrets: secrets,
  );

  /// This deck with [studio] as its studio layer in place of the one it
  /// has, such as what the talk's studio file gives as it is now.
  Deck withStudio(StudioLayer? studio) =>
      Deck._copy(this, colors: colors, background: background, studio: studio);

  /// This deck with the given colours and background. Explicit themes
  /// still take precedence over the colours.
  Deck withStyle({
    required SlideColors colors,
    required SlideBackground? background,
  }) =>
      Deck._copy(this, colors: colors, background: background, studio: studio);

  /// The sounds input during the show can start, as the [extensions] tell
  /// ([PresentationExtension.liveEffects]). No play of the scripts reaches
  /// them, so a host gets them ready beside those of [ScriptStep.sounds].
  Set<SoundTrack> get liveEffects => {
    for (final extension in extensions) ...[
      ...extension.liveEffects(this),
      ...extension.recurringEffects(this).keys,
    ],
  };

  /// The group the deck belongs to, such as the series it is part of. Hosts
  /// that list several decks show the decks of one group together.
  final String? group;

  /// Wraps the [Presentation], for setup that has to sit above the slides.
  final DeckBuilder? builder;

  /// The theme to show the deck with in light mode, resolving the default
  /// when [theme] is `null`.
  ThemeData get effectiveTheme =>
      _withBackground(theme ?? buildTheme(Brightness.light, colors: colors));

  /// The theme to show the deck with in dark mode, resolving the default
  /// when [darkTheme] is `null`.
  ThemeData get effectiveDarkTheme =>
      _withBackground(darkTheme ?? buildTheme(Brightness.dark, colors: colors));

  ThemeData _withBackground(ThemeData theme) =>
      background?.applyTo(theme) ?? theme;

  /// [effectiveTheme] or [effectiveDarkTheme], by [brightness].
  ThemeData themeFor(Brightness brightness) => switch (brightness) {
    Brightness.light => effectiveTheme,
    Brightness.dark => effectiveDarkTheme,
  };

  /// The size the slides are laid out at when shown on their own, such as in
  /// a thumbnail: [designSize], or 1920 by 1080 without one.
  Size get canvasSize => designSize ?? const Size(1920, 1080);

  /// Whether nothing but its slides, Studio and the screen decides what it opens
  /// with, so that a picture from an earlier time may stand in for that
  /// ([FirstPicture]). A deck that keeps [secrets] may have shown them then, and
  /// [extensions] or a [builder] may show what they remember, such as scores.
  bool get opensAlike => !secrets && extensions.isEmpty && builder == null;

  /// Builds the [Presentation] for this deck, wrapped by [builder] when set.
  ///
  /// The result needs a [MaterialApp] above it. Each call creates a
  /// presentation with fresh signals. It opens at [start] when given, the
  /// way [Presentation.initialSlide] does, and otherwise where
  /// [Presentation] starts by default.
  Widget build(BuildContext context, {PresentationPosition? start}) {
    final presentation = Presentation(
      slides: slides,
      title: title,
      designSize: designSize,
      initialSlide: start?.slide,
      initialStage: start?.stage ?? 0,
      plannedDuration: plannedDuration,
      rehearsals: rehearsals,
      autoplay: autoplay,
      reviewAdvance: reviewAdvance,
      overrides: presentedOverrides,
      extensions: extensions,
      secrets: secrets,
      reducesMotion: reducesMotion,
    );
    final builder = this.builder;
    final presented = PresentorCreditScope(
      enabled: credit,
      child: PresenterInterfaceScope(
        interface: presenter,
        child: builder == null ? presentation : builder(context, presentation),
      ),
    );
    final hasPicture =
        context.getInheritedWidgetOfExactType<FirstPictureScope>() != null;
    if (opensAlike || !hasPicture) return presented;
    return FirstPictureScope(null, child: presented);
  }

  /// Builds slide [slide] on its own, the way the presentation shows it at
  /// [stage], or at its last stage when [stage] is `null`. See
  /// [SlideAtStage] for [time], [playthrough], [onSettled], [errorBuilder],
  /// [slice] and [overlay]. Without a [playthrough], the slide plays with the
  /// deck's [playedOverrides] and those of [overrides] merged over them
  /// ([Overrides.merge]), such as a knob to try.
  ///
  /// The slide is laid out at [canvasSize] in [themeFor] [brightness], or
  /// the brightness of the theme around [context], and wrapped by [builder]
  /// when set, so it looks the same as in the presentation. With [secrets], each
  /// [Secret] follows the [SecretMode] around [context], hidden without
  /// one; without secrets, they show. Scale the result
  /// to show it smaller, for example with a [FittedBox]. Like [build], it
  /// needs a [MaterialApp] above it.
  Widget buildSlide(
    BuildContext context,
    int slide, {
    int? stage,
    Duration? time,
    Overrides? overrides,
    Playthrough? playthrough,
    Brightness? brightness,
    ValueChanged<int>? onSettled,
    Widget Function(BuildContext context, Exception error)? errorBuilder,
    Duration? slice,
    Widget? overlay,
  }) {
    final still = Builder(
      builder: (context) => SlideAtStage(
        slides: slides,
        index: slide,
        stage: stage,
        time: time,
        overrides: playthrough == null
            ? playedOverrides.merge(overrides ?? Overrides.none)
            : Overrides.none,
        playthrough: playthrough,
        title: title,
        onSettled: onSettled,
        errorBuilder: errorBuilder,
        slice: slice,
        overlay: overlay,
        state: PresentationContributions.stateOf(context),
      ),
    );
    final builder = this.builder;
    var slideWidget = still;
    for (final extension in extensions.reversed) {
      final child = slideWidget;
      slideWidget = Builder(
        builder: (context) =>
            extension.preview(context, deck: this, child: child),
      );
    }
    final picture = slideWidget;
    final shown = builder == null
        ? picture
        : Builder(builder: (context) => builder(context, picture));
    return SizedBox.fromSize(
      size: canvasSize,
      child: MediaQuery(
        data: MediaQuery.of(context).copyWith(size: canvasSize),
        child: Theme(
          data: themeFor(brightness ?? Theme.of(context).brightness),
          child: PresentorCreditScope(
            enabled: credit,
            child: secrets ? shown : SecretMode(hidden: false, child: shown),
          ),
        ),
      ),
    );
  }

  /// Runs this deck as the whole app, in a [DeckApp], with [runPresentor] so
  /// it can open the presenter view in a window of its own.
  ///
  /// ```dart
  /// void main() => const Deck(title: "My talk", slides: [MySlide()]).run();
  /// ```
  void run() => runPresentor(DeckApp(deck: this), title: title);
}

/// A [MaterialApp] that shows a single [Deck], light, dark or following the
/// system as the presenter picks with a [ThemeModeSetting].
class DeckApp extends StatefulWidget {
  /// Creates an app that shows [deck].
  const DeckApp({
    required this.deck,
    this.themeMemory = const ThemeModeMemory.userFile(),
    super.key,
  });

  /// The deck the app shows.
  final Deck deck;

  /// Remembers whether the deck is shown light, dark or following the
  /// system.
  final ThemeModeMemory themeMemory;

  @override
  State<DeckApp> createState() => _DeckAppState();
}

class _DeckAppState extends State<DeckApp> {
  late final _themeMode = ThemeModeSetting(memory: widget.themeMemory);

  @override
  void dispose() {
    _themeMode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final deck = widget.deck;
    return ThemeModeScope(
      setting: _themeMode,
      child: ValueListenableBuilder(
        valueListenable: _themeMode,
        builder: (context, mode, _) => MaterialApp(
          title: deck.title,
          theme: deck.effectiveTheme,
          darkTheme: deck.effectiveDarkTheme,
          themeMode: mode,
          debugShowCheckedModeBanner: false,
          home: Builder(builder: deck.build),
        ),
      ),
    );
  }
}
