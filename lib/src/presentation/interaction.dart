import "dart:async";
import "dart:math";

import "package:flutter/foundation.dart";
import "package:flutter/gestures.dart" show PointerDeviceKind;
import "package:flutter/services.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/core/report.dart";
import "package:presentor/src/platform/browser.dart";
import "package:presentor/src/presentation/drawing_buttons.dart";
import "package:presentor/src/presentation/linked_states.dart";
import "package:presentor/src/presentation/presentation_history.dart";
import "package:presentor/src/presentation/recording_pill.dart";
import "package:presentor/src/presentation/take_recorder.dart";
import "package:presentor/src/presentation/take_signals.dart";
import "package:presentor/src/presentation/use_tab_link.dart";

part "presentation_bar.dart";
part "presentation_commands.dart";
part "swiper.dart";

/// Handles the presenter's keyboard, clicker, swipe and tap input.
///
/// | Key | Action |
/// | --- | --- |
/// | Right, Space, Page Down | Next stage |
/// | Left, Page Up | Previous stage |
/// | Shift + Right, Shift + Page Down | First stage of the next slide, skipping the stages left |
/// | Shift + Left, Shift + Page Up | First stage of the slide before |
/// | R, after going back | Return to where the talk was left |
/// | Shift + R | Play this step again from its start |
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
/// An optional extension can consume digit keys before slide numbering.
/// Other presenter actions take priority over extension input.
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
    super.key,
  });

  /// The presentation the input drives.
  final Presentor presentor;

  /// Enters and leaves fullscreen; the window itself by default.
  final FullscreenController fullscreen;

  /// See [Presentation.designSize]. The [SlideOverview] lays its thumbnails
  /// out at this size, or at the size of this widget without one.
  final Size? designSize;

  /// The name of the deck, shown above the [SlideOverview].
  final String? title;

  /// The presentation, which the input handling wraps.
  final Widget child;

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
    final showPresenter = useState(browserTab?.isPresenter ?? false);
    useEffect(() {
      final tab = browserTab;
      if (tab == null || !tab.isPresenter) return null;
      void changed() {
        if (!showPresenter.value) tab.close();
      }

      showPresenter.addListener(changed);
      return () => showPresenter.removeListener(changed);
    }, [showPresenter]);
    final isLinked = useState(false);
    final isUnmoved = useState(browserTab?.isTouchOnly == false);
    useEffect(() {
      void moved() => isUnmoved.value = false;
      presentor.position.addListener(moved);
      return () => presentor.position.removeListener(moved);
    }, [presentor]);
    useListenable(fullscreen);
    useEffect(() {
      var previous = fullscreen.screenCount;
      void screensChanged() {
        final count = fullscreen.screenCount;
        if (fullscreen.isFullscreen && canOpenWindows) {
          if (previous > 1 && count < 2) showPresenter.value = false;
          if (previous < 2 && count > 1) showPresenter.value = true;
        }
        previous = count;
      }

      fullscreen.addListener(screensChanged);
      return () => fullscreen.removeListener(screensChanged);
    }, [fullscreen]);
    final ink = useMemoized(SlideInk.new);
    useEffect(() => ink.dispose, [ink]);
    final dockFlash = useState(0);
    final sound = LiveSoundScope.maybeOf(context);
    final secretsHidden = SecretMode.hiddenOf(context);
    final secretSwitch = SecretMode.switchOf(context);
    useEffect(() {
      void changed() =>
          sound?.secretsHidden(secretSwitch?.hidden ?? secretsHidden);
      changed();
      secretSwitch?.addListener(changed);
      return () => secretSwitch?.removeListener(changed);
    }, [sound, secretsHidden, secretSwitch]);
    final recorder = TakeRecorderScope.maybeOf(context);
    final contributions = PresentationContributions.of(context).toList();
    final sources = TakeSources.maybeOf(context);
    useEffect(
      () => recorder?.follow(
        presentor,
        sources: [
          ...TakeSignals.sourcesOf(context, presentor),
          ...?sources?.create(presentor),
        ],
      ),
      [recorder, presentor],
    );
    useEffect(() => sound?.follow(presentor), [sound, presentor]);
    final interface = PresenterInterface.of(context);
    useEffect(() {
      final conflicts = interface.conflicts;
      if (conflicts.isEmpty) return null;
      FlutterError(
        conflicts.join("\n"),
      ).reportFromPresentor("while binding the presenter actions");
      return null;
    }, [interface]);
    final linkedActions = useMemoized(
      () => LinkedActions<String>("actions", (_) {}),
    );
    final linkedAdvance = useMemoized(
      () => LinkedActions<bool>("advance", (_) {}),
    );
    final pending = useState<PendingConfirmation?>(null);
    final questionOf = useRef<PendingConfirmation? Function(String)>(
      (_) => null,
    );
    final themeSetting = ThemeModeScope.maybeOf(context, listen: false);
    useTabLink(
      title: title ?? "",
      keys: [presentor, sound, secretSwitch, themeSetting],
      onPeer: (there) {
        isLinked.value = there;
        linkedActions.hasSlides = there && (browserTab?.isPresenter ?? false);
        linkedAdvance.hasSlides = linkedActions.hasSlides;
        if (browserTab?.isPresenter ?? false) return;
        showPresenter.value = there;
      },
      states: () => [
        LinkedMoves(presentor),
        LinkedClock(presentor.talkClock),
        LinkedInk(ink, slides: presentor.slides.length),
        LinkedSignals(
          presentor,
          TakeSignals.savedOf(context),
          isPresenter: browserTab?.isPresenter ?? false,
        ),
        linkedActions,
        linkedAdvance,
        LinkedValue.toggle("presenter", showPresenter),
        LinkedValue.toggle("timer", showTimer),
        LinkedValue.toggle("overview", showOverview),
        LinkedValue.option("tool", tool, PresenterTool.values),
        LinkedValue(
          "asking",
          pending,
          toJson: (asked) => asked?.operation,
          fromJson: (json) =>
              json == null ? null : questionOf.value(json as String),
        ),
        LinkedValue(
          "blank",
          blank,
          toJson: (color) => color?.toARGB32(),
          fromJson: (json) => json == null ? null : Color(json as int),
        ),
        if (secretSwitch != null) LinkedValue.toggle("secrets", secretSwitch),
        if (themeSetting != null)
          LinkedValue(
            "theme",
            themeSetting,
            toJson: (mode) => mode.name,
            fromJson: (json) => ThemeMode.values.byName(json! as String),
          ),
        if (sound != null)
          LinkedValue(
            "sound",
            sound.setting,
            toJson: (choice) => "$choice",
            fromJson: (json) =>
                LiveSoundChoice.parse(json! as String) ??
                const LiveSoundChoice(),
          ),
        for (final contribution in contributions) ...contribution.linked,
      ],
    );
    final reviewing = useValueListenable(presentor.parked) != null;
    final history = useMemoized(PresentationHistory.new);
    useEffect(() => history.dispose, [history]);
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

    void doAction(String id) {
      if (!context.mounted) return;
      final action = PresenterInterface.of(context).actionOf(id);
      if (action == null || !action.isLocal && linkedActions.ask(id)) return;
      if (!action.isAvailable(presentor)) return;
      action.onInvoke(presentor);
    }

    linkedActions.invoke = doAction;

    /// What to ask before doing [operation], the same in both tabs of a
    /// talk, or null when it asks nothing.
    questionOf.value = (operation) {
      if (operation == _revealSecrets) {
        if (secrets == null) return null;
        return PendingConfirmation(
          operation: operation,
          question: "Reveal every secret?",
          publicQuestion: "Reveal every secret?",
          keys: const ["Shift", "H"],
          again: "again to reveal",
          presentor: presentor,
          onConfirmed: () {
            secrets.reveal();
            dockFlash.value++;
          },
        );
      }
      final interface = PresenterInterface.of(context);
      final action = interface.actions
          .where((action) => _operationOf(action.id) == operation)
          .firstOrNull;
      final question = action?.confirmation;
      if (action == null || question == null) return null;
      return PendingConfirmation(
        operation: operation,
        question: question,
        publicQuestion: action.publicConfirmation ?? "Are you sure?",
        keys: interface.shortcutsOf(action).firstOrNull?.keyLabels ?? [],
        again: "again to confirm",
        presentor: presentor,
        position: presentor.position.value,
        onConfirmed: () => doAction(action.id),
      );
    };

    /// Asks before doing [operation], or takes it as answered when it is
    /// asked already.
    void confirm(String operation) {
      final asked = pending.value;
      if (asked != null &&
          asked.operation == operation &&
          identical(asked.presentor, presentor)) {
        return accept(asked);
      }
      pending.value = questionOf.value(operation);
    }

    void invokeAction(String id) {
      final action = interface.actionOf(id);
      if (action == null || !action.isAvailable(presentor)) return;
      if (action.confirmation == null) return doAction(id);
      confirm(_operationOf(id));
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

    bool unblank() {
      if (blank.value == null) return false;
      blank.value = null;
      return true;
    }

    void advance(bool skipSlide) {
      if (unblank() || linkedAdvance.ask(skipSlide)) return;
      for (final item in contributions) {
        if (item.canAdvance?.call(skipSlide: skipSlide) == false) return;
      }
      if (skipSlide) return presentor.skipToNextSlide();
      presentor.nextStage();
    }

    linkedAdvance.invoke = advance;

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
          jumpTo(max(1, int.parse(number)) - 1);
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
          (!showOverview.value &&
              contributions.any((item) => item.onKey?.call(event) ?? false)) ||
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
              onInvoke: (intent) => advance(false),
            ),
            SkipToNextSlide: CallbackAction<SkipToNextSlide>(
              onInvoke: (intent) => advance(true),
            ),
            SkipToPreviousSlide: CallbackAction<SkipToPreviousSlide>(
              onInvoke: (intent) {
                if (!unblank()) presentor.skipToPreviousSlide();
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
                confirm(_revealSecrets);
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
              onInvoke: (intent) => ink.clearShown(
                presentor.currentSlideIndex,
                slides: presentor.slides.length,
              ),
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
              openElsewhere: isLinked,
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
                            fullscreen: fullscreen.isFullscreen,
                            asking: asking,
                          ),
                          ink: ink,
                        ),
                      ),
                    )
                  : null,
              child: AlwaysFocused(
                presentor: presentor,
                child: Swiper(
                  enabled: !showOverview.value && tool.value == null,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      PresenterDock(
                        showInitially: browserTab?.isTouchOnly ?? false,
                        pinned:
                            typed.value.isNotEmpty ||
                            publicAsking != null ||
                            isUnmoved.value,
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
                                  fullscreen: fullscreen.isFullscreen,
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
                              for (final item in contributions)
                                if (item.overlay case final overlay?)
                                  IgnorePointer(
                                    child: DesignCanvas(
                                      designSize: designSize,
                                      letterboxColor: Colors.transparent,
                                      child: overlay,
                                    ),
                                  ),
                              if (showHud.value && !(secrets?.hidden ?? false))
                                DebugHud(presentor: presentor),
                            ],
                            if (showTimer.value && !showOverview.value)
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
                      if (!showPresenter.value) const RecordingBadge(),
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

const _revealSecrets = "reveal_secrets";

/// What asking before the presenter action [id] is called
/// ([PendingConfirmation.operation]).
String _operationOf(String id) => "presenter_action:$id";
