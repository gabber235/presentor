import "dart:async";
import "dart:ui" show AppExitResponse;

import "package:flutter/foundation.dart";
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/browser.dart";
import "package:presentor/presentor.dart";
import "package:presentor/takes.dart";
import "package:presentor_launcher/src/deck_picker.dart";
import "package:presentor_launcher/src/deck_stage.dart";
import "package:presentor_launcher/src/opening/opening.dart";
import "package:presentor_launcher/src/picker_chrome.dart";
import "package:presentor_launcher/src/playback_meter.dart";
import "package:presentor_launcher/src/studio/live_sound_player.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_screen.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio/take_store.dart";

/// Shows a [DeckPicker] and then the started talk. Escape returns to the
/// picker with the talk reset.
///
/// Escape reaches the launcher as a [DismissIntent]: from the app's default
/// shortcuts, or from the presentation when its window is not fullscreen.
///
/// S opens the studio of a talk whose studio opens a session ([studios]),
/// at the stage the presentation shows, and closes it again, presenting
/// from the stage at the studio's playhead.
///
/// In a browser the address holds the id of the talk ([SlideLinks]), so a link
/// opens the talk and slide it was copied from.
class LauncherApp extends StatefulWidget {
  /// Creates the launcher for [talks].
  const LauncherApp({
    required this.talks,
    this.themeMemory = const ThemeModeMemory.userFile(),
    this.talksFolder,
    this.talkFolders = const {},
    this.studios = const {},
    this.pictures = const {},
    super.key,
  });

  /// Every talk the picker offers by its id, usually the generated list of the
  /// talks folder.
  final Map<String, Deck> talks;

  /// Remembers whether talks are shown light, dark or following the
  /// system.
  final ThemeModeMemory themeMemory;

  /// The root of the talks folder, where the style picker saves the folder
  /// style. See [DeckPicker.talksFolder].
  final String? talksFolder;

  /// Source folders where individual talks may override the folder style.
  final Map<Deck, String> talkFolders;

  /// The studio of each talk whose studio file the launcher follows, such
  /// as from `followStudios`: a started talk plays its layer over its own
  /// overrides, and plays again from where it is when it changes. A talk
  /// whose studio opens a session (only when run from a talks folder on a
  /// desktop) opens its studio with S, which owns that session until it
  /// closed.
  final Map<Deck, TalkStudio> studios;

  /// The picture each talk with 3D opens with, until that is ready.
  final Map<Deck, StoredPicture> pictures;

  @override
  State<LauncherApp> createState() => _LauncherAppState();
}

class _LauncherAppState extends State<LauncherApp> {
  DeckSelection? _started;
  late final _themeMode = ThemeModeSetting(memory: widget.themeMemory);
  final _tab = browserTab;
  VoidCallback? _stopLinks;

  @override
  void initState() {
    super.initState();
    _started = _linked;
    _stopLinks = _tab?.onFragment(() {
      final linked = _linked;
      if (linked == null || linked.deck == _started?.deck) return;
      setState(() => _started = linked);
    });
  }

  @override
  void reassemble() {
    super.reassemble();
    for (final picture in widget.pictures.values) {
      picture.stop();
    }
  }

  @override
  void dispose() {
    _stopLinks?.call();
    _themeMode.dispose();
    super.dispose();
  }

  /// The talk the address of the page asks for, whose slides read the rest.
  DeckSelection? get _linked {
    final tab = _tab;
    final name = tab == null ? null : SlideLinks.talkIn(tab);
    if (name == null) return null;
    final deck = widget.talks[name];
    return deck == null ? null : DeckSelection(deck);
  }

  @override
  Widget build(BuildContext context) {
    final started = _started;
    return _ThemedApp(
      setting: _themeMode,
      deck: started?.deck,
      home: started == null
          ? DeckPicker(
              decks: widget.talks.values.toList(),
              onStart: (selection) => setState(() => _started = selection),
              talksFolder: widget.talksFolder,
              talkFolders: widget.talkFolders,
              pictures: widget.pictures,
            )
          : Actions(
              actions: {
                DismissIntent: CallbackAction<DismissIntent>(
                  onInvoke: (intent) {
                    setState(() => _started = null);
                    _tab?.replaceFragment("");
                    return null;
                  },
                ),
              },
              child: SlideLinkScope(
                talk: widget.talks.entries
                    .firstWhere((talk) => talk.value == started.deck)
                    .key,
                child: TalkView(
                  key: ObjectKey(started),
                  deck: started.deck,
                  studio: widget.studios[started.deck],
                  picture: widget.pictures[started.deck],
                  start: started.position,
                ),
              ),
            ),
    );
  }
}

/// The app of one talk, as `presentor run` and `presentor build` open a
/// talk they name: the talk presented, with no picker to go back to, and
/// its studio on S when [studio] opens a session.
class TalkApp extends StatefulWidget {
  /// Creates the app of [deck] with its [studio].
  const TalkApp({
    required this.deck,
    this.studio,
    this.picture,
    this.themeMemory = const ThemeModeMemory.userFile(),
    super.key,
  });

  /// The talk.
  final Deck deck;

  /// The talk's studio file, followed live, and how to open the session
  /// that writes it; null for a talk without one.
  final TalkStudio? studio;

  /// The picture the talk opens with, until its 3D is ready.
  final StoredPicture? picture;

  /// Remembers whether the talk is shown light, dark or following the
  /// system.
  final ThemeModeMemory themeMemory;

  @override
  State<TalkApp> createState() => _TalkAppState();
}

class _TalkAppState extends State<TalkApp> {
  late final _themeMode = ThemeModeSetting(memory: widget.themeMemory);

  @override
  void reassemble() {
    super.reassemble();
    widget.picture?.stop();
  }

  @override
  void dispose() {
    _themeMode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _ThemedApp(
    setting: _themeMode,
    deck: widget.deck,
    home: TalkView(
      deck: widget.deck,
      studio: widget.studio,
      picture: widget.picture,
    ),
  );
}

/// A talk presented from [start], playing its [studio] layer live, whose
/// studio S opens when the studio opens a session, at the stage the
/// presentation shows, and closes again, presenting from the stage at the
/// studio's playhead. The studio opens its session on S and disposes it
/// once it closed. Closing the studio, also by leaving the talk or by the
/// app going away, keeps a voice take being recorded: the session is
/// disposed only after that take is kept.
class TalkView extends StatefulWidget {
  /// Presents [deck] from [start], or where the deck starts.
  const TalkView({
    required this.deck,
    this.studio,
    this.picture,
    this.start,
    super.key,
  });

  /// The talk, without its studio layer.
  final Deck deck;

  /// The talk's studio file, followed live, and how to open its session,
  /// or null.
  final TalkStudio? studio;

  /// The picture the talk opens with, until its 3D is ready.
  final StoredPicture? picture;

  /// Where the presentation starts, or null for the deck's own start.
  final PresentationPosition? start;

  @override
  State<TalkView> createState() => _TalkViewState();
}

class _TalkViewState extends State<TalkView> {
  late PresentationPosition? _start = widget.start;
  int _shown = 0;
  StudioController? _studio;
  final _ending = <Future<void>>{};
  late final AppLifecycleListener _exit;
  late final _soundSetting = LiveSoundSetting(
    memory: LiveSoundMemory.userFile(widget.deck.title),
    fresh: const LiveSoundChoice(on: kIsWeb),
  );
  LiveSoundPlayer? _sound;
  TakeRecorder? _take;

  /// The performance that ended and is not on disk yet, kept until it is or
  /// the presenter lets go of it.
  TakeRecorder? _unsaved;
  Future<bool>? _savingTake;
  OverlayEntry? _unsavedNote;
  bool _showTakes = false;

  late OverlayState _overlay;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _overlay = Overlay.of(context, rootOverlay: true);
  }

  @override
  void initState() {
    super.initState();
    _openSound();
    _exit = AppLifecycleListener(onExitRequested: _endBeforeExit);
  }

  @override
  void dispose() {
    if (_studio case final studio?) _ending.add(studio.end().logged());
    unawaited(_endAfterLeaving());
    _closeSound();
    widget.picture?.release();
    _soundSetting.dispose();
    super.dispose();
  }

  void _openSound() {
    final studio = widget.studio;
    final open = studio?.openSound;
    if (studio == null || open == null) return;
    _sound = LiveSoundPlayer(
      layer: studio.live,
      liveEffects: widget.deck.liveEffects,
      library: studio.library,
      open: open,
      setting: _soundSetting,
      recorder: () => _take,
    );
  }

  /// Ends the live sound once nothing below shows it any more.
  void _closeSound() {
    final sound = _sound;
    _sound = null;
    if (sound == null) return;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => unawaited(sound.dispose().logged()),
    );
  }

  /// Goes on guarding the exit of the app until what this talk still saves
  /// is on disk.
  Future<void> _endAfterLeaving() async {
    if (!await _endTake()) return;
    await Future.wait(_ending);
    _exit.dispose();
  }

  Future<AppExitResponse>? _exiting;

  /// Ends the open studio and waits for every studio still closing and for
  /// the performance, so all of it is on disk before the app exits. The app
  /// stays while the studio needs a decision first
  /// ([StudioController.settle]) or the performance is not saved.
  Future<AppExitResponse> _endBeforeExit() =>
      _exiting ??= _saveBeforeExit().whenComplete(() => _exiting = null);

  Future<AppExitResponse> _saveBeforeExit() async {
    final slow = Timer(300.ms, _tellSaving);
    try {
      if (_studio case final studio? when !await studio.settle()) {
        return AppExitResponse.cancel;
      }
      if (!await _endTake()) return AppExitResponse.cancel;
      await Future.wait([?_studio?.end().logged(), ..._ending]);
      return AppExitResponse.exit;
    } finally {
      slow.cancel();
      _savingNote?.remove();
      _savingNote = null;
    }
  }

  OverlayEntry? _savingNote;

  void _tellSaving() {
    _savingNote = _tell(Text("Saving before closing", style: 15.0.chrome()));
  }

  /// Shows [content] over the talk or the studio until it is removed.
  OverlayEntry? _tell(Widget content) {
    if (!_overlay.mounted) return null;
    final note = OverlayEntry(
      builder: (context) => Align(
        alignment: const Alignment(0, -.8),
        child: ChromeSurface(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          child: content,
        ),
      ),
    );
    _overlay.insert(note);
    return note;
  }

  void _openStudio(PresentationPosition at) {
    final studio = widget.studio;
    final open = studio?.openSession;
    if (studio == null || open == null) return;
    _closeSound();
    final take = _take;
    final opened = StudioController(
      deck: widget.deck,
      session: open(),
      start: at,
    );
    setState(() {
      _studio = opened;
      _showTakes = take != null;
    });
    if (take != null) unawaited(_showTake(take.id, opened));
  }

  /// Saves the take that was recorded and opens it in [studio].
  Future<void> _showTake(String id, StudioController studio) async {
    final isSaved = await _endTake();
    final takes = studio.takes;
    if (takes == null || studio.closed) return;
    await takes.refresh();
    if (isSaved && !studio.closed) return takes.open(id);
  }

  /// Leaves the studio and records the performance that follows.
  Future<void> _perform() async {
    final store = _studio?.session.takes;
    if (store == null) return;
    if (!await _endTake() || !mounted || _studio == null) return;
    _take = TakeRecorder(
      capturesAudio: true,
      id: "take_${DateTime.now().toUtc().microsecondsSinceEpoch}",
      talk: _studio?.talkId ?? widget.deck.title,
      title: widget.deck.title,
      studio: widget.studio?.live.value.withLibrary(
        widget.studio?.library?.value ?? SoundLibrary.none,
      ),
      open: store.begin,
    );
    await _closeStudio();
  }

  /// Ends the take being recorded and says whether every performance is on
  /// disk. When one is not, the presenter reads why, with a way to try again
  /// or to go on without it.
  Future<bool> _endTake() {
    _unsaved ??= _take;
    _take = null;
    return _savingTake ??= _saveTake().whenComplete(() => _savingTake = null);
  }

  Future<bool> _saveTake() async {
    final take = _unsaved;
    if (take == null) return true;
    try {
      await take.close();
    } on TakeStoreException catch (error) {
      debugPrint("studio: $error");
      _tellUnsaved(take, "$error");
      return false;
    }
    _letGoOf(take);
    return true;
  }

  /// Lets go of [take], once nothing below shows it any more.
  void _letGoOf(TakeRecorder take) {
    _unsavedNote?.remove();
    _unsavedNote = null;
    _unsaved = null;
    WidgetsBinding.instance.addPostFrameCallback((_) => take.dispose());
  }

  void _tellUnsaved(TakeRecorder take, String reason) {
    _unsavedNote?.remove();
    _unsavedNote = _tell(
      Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Text(reason, style: 15.0.chrome()),
          ),
          PickerButton(
            key: const ValueKey("take_save_performance"),
            label: "Try again",
            scale: .7,
            onPressed: () => unawaited(_saveAgain(take)),
          ),
          PickerButton(
            key: const ValueKey("take_leave_performance"),
            label: "Go on without it",
            scale: .7,
            kind: PickerButtonKind.secondary,
            onPressed: () {
              _letGoOf(take);
              if (!mounted) unawaited(_endAfterLeaving());
            },
          ),
        ],
      ),
    );
  }

  Future<void> _saveAgain(TakeRecorder take) async {
    if (!mounted) return _endAfterLeaving();
    if (_studio case final studio?) return _showTake(take.id, studio);
    await _endTake();
  }

  Future<void> _closeStudio() async {
    final studio = _studio;
    if (studio == null) return;
    final at = studio.shown?.stage.position ?? PresentationPosition.start;
    final ending = studio.end().logged();
    _ending.add(ending);
    setState(() {
      _studio = null;
      _start = at;
      _shown++;
      _openSound();
    });
    await ending;
    _ending.remove(ending);
  }

  @override
  Widget build(BuildContext context) {
    if (_studio case final studio?) {
      return Scaffold(
        backgroundColor: ChromeColors.navy,
        body: StudioScreen(
          key: ObjectKey(studio),
          controller: studio,
          onClose: _closeStudio,
          onPerform: studio.session.takes == null
              ? null
              : () => unawaited(_perform()),
          showTakes: _showTakes,
        ),
      );
    }
    final presented = TakeRecorderScope(
      recorder: _take,
      child: KeyedSubtree(key: ValueKey(_shown), child: _presented()),
    );
    if (widget.studio?.openSession == null) return presented;
    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.keyS): _OpenStudio(),
      },
      child: Actions(
        actions: {
          _OpenStudio: _OpenStudioAction(
            (at) => _openStudio(at ?? _start ?? PresentationPosition.start),
          ),
        },
        child: presented,
      ),
    );
  }

  /// The talk with the picture it opens with. A performance that is recorded
  /// has none, as its film would not show it either.
  Widget _presented() => switch (widget.picture) {
    final picture? => FirstPictureScope(
      _take == null ? picture : null,
      child: _talk(),
    ),
    null => _talk(),
  };

  Widget _talk() {
    final deck = widget.deck;
    final start = _start;
    final live = widget.studio?.live;
    if (live == null) {
      return Builder(builder: (context) => deck.build(context, start: start));
    }
    final presented = ValueListenableBuilder(
      valueListenable: live,
      builder: (context, studio, _) =>
          deck.withStudio(studio).build(context, start: start),
    );
    final sound = _sound;
    if (sound == null) return presented;
    return LiveSoundScope(
      sound: sound,
      meter: const PlaybackMeter(),
      child: presented,
    );
  }
}

/// The [MaterialApp] of the launcher and of one talk, themed as [deck], or
/// as the launcher without one, light, dark or following the system as
/// [setting] says.
class _ThemedApp extends StatelessWidget {
  const _ThemedApp({
    required this.setting,
    required this.deck,
    required this.home,
  });

  final ThemeModeSetting setting;
  final Deck? deck;
  final Widget home;

  @override
  Widget build(BuildContext context) => ThemeModeScope(
    setting: setting,
    child: ValueListenableBuilder(
      valueListenable: setting,
      builder: (context, mode, _) => MaterialApp(
        title: deck?.title ?? "Presentor",
        theme: deck?.effectiveTheme ?? buildTheme(Brightness.light),
        darkTheme: deck?.effectiveDarkTheme ?? buildTheme(Brightness.dark),
        themeMode: mode,
        debugShowCheckedModeBanner: false,
        home: home,
      ),
    ),
  );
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

extension on Future<void> {
  /// Waits for the studio to end, and logs why it could not instead of
  /// failing, so a part of its session that fails to let go never keeps
  /// the app from closing the studio or quitting.
  Future<void> logged() async {
    try {
      await this;
    } on Object catch (error, stack) {
      debugPrint("studio: could not end: $error\n$stack");
    }
  }
}
