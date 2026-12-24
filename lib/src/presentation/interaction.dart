import "dart:async";

import "package:flutter/foundation.dart";
import "package:flutter/services.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/presentation/presentation_history.dart";
import "package:presentor/src/presentation/take_recorder.dart";
import "package:presentor/src/presentation/take_scores.dart";
import "package:presentor/src/quiz/quiz_scripts.dart";

/// Goes back one stage.
class PreviousStage extends Intent {
  /// Creates the intent.
  const PreviousStage();
}

/// Goes on to the next stage.
class NextStage extends Intent {
  /// Creates the intent.
  const NextStage();
}

/// Goes on to the first stage of the next slide, skipping the stages left
/// on this one ([Presentor.skipToNextSlide]).
class SkipToNextSlide extends Intent {
  /// Creates the intent.
  const SkipToNextSlide();
}

/// Goes back to the first stage of the slide before, skipping the stages of
/// this one ([Presentor.skipToPreviousSlide]).
class SkipToPreviousSlide extends Intent {
  /// Creates the intent.
  const SkipToPreviousSlide();
}

/// Ends the review of something earlier and takes the talk up where the
/// presenter left it ([Presentor.returnToLive]).
class ReturnToLive extends Intent {
  /// Creates the intent.
  const ReturnToLive();
}

/// Plays the step shown again from its start as a new visit
/// ([Presentor.restartStage]).
class RestartStage extends Intent {
  /// Creates the intent.
  const RestartStage();
}

/// Marks [player] as having answered the question of the current slide
/// right, or unmarks them when they were marked ([toggleAnswer]).
/// Does nothing on a slide that takes no answers ([Slide.question]).
class ToggleAnswer extends Intent {
  /// Creates the intent to toggle [player].
  const ToggleAnswer(this.player);

  /// The player to mark or unmark.
  final Player player;
}

/// Forgets every score of the deck ([clearScores]) when invoked twice
/// within a few seconds; the first time, the dock asks to press again.
class ClearScores extends Intent {
  /// Creates the intent.
  const ClearScores();
}

/// Hides the secrets of the deck ([Secret]) when they show, and reveals
/// them when invoked twice within a few seconds while they are hidden; the
/// first time, the dock asks to press again. Does nothing in a deck
/// without [Deck.secrets].
class ToggleSecrets extends Intent {
  /// Creates the intent.
  const ToggleSecrets();
}

/// Covers the presentation with [color] until any key is pressed.
class BlankScreen extends Intent {
  /// Creates the intent to cover the slides with [color].
  const BlankScreen(this.color);

  /// The color that covers the slides.
  final Color color;
}

/// Takes away the cover of [BlankScreen], showing the slides again.
class ShowSlides extends Intent {
  /// Creates the intent.
  const ShowSlides();
}

/// Shows [slide] from its first step, counting from 0.
class GoToSlide extends Intent {
  /// Creates the intent to go to [slide].
  const GoToSlide(this.slide);

  /// The index of the slide to go to, from 0.
  final int slide;
}

/// Enters fullscreen, or leaves it when the window is fullscreen.
class ToggleFullscreen extends Intent {
  /// Creates the intent.
  const ToggleFullscreen();
}

/// Enters fullscreen.
class EnterFullscreen extends Intent {
  /// Creates the intent.
  const EnterFullscreen();
}

/// Swaps the screens of the slides and the presenter view while both are
/// fullscreen on screens of their own.
class SwapScreens extends Intent {
  /// Creates the intent.
  const SwapScreens();
}

/// Leaves fullscreen, or sends a [DismissIntent] up the tree when the window
/// is not fullscreen, so an app around the presentation can close it.
class ExitFullscreen extends Intent {
  /// Creates the intent.
  const ExitFullscreen();
}

/// Shows or hides the [TimerOverlay].
class ToggleTimer extends Intent {
  /// Creates the intent.
  const ToggleTimer();
}

/// Switches the slides to the next [ThemeMode] of the [ThemeModeScope]:
/// light, dark, system. Does nothing without a scope.
class CycleThemeMode extends Intent {
  /// Creates the intent.
  const CycleThemeMode();
}

/// Turns the sound of the talk on or off, where a [LiveSoundScope] gives
/// one.
class ToggleSound extends Intent {
  /// Creates the intent.
  const ToggleSound();
}

/// Turns [part] of the talk's sound on or off. Does nothing while the sound
/// is off.
class ToggleSoundPart extends Intent {
  /// Creates the intent to toggle [part].
  const ToggleSoundPart(this.part);

  /// The part to hear or not.
  final LiveSoundPart part;
}

/// Opens or closes the [SlideOverview].
class ToggleOverview extends Intent {
  /// Creates the intent.
  const ToggleOverview();
}

/// Picks [tool], or puts it away when it is already picked.
class ToggleTool extends Intent {
  /// Creates the intent to toggle [tool].
  const ToggleTool(this.tool);

  /// The tool to pick or put away.
  final PresenterTool tool;
}

/// Opens or closes the [PresenterView] in a window of its own. Does nothing
/// without [canOpenWindows].
class TogglePresenterView extends Intent {
  /// Creates the intent.
  const TogglePresenterView();
}

/// Shows or hides the [DebugHud]. Does nothing in release builds.
class ToggleDebugHud extends Intent {
  /// Creates the intent.
  const ToggleDebugHud();
}

/// Removes the drawing from the current slide.
class ClearInk extends Intent {
  /// Creates the intent.
  const ClearInk();
}

/// Handles the presenter's keyboard, clicker and swipe input.
///
/// | Key | Action |
/// | --- | --- |
/// | Right, Space, Page Down | Next stage |
/// | Left, Page Up | Previous stage |
/// | Shift + Right, Shift + Page Down | First stage of the next slide, skipping the stages left |
/// | Shift + Left, Shift + Page Up | First stage of the slide before |
/// | R, after going back | Return to where the talk was left |
/// | Shift + R | Play this step again from its start |
/// | 1 to 9, on a slide with a question | Mark or unmark that player as right |
/// | Shift + Backspace, twice | Clear every score of the deck |
/// | Shift + H, twice | Reveal the secrets of a deck with secrets; once more hides them |
/// | B or `.` | Black screen |
/// | W or `,` | White screen |
/// | Any key while blank | Back to the slides |
/// | F | Toggle fullscreen; with a second screen, the presenter view fills the other |
/// | F5 or Shift + F5 | Enter fullscreen |
/// | X | Swap the screens of the slides and the presenter view |
/// | Escape | Leave fullscreen, or dismiss when windowed |
/// | T | Show or hide the timer |
/// | M | Light, dark or system slides, when the app offers it |
/// | A | Sound on or off, when the app plays the talk's sound |
/// | E, U, V | The effects, the music or the voice of that sound on or off |
/// | A slide number, then Enter | Go to that slide |
/// | O | Show or hide the [SlideOverview] of every slide |
/// | L | Laser pointer on or off |
/// | D | Draw on the slide on or off |
/// | C | Clear the drawing of this slide |
/// | P | Open or close the [PresenterView] in its own window |
/// | H | Show or hide the [DebugHud], except in release builds |
///
/// Slide numbers count from 1. While a number is typed, Backspace removes
/// its last digit, Escape forgets it, and any other key forgets it and
/// does what it always does.
///
/// On a slide that takes answers (a [Slide.question] in a deck with
/// [Deck.players]), the digits mark players instead of typing a slide
/// number: 1 marks the first player, and pressing it again unmarks them.
/// 0 and digits past the last player do nothing there. Marking a player
/// plays a [Celebration] over the slide; unmarking shows nothing.
///
/// Clearing the scores asks first: the dock asks to press Shift + Backspace
/// again, and only a second press within a few seconds clears them.
///
/// In a deck with [Deck.secrets], the secrets start hidden ([SecretMode])
/// and the dock shows a lock while they are. Revealing them asks first,
/// the same way: only a second press of Shift + H within a few seconds
/// shows them. Hiding them again takes one press.
///
/// The shortcuts of the deck's own [PresenterAction]s work next to these,
/// and cannot take a key of the table except the digits. Escape also takes
/// away a question that is up. While a text field is edited, it gets every
/// key but those of a clicker ([TypingGuard]).
///
/// The presenter view takes the same keys while its window is focused, so a
/// clicker drives the presentation from either window. While it is open,
/// questions show there and not to the audience.
///
/// With a second screen, entering fullscreen also opens the presenter view
/// and gives it a screen of its own: the slides get the biggest screen and
/// the presenter view the next biggest, until X swaps them. A presenter view
/// opened later, with P, gets its screen too.
///
/// Presentation clickers send Page Up and Page Down to navigate, F5 and
/// Escape from their start button, and `.` or B from their blank button.
///
/// The laser and the pen work with a mouse, a pen and touch, such as on a
/// smartboard. While one is on, swipes do not change the stage, and Escape
/// puts it away before it leaves fullscreen. Each slide keeps its drawing
/// until C clears it.
///
/// Escape in a window sends a [DismissIntent] to the widgets around the
/// presentation, which the launcher uses to go back to its lesson picker.
class Interaction extends HookWidget {
  /// Creates the input handling of [presentor] around [child].
  const Interaction({
    required this.presentor,
    required this.child,
    this.fullscreen = const WindowFullscreenController(),
    this.designSize,
    this.title,
    this.celebration,
    super.key,
  });

  /// The presentation the input drives.
  final Presentor presentor;

  /// Builds what shows when a player is marked, or `null` for a
  /// [PlayerCelebration]. See [Deck.celebration].
  final CelebrationBuilder? celebration;

  /// Enters and leaves fullscreen; the window itself by default.
  final FullscreenController fullscreen;

  /// See [Presentation.designSize]. The [SlideOverview] lays its thumbnails
  /// out at this size, or at the size of this widget without one.
  final Size? designSize;

  /// The name of the deck, shown above the [SlideOverview].
  final String? title;

  /// The presentation, which the input handling wraps.
  final Widget child;

  static const _shortcuts = <SingleActivator, Intent>{
    SingleActivator(LogicalKeyboardKey.arrowLeft): PreviousStage(),
    SingleActivator(LogicalKeyboardKey.pageUp): PreviousStage(),
    SingleActivator(LogicalKeyboardKey.arrowRight): NextStage(),
    SingleActivator(LogicalKeyboardKey.space): NextStage(),
    SingleActivator(LogicalKeyboardKey.pageDown): NextStage(),
    SingleActivator(LogicalKeyboardKey.arrowRight, shift: true):
        SkipToNextSlide(),
    SingleActivator(LogicalKeyboardKey.pageDown, shift: true):
        SkipToNextSlide(),
    SingleActivator(LogicalKeyboardKey.arrowLeft, shift: true):
        SkipToPreviousSlide(),
    SingleActivator(LogicalKeyboardKey.pageUp, shift: true):
        SkipToPreviousSlide(),
    SingleActivator(
      LogicalKeyboardKey.backspace,
      shift: true,
      includeRepeats: false,
    ): ClearScores(),
    SingleActivator(
      LogicalKeyboardKey.keyH,
      shift: true,
      includeRepeats: false,
    ): ToggleSecrets(),
    SingleActivator(LogicalKeyboardKey.keyB): BlankScreen(Colors.black),
    SingleActivator(LogicalKeyboardKey.period): BlankScreen(Colors.black),
    SingleActivator(LogicalKeyboardKey.keyW): BlankScreen(Colors.white),
    SingleActivator(LogicalKeyboardKey.comma): BlankScreen(Colors.white),
    SingleActivator(LogicalKeyboardKey.keyF): ToggleFullscreen(),
    SingleActivator(LogicalKeyboardKey.f5): EnterFullscreen(),
    SingleActivator(LogicalKeyboardKey.f5, shift: true): EnterFullscreen(),
    SingleActivator(LogicalKeyboardKey.keyX): SwapScreens(),
    SingleActivator(LogicalKeyboardKey.escape): ExitFullscreen(),
    SingleActivator(LogicalKeyboardKey.keyR): ReturnToLive(),
    SingleActivator(
      LogicalKeyboardKey.keyR,
      shift: true,
      includeRepeats: false,
    ): RestartStage(),
    SingleActivator(LogicalKeyboardKey.keyT): ToggleTimer(),
    SingleActivator(LogicalKeyboardKey.keyM): CycleThemeMode(),
    SingleActivator(LogicalKeyboardKey.keyA): ToggleSound(),
    SingleActivator(LogicalKeyboardKey.keyE): ToggleSoundPart(
      LiveSoundPart.effects,
    ),
    SingleActivator(LogicalKeyboardKey.keyU): ToggleSoundPart(
      LiveSoundPart.music,
    ),
    SingleActivator(LogicalKeyboardKey.keyV): ToggleSoundPart(
      LiveSoundPart.voice,
    ),
    SingleActivator(LogicalKeyboardKey.keyO): ToggleOverview(),
    SingleActivator(LogicalKeyboardKey.keyL): ToggleTool(PresenterTool.laser),
    SingleActivator(LogicalKeyboardKey.keyD): ToggleTool(PresenterTool.pen),
    SingleActivator(LogicalKeyboardKey.keyC): ClearInk(),
    SingleActivator(LogicalKeyboardKey.keyP): TogglePresenterView(),
    SingleActivator(LogicalKeyboardKey.keyH): ToggleDebugHud(),
  };

  /// Whether [shortcut] belongs to the presentation itself, so a
  /// [PresenterAction] cannot take it.
  static bool reserves(SingleActivator shortcut) =>
      _shortcuts.keys.any(shortcut.sameKeysAs);

  @override
  Widget build(BuildContext context) {
    final blank = useState<Color?>(null);
    final showTimer = useState(false);
    final showOverview = useState(false);
    final typed = useState("");
    final tool = useState<PresenterTool?>(null);
    final showHud = useState(false);
    final showPresenter = useState(false);
    useListenable(fullscreen);
    final ink = useMemoized(SlideInk.new);
    useEffect(() => ink.dispose, [ink]);
    final dockFlash = useState(0);
    final sound = LiveSoundScope.maybeOf(context);
    useEffect(() => sound?.follow(presentor), [sound, presentor]);
    final recorder = TakeRecorderScope.maybeOf(context);
    final keeper = ScoreKeeper.maybeOf(context);
    final sources = TakeSources.maybeOf(context);
    useEffect(
      () => recorder?.follow(
        presentor,
        sources: [
          if (keeper != null) TakeScores(keeper, presentor: presentor),
          ...?sources?.create(presentor),
        ],
      ),
      [recorder, presentor, keeper],
    );
    final interface = PresenterInterface.of(context);
    useEffect(() {
      final conflicts = interface.conflicts;
      if (conflicts.isEmpty) return null;
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: FlutterError(conflicts.join("\n")),
          library: "presentor",
          context: ErrorDescription("while binding the presenter actions"),
        ),
      );
      return null;
    }, [interface]);
    final reviewing = useValueListenable(presentor.parked) != null;
    final history = useMemoized(PresentationHistory.new);
    useEffect(() => history.dispose, [history]);
    final pending = useState<PendingConfirmation?>(null);
    useEffect(() {
      final asked = pending.value;
      if (asked == null) return null;
      final timer = Timer(_confirmTime, () {
        if (identical(pending.value, asked)) pending.value = null;
      });
      return timer.cancel;
    }, [pending.value]);
    useEffect(() {
      void forgetElsewhere() {
        final position = pending.value?.position;
        if (position == null || position == presentor.position.value) return;
        pending.value = null;
      }

      presentor.position.addListener(forgetElsewhere);
      return () => presentor.position.removeListener(forgetElsewhere);
    }, [presentor]);
    final asking = identical(pending.value?.presentor, presentor)
        ? pending.value
        : null;
    final secrets = SecretMode.switchOf(context);
    useListenable(secrets);

    void accept(PendingConfirmation answered) {
      if (!identical(pending.value, answered)) return;
      if (!identical(answered.presentor, presentor)) return;
      pending.value = null;
      answered.onConfirmed();
    }

    /// Asks [question], or takes it as answered when it is asked already.
    void confirm(PendingConfirmation question) {
      final asked = pending.value;
      if (asked != null &&
          asked.operation == question.operation &&
          identical(asked.presentor, presentor)) {
        return accept(asked);
      }
      pending.value = question;
    }

    void invokeAction(String id) {
      final action = interface.actionOf(id);
      if (action == null || !action.isAvailable(presentor)) return;
      final question = action.confirmation;
      if (question == null) return action.onInvoke(presentor);
      confirm(
        PendingConfirmation(
          operation: "presenter_action:$id",
          question: question,
          publicQuestion: "Are you sure?",
          keys: interface.shortcutsOf(action).firstOrNull?.keyLabels ?? [],
          again: "again to confirm",
          presentor: presentor,
          position: presentor.position.value,
          onConfirmed: () {
            if (!context.mounted) return;
            final now = PresenterInterface.of(context).actionOf(id);
            if (now == null || !now.isAvailable(presentor)) return;
            now.onInvoke(presentor);
          },
        ),
      );
    }

    /// Does the presenter action [event] is a shortcut of. Returns whether
    /// there is one that can be done now.
    bool invokeShortcut(KeyEvent event) {
      for (final action in interface.actions) {
        final pressed = interface
            .shortcutsOf(action)
            .any((each) => each.accepts(event, HardwareKeyboard.instance));
        if (!pressed || !action.isAvailable(presentor)) continue;
        invokeAction(action.id);
        return true;
      }
      return false;
    }

    bool cancelPending(KeyEvent event) {
      if (asking == null || event.logicalKey != LogicalKeyboardKey.escape) {
        return false;
      }
      pending.value = null;
      return true;
    }

    /// The slide shown, with the keeper of the scores, when it takes answers.
    ({ScoreKeeper keeper, Slide slide})? answering() {
      final keeper = ScoreKeeper.maybeOf(context);
      final slide = presentor.currentSlide;
      if (keeper == null || slide == null) return null;
      if (keeper.value.questionOf(slide.id) == null) return null;
      return (keeper: keeper, slide: slide);
    }

    void togglePlayer(Player player) {
      final answer = answering();
      if (answer == null) return;
      presentor.scripts.play(toggleAnswer(answer.slide.id, player));
    }

    /// Marks the player of a digit key on a slide that takes answers.
    /// Returns whether the key was used for that.
    bool markAnswer(KeyEvent event) {
      final digit = event.digit;
      if (digit == null || showOverview.value) return false;
      final answer = answering();
      if (answer == null) return false;
      if (answer.keeper.value.playerOfDigit(digit) case final player?) {
        togglePlayer(player);
      }
      return true;
    }

    bool unblank() {
      if (blank.value == null) return false;
      blank.value = null;
      return true;
    }

    void jumpTo(int slide) {
      showOverview.value = false;
      presentor.jumpTo(PresentationPosition(slide));
    }

    /// Adds the key to the slide number being typed. Returns whether the
    /// key was used for that.
    bool typeSlideNumber(KeyEvent event) {
      if (event.digit case final digit?) {
        if (typed.value.length < _maxDigits) typed.value += "$digit";
        return true;
      }
      final number = typed.value;
      if (number.isEmpty) return false;
      typed.value = "";
      switch (event.logicalKey) {
        case LogicalKeyboardKey.backspace:
          typed.value = number.substring(0, number.length - 1);
          return true;
        case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter:
          jumpTo(int.parse(number) - 1);
          return true;
        case LogicalKeyboardKey.escape:
          return true;
      }
      return false;
    }

    Future<void> enterFullscreen() async {
      // The presenter's window opens when the tree rebuilds, and gets its
      // screen once fullscreen hears of it.
      if (fullscreen.screenCount > 1 && canOpenWindows) {
        showPresenter.value = true;
      }
      await fullscreen.enter();
    }

    KeyEventResult onKey(FocusNode node, KeyEvent event) {
      if (event is! KeyDownEvent) return KeyEventResult.ignored;
      if (unblank() ||
          cancelPending(event) ||
          (typed.value.isNotEmpty && typeSlideNumber(event)) ||
          invokeShortcut(event) ||
          markAnswer(event) ||
          typeSlideNumber(event)) {
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    final presenterOpen = showPresenter.value && canOpenWindows;
    final publicAsking = presenterOpen ? null : asking;

    return PresentationHistoryScope(
      history: history,
      child: Shortcuts(
        shortcuts: _shortcuts,
        child: Actions(
          actions: {
            PreviousStage: CallbackAction<PreviousStage>(
              onInvoke: (intent) {
                if (!unblank()) presentor.previousStage();
                return null;
              },
            ),
            NextStage: CallbackAction<NextStage>(
              onInvoke: (intent) {
                if (!unblank()) presentor.nextStage();
                return null;
              },
            ),
            SkipToNextSlide: CallbackAction<SkipToNextSlide>(
              onInvoke: (intent) {
                if (!unblank()) presentor.skipToNextSlide();
                return null;
              },
            ),
            SkipToPreviousSlide: CallbackAction<SkipToPreviousSlide>(
              onInvoke: (intent) {
                if (!unblank()) presentor.skipToPreviousSlide();
                return null;
              },
            ),
            ToggleAnswer: CallbackAction<ToggleAnswer>(
              onInvoke: (intent) => togglePlayer(intent.player),
            ),
            ClearScores: CallbackAction<ClearScores>(
              onInvoke: (intent) {
                final keeper = ScoreKeeper.maybeOf(context);
                if (keeper == null || keeper.value.players.isEmpty) return null;
                confirm(
                  PendingConfirmation(
                    operation: "clear_scores",
                    question: "Clear every score?",
                    publicQuestion: "Clear every score?",
                    keys: const ["Shift", "Backspace"],
                    again: "again to clear",
                    presentor: presentor,
                    onConfirmed: () => presentor.scripts.play(clearScores()),
                  ),
                );
                return null;
              },
            ),
            ToggleSecrets: CallbackAction<ToggleSecrets>(
              onInvoke: (intent) {
                if (secrets == null) return null;
                if (!secrets.hidden) {
                  secrets.hide();
                  dockFlash.value++;
                  return null;
                }
                confirm(
                  PendingConfirmation(
                    operation: "reveal_secrets",
                    question: "Reveal every secret?",
                    publicQuestion: "Reveal every secret?",
                    keys: const ["Shift", "H"],
                    again: "again to reveal",
                    presentor: presentor,
                    onConfirmed: () {
                      secrets.reveal();
                      dockFlash.value++;
                    },
                  ),
                );
                return null;
              },
            ),
            ReturnToLive: CallbackAction<ReturnToLive>(
              onInvoke: (intent) {
                if (presentor.parked.value == null) return null;
                showOverview.value = false;
                presentor.returnToLive();
                return null;
              },
            ),
            RestartStage: CallbackAction<RestartStage>(
              onInvoke: (intent) {
                presentor.restartStage();
                return null;
              },
            ),
            InvokePresenterAction: CallbackAction<InvokePresenterAction>(
              onInvoke: (intent) {
                invokeAction(intent.id);
                return null;
              },
            ),
            ConfirmPending: CallbackAction<ConfirmPending>(
              onInvoke: (intent) {
                accept(intent.pending);
                return null;
              },
            ),
            CancelPending: CallbackAction<CancelPending>(
              onInvoke: (intent) => pending.value = null,
            ),
            BlankScreen: CallbackAction<BlankScreen>(
              onInvoke: (intent) => blank.value = intent.color,
            ),
            ShowSlides: CallbackAction<ShowSlides>(
              onInvoke: (intent) => unblank(),
            ),
            GoToSlide: CallbackAction<GoToSlide>(
              onInvoke: (intent) {
                unblank();
                jumpTo(intent.slide);
                return null;
              },
            ),
            ToggleFullscreen: CallbackAction<ToggleFullscreen>(
              onInvoke: (intent) => fullscreen.isFullscreen
                  ? fullscreen.exit()
                  : enterFullscreen(),
            ),
            EnterFullscreen: CallbackAction<EnterFullscreen>(
              onInvoke: (intent) => enterFullscreen(),
            ),
            SwapScreens: CallbackAction<SwapScreens>(
              onInvoke: (intent) => fullscreen.swapScreens(),
            ),
            ExitFullscreen: CallbackAction<ExitFullscreen>(
              onInvoke: (intent) async {
                if (tool.value != null) {
                  tool.value = null;
                  return null;
                }
                if (!await fullscreen.exit() && context.mounted) {
                  // Start above the Scaffold: its drawer handles DismissIntent
                  // too, and would swallow it while no drawer is open.
                  final outside = Scaffold.maybeOf(context)?.context ?? context;
                  Actions.maybeInvoke(outside, const DismissIntent());
                }
                return null;
              },
            ),
            ToggleTimer: CallbackAction<ToggleTimer>(
              onInvoke: (intent) {
                showTimer.value = !showTimer.value;
                dockFlash.value++;
                return null;
              },
            ),
            CycleThemeMode: CallbackAction<CycleThemeMode>(
              onInvoke: (intent) {
                final setting = ThemeModeScope.maybeOf(context, listen: false);
                if (setting == null) return null;
                setting.cycle();
                dockFlash.value++;
                return null;
              },
            ),
            ToggleSound: CallbackAction<ToggleSound>(
              onInvoke: (intent) {
                final setting = sound?.setting;
                if (setting == null) return null;
                setting.value = setting.value.toggled();
                dockFlash.value++;
                return null;
              },
            ),
            ToggleSoundPart: CallbackAction<ToggleSoundPart>(
              onInvoke: (intent) {
                final setting = sound?.setting;
                if (setting == null || !setting.value.on) return null;
                if (!sound!.offers.value.contains(intent.part)) return null;
                setting.value = setting.value.toggledPart(intent.part);
                dockFlash.value++;
                return null;
              },
            ),
            ToggleOverview: CallbackAction<ToggleOverview>(
              onInvoke: (intent) => showOverview.value = !showOverview.value,
            ),
            ToggleTool: CallbackAction<ToggleTool>(
              onInvoke: (intent) {
                tool.value = tool.value == intent.tool ? null : intent.tool;
                dockFlash.value++;
                return null;
              },
            ),
            TogglePresenterView: CallbackAction<TogglePresenterView>(
              onInvoke: (intent) {
                if (!canOpenWindows) return null;
                showPresenter.value = !showPresenter.value;
                return null;
              },
            ),
            ToggleDebugHud: CallbackAction<ToggleDebugHud>(
              onInvoke: (intent) {
                if (kReleaseMode || (secrets?.hidden ?? false)) return null;
                showHud.value = !showHud.value;
                return null;
              },
            ),
            ClearInk: CallbackAction<ClearInk>(
              onInvoke: (intent) => ink.clear(presentor.currentSlideIndex),
            ),
          },
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: onKey,
            child: SideWindow(
              title: title == null
                  ? "Presenter view"
                  : "$title: presenter view",
              onCloseRequested: () => showPresenter.value = false,
              onWindowChanged: fullscreen.presenterChanged,
              // The window has a focus tree of its own, so it needs its own
              // shortcuts; their intents reach the actions above through the
              // widget tree.
              window: showPresenter.value
                  ? Shortcuts(
                      shortcuts: _shortcuts,
                      child: FocusScope(
                        autofocus: true,
                        onKeyEvent: onKey,
                        child: PresenterView(
                          presentor: presentor,
                          canvasSize: designSize ?? MediaQuery.sizeOf(context),
                          title: title,
                          audience: AudienceView(
                            blank: blank.value,
                            tool: tool.value,
                            overview: showOverview.value,
                            onOtherScreen: fullscreen.onTwoScreens,
                            asking: asking,
                          ),
                          ink: ink,
                        ),
                      ),
                    )
                  : null,
              child: AlwaysFocused(
                child: Swiper(
                  enabled: !showOverview.value && tool.value == null,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      PresenterDock(
                        pinned: typed.value.isNotEmpty || publicAsking != null,
                        flash: dockFlash.value,
                        dock: ChromeSurface(
                          child: publicAsking != null
                              ? ConfirmationPrompt(
                                  key: ValueKey(publicAsking.operation),
                                  pending: publicAsking,
                                  public: true,
                                )
                              : typed.value.isEmpty
                              ? _DockControls(
                                  presentor: presentor,
                                  overview: showOverview.value,
                                  timer: showTimer.value,
                                  presenterView: showPresenter.value,
                                  tool: tool.value,
                                  ink: ink,
                                  secrets: secrets,
                                )
                              : _SlideNumberField(
                                  number: typed.value,
                                  slideCount: presentor.slides.length,
                                ),
                        ),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (showOverview.value)
                              SlideOverview(
                                slides: presentor.slides,
                                current: presentor.currentSlideIndex,
                                canvasSize:
                                    designSize ?? MediaQuery.sizeOf(context),
                                title: title,
                                onSelected: jumpTo,
                                onClosed: () => showOverview.value = false,
                              )
                            else ...[
                              ProjectorSurface(
                                showing: blank.value == null && !reviewing,
                                child: TypingGuard(child: child),
                              ),
                              IgnorePointer(
                                ignoring: tool.value == null,
                                child: DesignCanvas(
                                  designSize: designSize,
                                  letterboxColor: Colors.transparent,
                                  child: InkLayer(
                                    ink: ink,
                                    slide: presentor.currentSlideIndex,
                                    tool: tool.value,
                                  ),
                                ),
                              ),
                              if (keeper?.value.players.isNotEmpty ?? false)
                                IgnorePointer(
                                  child: DesignCanvas(
                                    designSize: designSize,
                                    letterboxColor: Colors.transparent,
                                    child: QuizCelebrations(
                                      builder: celebration,
                                    ),
                                  ),
                                ),
                              if (showHud.value && !(secrets?.hidden ?? false))
                                DebugHud(presentor: presentor),
                            ],
                            if (showTimer.value)
                              TimerOverlay(presentor: presentor),
                          ],
                        ),
                      ),
                      if (blank.value case final color?)
                        GestureDetector(
                          onTap: unblank,
                          child: ColoredBox(
                            key: const ValueKey("blank_screen"),
                            color: color,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The most digits a typed slide number can have.
const _maxDigits = 4;

/// How long the answer to a question may take.
final _confirmTime = 3.seconds;

/// The buttons of the [PresenterDock]: where the presentation is, and the
/// presenter tools with their keys.
class _DockControls extends StatelessWidget {
  const _DockControls({
    required this.presentor,
    required this.presenterView,
    required this.overview,
    required this.timer,
    required this.tool,
    required this.ink,
    required this.secrets,
  });

  final Presentor presentor;

  /// The switch of the deck's secrets, to show whether they are hidden, or
  /// `null` in a deck without secrets.
  final SecretSwitch? secrets;
  final bool overview;
  final bool timer;
  final bool presenterView;
  final PresenterTool? tool;

  /// The drawings, to offer clearing the current slide while it has one.
  final SlideInk ink;

  @override
  Widget build(BuildContext context) {
    void invoke(Intent intent) => Actions.maybeInvoke(context, intent);
    final count = presentor.slides.length;
    final slide = (presentor.currentSlideIndex + 1).clamp(1, count);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: true,
          label: "Slide $slide of $count, show all slides",
          excludeSemantics: true,
          child: InkWell(
            onTap: () => invoke(const ToggleOverview()),
            borderRadius: BorderRadius.circular(11),
            hoverColor: ChromeColors.raised,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: "$slide", style: 16.0.chrome(weight: 650)),
                    TextSpan(
                      text: " / $count",
                      style: 16.0.chrome(color: ChromeColors.muted),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const DockSeparator(),
        if (presentor.parked.value != null)
          DockButton(
            icon: Icons.keyboard_return_rounded,
            label: "Return to where the talk was left",
            keyLabel: "R",
            active: true,
            onPressed: () => invoke(const ReturnToLive()),
          ),
        DockButton(
          icon: Icons.grid_view_rounded,
          label: "All slides",
          keyLabel: "O",
          active: overview,
          onPressed: () => invoke(const ToggleOverview()),
        ),
        DockButton(
          icon: Icons.edit_rounded,
          label: "Pen",
          keyLabel: "D",
          active: tool == PresenterTool.pen,
          onPressed: () => invoke(const ToggleTool(PresenterTool.pen)),
        ),
        ListenableBuilder(
          listenable: ink,
          builder: (context, _) {
            final drawn = ink.strokesOf(presentor.currentSlideIndex).isNotEmpty;
            if (tool != PresenterTool.pen && !drawn) {
              return const SizedBox.shrink();
            }
            return DockButton(
              icon: Icons.cleaning_services_rounded,
              label: "Clear drawing",
              keyLabel: "C",
              onPressed: () => invoke(const ClearInk()),
            );
          },
        ),
        DockButton(
          icon: Icons.highlight_rounded,
          label: "Laser",
          keyLabel: "L",
          active: tool == PresenterTool.laser,
          onPressed: () => invoke(const ToggleTool(PresenterTool.laser)),
        ),
        const DockSeparator(),
        DockButton(
          icon: Icons.timer_outlined,
          label: "Timer",
          keyLabel: "T",
          active: timer,
          onPressed: () => invoke(const ToggleTimer()),
        ),
        if (canOpenWindows)
          DockButton(
            icon: Icons.co_present_rounded,
            label: "Presenter view",
            keyLabel: "P",
            active: presenterView,
            onPressed: () => invoke(const TogglePresenterView()),
          ),
        if (ThemeModeScope.maybeOf(context) case final setting?)
          DockButton(
            icon: switch (setting.value) {
              ThemeMode.light => Icons.light_mode_rounded,
              ThemeMode.dark => Icons.dark_mode_rounded,
              ThemeMode.system => Icons.brightness_auto_rounded,
            },
            label: switch (setting.value) {
              ThemeMode.light => "Light slides, switch to dark",
              ThemeMode.dark => "Dark slides, switch to system",
              ThemeMode.system => "Slides follow the system, switch to light",
            },
            keyLabel: "M",
            onPressed: () => invoke(const CycleThemeMode()),
          ),
        const LiveSoundButtons(),
        const TakeRecorderButton(),
        if (secrets case final secrets?)
          DockButton(
            key: const ValueKey("secrets"),
            icon: secrets.hidden ? Icons.lock_rounded : Icons.lock_open_rounded,
            label: secrets.hidden
                ? "Secrets hidden, reveal them"
                : "Secrets shown, hide them",
            keyLabel: "⇧H",
            active: secrets.hidden,
            onPressed: () => invoke(const ToggleSecrets()),
          ),
        DockButton(
          icon: Icons.fullscreen_rounded,
          label: "Fullscreen",
          keyLabel: "F",
          onPressed: () => invoke(const ToggleFullscreen()),
        ),
      ],
    );
  }
}

/// The slide number being typed, in place of the dock buttons.
class _SlideNumberField extends StatelessWidget {
  const _SlideNumberField({required this.number, required this.slideCount});

  final String number;
  final int slideCount;

  @override
  Widget build(BuildContext context) {
    final label = 17.0.chrome(color: ChromeColors.muted);
    return Padding(
      key: const ValueKey("slide_number"),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text("Go to slide", style: label),
          const SizedBox(width: 12),
          Container(
            constraints: const BoxConstraints(minWidth: 52),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: ChromeColors.raised,
              border: Border.all(color: ChromeColors.accentLight, width: 2),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              number,
              textAlign: TextAlign.center,
              style: 22.0.chrome(weight: 650),
            ),
          ),
          const SizedBox(width: 12),
          Text("of $slideCount", style: label),
          const SizedBox(width: 14),
          const ChromeKeyHint(keys: ["Enter"], label: "go"),
        ],
      ),
    );
  }
}

/// For shortcuts to work there must be a focused widget.
/// This widget is a hack to ensure that there is always a focused widget.
class AlwaysFocused extends HookWidget {
  /// Keeps [child] in a focused scope.
  const AlwaysFocused({required this.child, super.key}) : super();

  /// What gets the focus.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return FocusScope(autofocus: true, canRequestFocus: true, child: child);
  }
}

/// How fast a horizontal drag must end, in logical pixels per second, to count as a swipe.
const double minimalSwipeVelocity = 200;

/// Moves between stages when the presenter swipes left or right, as on a touch screen.
class Swiper extends HookWidget {
  /// Creates a swiper around [child].
  const Swiper({required this.child, this.enabled = true, super.key});

  /// Whether swipes move between stages. When `false`, [child] gets every
  /// drag, for example to scroll or draw.
  final bool enabled;

  /// What the swipes are detected over.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      // A swipe moves on wherever it starts, also where nothing is drawn,
      // such as while a page is still turning in.
      behavior: HitTestBehavior.opaque,
      onHorizontalDragEnd: enabled
          ? (details) => _swipe(context, details)
          : null,
      child: child,
    );
  }

  void _swipe(BuildContext context, DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (velocity.abs() < minimalSwipeVelocity) return;
    if (velocity > 0) {
      Actions.invoke(context, const PreviousStage());
    } else {
      Actions.invoke(context, const NextStage());
    }
  }
}
