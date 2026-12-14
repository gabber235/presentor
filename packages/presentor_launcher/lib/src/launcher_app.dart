import "package:flutter/foundation.dart";
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/deck_picker.dart";
import "package:presentor_launcher/src/deck_stage.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_screen.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";

/// Shows a [DeckPicker] and then the started talk. Escape returns to the
/// picker with the talk reset.
///
/// Escape reaches the launcher as a [DismissIntent]: from the app's default
/// shortcuts, or from the presentation when its window is not fullscreen.
///
/// S opens the studio of a talk that has a [StudioSession] ([studios]),
/// at the stage the presentation shows, and closes it again, presenting
/// from the stage at the studio's playhead.
class LauncherApp extends StatefulWidget {
  /// Creates the launcher for [talks].
  const LauncherApp({
    required this.talks,
    this.themeMemory = const ThemeModeMemory.userFile(),
    this.talksFolder,
    this.studio = const {},
    this.studios = const {},
    this.startWith,
    super.key,
  });

  /// Every talk the picker offers, usually the generated list of the talks folder.
  final List<Deck> talks;

  /// Remembers whether talks are shown light, dark or following the
  /// system.
  final ThemeModeMemory themeMemory;

  /// The root of the talks folder, where the style picker saves the folder
  /// style. See [DeckPicker.talksFolder].
  final String? talksFolder;

  /// The studio layer of each talk that has one live, such as from its
  /// studio file ([followStudios]): a started talk plays it over its own
  /// overrides, and plays again from where it is when it changes.
  final Map<Deck, ValueListenable<StudioLayer>> studio;

  /// The studio session of each talk whose studio file the launcher may
  /// write ([openStudioSession]): only when run from a talks folder on a
  /// desktop. A talk without one has no studio, so S does nothing.
  final Map<Deck, StudioSession> studios;

  /// The talk to present straight away, with no picker to go back to, as
  /// `presentor run <talk>` opens it; null starts in the picker.
  final Deck? startWith;

  @override
  State<LauncherApp> createState() => _LauncherAppState();
}

class _LauncherAppState extends State<LauncherApp> {
  late final DeckSelection? _first = switch (widget.startWith) {
    final deck? => DeckSelection(deck),
    null => null,
  };
  late DeckSelection? _started = _first;
  StudioController? _studio;
  late final _themeMode = ThemeModeSetting(memory: widget.themeMemory);

  @override
  void dispose() {
    _studio?.dispose();
    _themeMode.dispose();
    super.dispose();
  }

  void _openStudio(DeckSelection started, PresentationPosition at) {
    final session = widget.studios[started.deck];
    if (session == null) return;
    setState(
      () => _studio = StudioController(
        deck: started.deck,
        session: session,
        start: at,
      ),
    );
  }

  void _closeStudio() {
    final studio = _studio;
    if (studio == null) return;
    final at = studio.shown?.stage.position ?? PresentationPosition.start;
    setState(() {
      _studio = null;
      _started = DeckSelection(studio.deck, slide: at.slide, stage: at.stage);
    });
    studio.dispose();
  }

  /// Starts the selected deck at the selected slide and stage. This is the
  /// only place a talk is started.
  void _start(DeckSelection selection) => setState(() => _started = selection);

  @override
  Widget build(BuildContext context) {
    final started = _started;
    return ThemeModeScope(
      setting: _themeMode,
      child: ValueListenableBuilder(
        valueListenable: _themeMode,
        builder: (context, mode, _) => _app(started, mode),
      ),
    );
  }

  Widget _app(DeckSelection? started, ThemeMode mode) {
    return MaterialApp(
      title: started?.deck.title ?? "Presentor",
      theme: started?.deck.effectiveTheme ?? buildTheme(Brightness.light),
      darkTheme:
          started?.deck.effectiveDarkTheme ?? buildTheme(Brightness.dark),
      themeMode: mode,
      debugShowCheckedModeBanner: false,
      home: started == null
          ? DeckPicker(
              decks: widget.talks,
              onStart: _start,
              talksFolder: widget.talksFolder,
            )
          : Actions(
              actions: {
                DismissIntent: CallbackAction<DismissIntent>(
                  onInvoke: (intent) {
                    if (widget.startWith == null) {
                      setState(() => _started = null);
                    }
                    return null;
                  },
                ),
              },
              child: KeyedSubtree(
                key: ObjectKey(started),
                child: _withStudio(started),
              ),
            ),
    );
  }

  Widget _withStudio(DeckSelection started) {
    if (!widget.studios.containsKey(started.deck)) return _presented(started);
    if (_studio case final studio?) {
      return Scaffold(
        backgroundColor: ChromeColors.navy,
        body: StudioScreen(controller: studio, onClose: _closeStudio),
      );
    }
    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.keyS): _OpenStudio(),
      },
      child: Actions(
        actions: {
          _OpenStudio: _OpenStudioAction(
            (at) => _openStudio(
              started,
              at ?? PresentationPosition(started.slide, started.stage ?? 0),
            ),
          ),
        },
        child: _presented(started),
      ),
    );
  }

  Widget _presented(DeckSelection started) {
    final deck = started.deck;
    final start = identical(started, _first) ? null : started.position;
    final studio = widget.studio[deck];
    if (studio == null) {
      return Builder(builder: (context) => deck.build(context, start: start));
    }
    return ValueListenableBuilder(
      valueListenable: studio,
      builder: (context, studio, _) =>
          deck.withStudio(studio).build(context, start: start),
    );
  }
}

class _OpenStudio extends Intent {
  const _OpenStudio();
}

/// Opens the studio at the stage the presentation around the focus shows.
class _OpenStudioAction extends ContextAction<_OpenStudio> {
  _OpenStudioAction(this.open);

  final void Function(PresentationPosition? at) open;

  @override
  Object? invoke(_OpenStudio intent, [BuildContext? context]) {
    final presentation = context
        ?.findAncestorWidgetOfExactType<PresentationData>();
    open(presentation?.presentor.position.value);
    return null;
  }
}
