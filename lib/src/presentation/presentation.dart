import "package:flutter_hooks/flutter_hooks.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Presents [slides] full window: it plays their animations, handles the keyboard, clicker and swipes, and offers the overview, presenter view and timing tools.
/// | Most apps show a [Deck] through [DeckApp] or the launcher instead of building this directly.
class Presentation extends StatefulWidget {
  /// Creates a presentation of [slides].
  const Presentation({
    required this.slides,
    this.designSize,
    this.letterboxColor = Colors.black,
    this.fullscreen = const WindowFullscreenController(),
    this.initialSlide,
    this.initialStage = 0,
    this.positionMemory = const PositionMemory.debugFile(),
    this.title,
    this.plannedDuration,
    this.rehearsals,
    this.autoplay,
    this.reviewAdvance = ReviewAdvance.resume,
    this.overrides = Overrides.none,
    this.extensions = const [],
    this.secrets = false,
    this.reducesMotion,
    super.key,
  }) : assert(initialStage >= 0, "initialStage must not be negative");

  /// Whether the slides keep secrets, hidden every time the presentation
  /// starts until the presenter reveals them. See [Deck.secrets].
  final bool secrets;

  /// Whether moves are cut to their end ([Presentor.reducesMotion]), or null,
  /// the default, to follow what the system asks for
  /// ([MediaQueryData.disableAnimations]).
  final bool? reducesMotion;

  /// Optional domain behavior attached to this presentation.
  final List<PresentationExtension> extensions;

  /// The time planned for the whole talk. With the plans of its steps
  /// ([AnimationRef.plan]), the presenter view tells whether the presenter
  /// is ahead or behind.
  final Duration? plannedDuration;

  /// Where to record how long each step takes, run after run. The presenter
  /// view shows the time usually spent on each step from it. Without it,
  /// nothing is recorded.
  final RehearsalLog? rehearsals;

  /// The slides, in the order they are presented.
  final List<Slide> slides;

  /// Presses next by itself, so the deck plays on its own, or `null` (the
  /// default) when only the presenter moves on. See [Autoplay].
  final Autoplay? autoplay;

  /// What Forward does on reaching the saved visit unless a slide overrides it.
  final ReviewAdvance reviewAdvance;

  /// The values of the deck's knobs and the times of its stages, beats and
  /// marks, by key, in place of those of their code. Live, a beat plays its
  /// length and marks from it, and a stage's hold decides when [autoplay]
  /// and every play through of a stage press next. See [Overrides].
  final Overrides overrides;

  /// The name of the deck, shown above the [SlideOverview].
  final String? title;

  /// The slide to start on, counting from 0, for example while working on
  /// it.
  ///
  /// The presentation starts at the first of these that is set:
  /// `--dart-define=PRESENTOR_START=7:2`, in a browser the slide its address
  /// names ([SlideLinks]), [initialSlide] with [initialStage], the position remembered by [positionMemory], and
  /// finally the first slide. The slide starts from the world the slides
  /// before it leave behind, as [Presentor.jumpTo] shows it.
  final int? initialSlide;

  /// The stage of [initialSlide] to start at, as if next had been pressed
  /// that many times. Ignored without an [initialSlide].
  final int initialStage;

  /// Remembers the current slide and stage so the presentation continues
  /// there after a restart.
  ///
  /// By default the position is kept in a temporary file in debug builds.
  /// Pass [PositionMemory.none] to always start from the beginning, or a
  /// [PositionMemory.debugFile] with its own name when one app shows several
  /// presentations.
  final PositionMemory positionMemory;

  /// The logical size every slide is designed for, for example
  /// `Size(1920, 1080)`.
  ///
  /// When set, slides are laid out on a canvas of exactly this size, which is
  /// scaled to fit the window and centered with [letterboxColor] around it.
  /// Layout, hit testing and `MediaQuery` sizes inside the slides all use
  /// canvas units, so a deck looks the same on any screen. When `null` (the
  /// default) slides fill the window directly.
  final Size? designSize;

  /// The color of the bars around the canvas when [designSize] is set and the
  /// window has a different aspect ratio.
  final Color letterboxColor;

  /// Switches the window in and out of fullscreen for the fullscreen keys.
  final FullscreenController fullscreen;

  /// The signals of the presentation around [context], or `null` outside one.
  /// | With [listen], the caller rebuilds when the presentation changes.
  static Signals? maybeSignalsOf(BuildContext context, {bool listen = true}) {
    if (listen) {
      return context
          .dependOnInheritedWidgetOfExactType<PresentationData>()
          ?.signals;
    }

    final data =
        context
                .getElementForInheritedWidgetOfExactType<PresentationData>()
                ?.widget
            as PresentationData?;

    return data?.signals;
  }

  /// The presentor of the closest presentation around [context], without
  /// depending on it.
  static Presentor? maybePresentorOf(BuildContext context) {
    final data =
        context
                .getElementForInheritedWidgetOfExactType<PresentationData>()
                ?.widget
            as PresentationData?;
    return data?.presentor;
  }

  /// The plan and the rehearsals of the closest presentation around
  /// [context], without depending on it.
  static TalkTiming? maybeTalkTimingOf(BuildContext context) {
    final data =
        context
                .getElementForInheritedWidgetOfExactType<PresentationData>()
                ?.widget
            as PresentationData?;
    return data?.talkTiming;
  }

  /// The signals of the presentation around [context]; throws outside one.
  static Signals signalsOf(BuildContext context, {bool listen = true}) {
    return maybeSignalsOf(context, listen: listen) ??
        (throw StateError(
          "Did you forget to wrap your app in a Presentation?",
        ));
  }

  @override
  State<Presentation> createState() => _PresentationState();
}

class _PresentationState extends State<Presentation> {
  late Presentor _presentor;
  late Signals _signals;
  late TalkTiming _talkTiming;
  final _secrets = SecretSwitch();
  bool _reassembled = false;
  bool _reducesMotion = false;
  late final _links = SlideLinks.maybeOf(context);
  VoidCallback? _unfollow;

  @override
  void initState() {
    super.initState();
    _signals = Signals(overrides: widget.overrides);
    _presentor = _createPresentor(_startPosition());
    _talkTiming = _createTalkTiming();
  }

  TalkTiming _createTalkTiming() => TalkTiming(
    presentor: _presentor,
    plannedDuration: widget.plannedDuration,
    log: widget.rehearsals,
  );

  PresentationPosition _startPosition() {
    final initialSlide = widget.initialSlide;
    return PresentationPosition.fromEnvironment ??
        _links?.read() ??
        (initialSlide == null
            ? null
            : PresentationPosition(initialSlide, widget.initialStage)) ??
        widget.positionMemory.read() ??
        PresentationPosition.start;
  }

  Presentor _createPresentor(PresentationPosition start) {
    final presentor =
        Presentor(
            signals: _signals,
            slides: widget.slides,
            start: start,
            autoplay: widget.autoplay,
            reviewAdvance: widget.reviewAdvance,
          )
          ..reducesMotion = _reducesMotion
          ..addListener(_rebuild);
    presentor.position.addListener(_rememberPosition);
    _unfollow?.call();
    _unfollow = _links?.follow(presentor);
    return presentor;
  }

  void _rebuild() => setState(() {});

  void _rememberPosition() {
    widget.positionMemory.write(_presentor.position.value);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion();
  }

  void _reduceMotion() => _presentor.reducesMotion = _reducesMotion =
      widget.reducesMotion ?? MediaQuery.disableAnimationsOf(context);

  @override
  void reassemble() {
    super.reassemble();
    // The slides may have changed in place, so the play the presentor
    // shares is played again.
    Playthrough.forgetSharedInReload();
    _reassembled = true;
  }

  @override
  void didUpdateWidget(covariant Presentation oldWidget) {
    super.didUpdateWidget(oldWidget);
    _reloadAfterReassemble(oldWidget.slides);
    if (oldWidget.overrides != widget.overrides ||
        oldWidget.reviewAdvance != widget.reviewAdvance) {
      _override();
    }
    _reduceMotion();
  }

  /// Plays the deck again with the new [Presentation.overrides], from the
  /// position it shows.
  void _override() {
    final position = _presentor.position.value;
    final accepted = _presentor.accepted;
    _talkTiming.dispose();
    _presentor.dispose();
    _signals = Signals(overrides: widget.overrides);
    _presentor = _createPresentor(position)..restoreAccepted(accepted);
    _talkTiming = _createTalkTiming();
  }

  void _reloadAfterReassemble(List<Slide> previousSlides) {
    if (!_reassembled) return;
    _reassembled = false;

    final position = _presentor.position.value.afterSlidesChanged(
      previousSlides,
      widget.slides,
    );
    final accepted = _presentor.accepted;
    _talkTiming.dispose();
    _presentor.dispose();
    _signals.patchAll(const {});
    _presentor = _createPresentor(position)..restoreAccepted(accepted);
    _talkTiming = _createTalkTiming();
  }

  @override
  void dispose() {
    _unfollow?.call();
    _talkTiming.dispose();
    _presentor.dispose();
    _secrets.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _reloadAfterReassemble(widget.slides);
    Widget presentation = PresentationData(
      presentor: _presentor,
      signals: _signals,
      talkTiming: _talkTiming,
      child: PresentationView(
        presentor: _presentor,
        designSize: widget.designSize,
        letterboxColor: widget.letterboxColor,
        fullscreen: widget.fullscreen,
        title: widget.title,
      ),
    );
    for (final extension in widget.extensions.reversed) {
      final child = presentation;
      presentation = Builder(
        builder: (context) => extension.build(
          context,
          presentor: _presentor,
          title: widget.title,
          child: child,
        ),
      );
    }
    return ValueListenableBuilder(
      valueListenable: _secrets,
      builder: (context, hidden, child) => SecretMode(
        hidden: widget.secrets && hidden,
        control: widget.secrets ? _secrets : null,
        child: child!,
      ),
      child: presentation,
    );
  }
}

/// Shares the running presentation with the widgets below it. Read it through [Presentation.signalsOf] and friends.
class PresentationData extends InheritedWidget {
  /// Creates the shared data of [presentor].
  const PresentationData({
    required super.child,
    required this.presentor,
    required this.signals,
    this.talkTiming,
    this.isBeside = false,
    super.key,
  });

  /// The presentation that plays the slides.
  final Presentor presentor;

  /// The signals the slides read.
  final Signals signals;

  /// The plan and rehearsals of the talk, when there are any.
  final TalkTiming? talkTiming;

  /// Whether the widgets below it stand beside the slides that are shown, such
  /// as the controls of Studio. A slide can then change its signals while they
  /// may not be built any more in that frame, and they follow in the next.
  final bool isBeside;

  @override
  bool updateShouldNotify(covariant PresentationData oldWidget) {
    return presentor != oldWidget.presentor ||
        signals != oldWidget.signals ||
        isBeside != oldWidget.isBeside ||
        talkTiming != oldWidget.talkTiming;
  }
}

/// Shows a running [presentor] full window, with input handling and scaling, for when the [Presentor] is made elsewhere.
class PresentationView extends HookWidget {
  /// Creates the view of [presentor].
  const PresentationView({
    required this.presentor,
    this.designSize,
    this.letterboxColor = Colors.black,
    this.fullscreen = const WindowFullscreenController(),
    this.title,
    super.key,
  });

  /// The presentation shown.
  final Presentor presentor;

  /// The name of the deck, shown in slide footers and the overview.
  final String? title;

  /// The size slides are laid out at before they are scaled to fit, see [DesignCanvas].
  final Size? designSize;

  /// The color of the bars beside or around the scaled slides.
  final Color letterboxColor;

  /// Enters and leaves fullscreen; the window itself by default.
  final FullscreenController fullscreen;

  @override
  Widget build(BuildContext context) {
    final isLive = DrawnFor.of(context) == DrawnFor.audience;
    useEffect(() => isLive ? presentor.watch() : null, [presentor, isLive]);
    final pictures = FirstPictures.maybeOf(context);
    useEffect(() => pictures?.follow(presentor), [presentor, pictures]);
    useTicker(presentor.tick, running: presentor.awake);
    return Scaffold(
      body: Interaction(
        presentor: presentor,
        fullscreen: fullscreen,
        designSize: designSize,
        title: title,
        child: DesignCanvas(
          designSize: designSize,
          letterboxColor: letterboxColor,
          child: PresentedSlides(presentor: presentor, title: title),
        ),
      ),
    );
  }
}

extension on FirstPictures {
  /// Has the pictures ready of where [presentor] is and may go next, until the
  /// callback that comes back is called.
  VoidCallback follow(Presentor presentor) {
    void look() {
      final PresentationPosition(:slide, :stage) = presentor.position.value;
      expect({
        for (final (slide, stage) in [
          (slide, stage),
          (slide, stage + 1),
          (slide + 1, 0),
        ])
          if (presentor.slides.elementAtOrNull(slide) case final slide?)
            FirstLook.momentOf(slide, stage),
      });
    }

    look();
    presentor.position.addListener(look);
    return () => presentor.position.removeListener(look);
  }
}

/// The world of [presentor]'s deck as the audience sees it: every actor on
/// stage, among them the page of the shown slide, over the page of the
/// slide before it while it enters. Lay it out at the design size, as in a
/// [DesignCanvas].
///
/// Only what is on stage is built, and an actor keeps its state for as long
/// as it stays there, from one slide into the next.
///
/// Inside a [SlideMirror] it is a second copy that follows the same
/// signals, such as the live picture in the presenter view.
class PresentedSlides extends StatelessWidget {
  /// Creates the slides of [presentor].
  const PresentedSlides({required this.presentor, this.title, super.key});

  /// The presentation whose world is shown.
  final Presentor presentor;

  /// The name of the deck, shown in slide footers.
  final String? title;

  @override
  Widget build(BuildContext context) => DeckWorld(title: title);
}

/// Marks [child] as a second copy of slides that are built elsewhere too,
/// following the same signals.
///
/// Nothing a slide lays out is written into its signals, so both copies can
/// be on screen at once. Content that only works live ([LiveOnly]) shows its
/// placeholder.
class SlideMirror extends StatelessWidget {
  /// Marks [child] as a mirror of slides shown elsewhere.
  const SlideMirror({required this.child, super.key});

  /// The mirrored slides.
  final Widget child;

  @override
  Widget build(BuildContext context) => LiveMode(enabled: false, child: child);
}
