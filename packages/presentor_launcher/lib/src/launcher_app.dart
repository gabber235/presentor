import "package:flutter/foundation.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/deck_picker.dart";
import "package:presentor_launcher/src/deck_stage.dart";

/// Shows a [DeckPicker] and then the started talk. Escape returns to the
/// picker with the talk reset.
///
/// Escape reaches the launcher as a [DismissIntent]: from the app's default
/// shortcuts, or from the presentation when its window is not fullscreen.
class LauncherApp extends StatefulWidget {
  /// Creates the launcher for [talks].
  const LauncherApp({
    required this.talks,
    this.themeMemory = const ThemeModeMemory.userFile(),
    this.talksFolder,
    this.studio = const {},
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

  /// The studio settings of each talk that has them live, such as from
  /// its studio file ([followStudios]): a started talk plays them over its
  /// own overrides, and plays again from where it is when they change.
  final Map<Deck, ValueListenable<Overrides>> studio;

  @override
  State<LauncherApp> createState() => _LauncherAppState();
}

class _LauncherAppState extends State<LauncherApp> {
  DeckSelection? _started;
  late final _themeMode = ThemeModeSetting(memory: widget.themeMemory);

  @override
  void dispose() {
    _themeMode.dispose();
    super.dispose();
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
                  onInvoke: (intent) => setState(() => _started = null),
                ),
              },
              child: KeyedSubtree(
                key: ObjectKey(started),
                child: _presented(started),
              ),
            ),
    );
  }

  Widget _presented(DeckSelection started) {
    final deck = started.deck;
    final studio = widget.studio[deck];
    if (studio == null) {
      return Builder(
        builder: (context) => deck.build(context, start: started.position),
      );
    }
    return ValueListenableBuilder(
      valueListenable: studio,
      builder: (context, overrides, _) => deck
          .copyWith(overrides: deck.overrides.merge(overrides))
          .build(context, start: started.position),
    );
  }
}
