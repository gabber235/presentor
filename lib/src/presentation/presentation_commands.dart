part of "interaction.dart";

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

const _shortcuts = <SingleActivator, Intent>{
  SingleActivator(LogicalKeyboardKey.arrowLeft): PreviousStage(),
  SingleActivator(LogicalKeyboardKey.pageUp): PreviousStage(),
  SingleActivator(LogicalKeyboardKey.arrowRight): NextStage(),
  SingleActivator(LogicalKeyboardKey.space): NextStage(),
  SingleActivator(LogicalKeyboardKey.pageDown): NextStage(),
  SingleActivator(LogicalKeyboardKey.arrowRight, shift: true):
      SkipToNextSlide(),
  SingleActivator(LogicalKeyboardKey.pageDown, shift: true): SkipToNextSlide(),
  SingleActivator(LogicalKeyboardKey.arrowLeft, shift: true):
      SkipToPreviousSlide(),
  SingleActivator(LogicalKeyboardKey.pageUp, shift: true):
      SkipToPreviousSlide(),
  SingleActivator(LogicalKeyboardKey.keyH, shift: true, includeRepeats: false):
      ToggleSecrets(),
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
  SingleActivator(LogicalKeyboardKey.keyR, shift: true, includeRepeats: false):
      RestartStage(),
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
