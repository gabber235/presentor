part of "interaction.dart";

/// The buttons of the [PresenterDock]: where the presentation is, and the
/// presenter tools with their keys.
class _DockControls extends StatelessWidget {
  const _DockControls({
    required this.presentor,
    required this.presenterView,
    required this.fullscreen,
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
  final bool fullscreen;
  final PresenterTool? tool;

  /// The drawings, to offer clearing the current slide while it has one.
  final SlideInk ink;

  @override
  Widget build(BuildContext context) {
    void invoke(Intent intent) => Actions.maybeInvoke(context, intent);
    final count = presentor.slides.length;
    final slide = (presentor.currentSlideIndex + 1).clamp(1, count);
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _StepButton.back(presentor),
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
        _StepButton.next(presentor),
        const DockSeparator(),
        if (presentor.parked.value != null)
          DockButton(
            icon: Icons.keyboard_return_rounded,
            label: "Return to where the talk was left",
            keyLabel: "R",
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
        const ScreenButton(),
        if (!presenterView)
          for (final contribution in PresentationContributions.of(context))
            ?contribution.dock,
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
        if (canFullscreen)
          DockButton(
            icon: Icons.fullscreen_rounded,
            label: "Fullscreen",
            keyLabel: "F",
            active: fullscreen,
            onPressed: () => invoke(const ToggleFullscreen()),
          ),
      ],
    );
  }
}

/// Goes a stage back or on, for whoever has no keys at hand, such as on a
/// phone, on a touch board or in a talk opened from a link.
class _StepButton extends StatelessWidget {
  const _StepButton.back(this.presentor) : isNext = false;

  const _StepButton.next(this.presentor) : isNext = true;

  final Presentor presentor;
  final bool isNext;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: presentor.position,
    builder: (context, position, _) => DockButton(
      icon: isNext ? Icons.arrow_forward_rounded : Icons.arrow_back_rounded,
      label: isNext ? "Next" : "Back",
      keyLabel: isNext ? "→" : "←",
      onPressed: !isNext && position == PresentationPosition.start
          ? null
          : () => Actions.maybeInvoke(
              context,
              isNext ? const NextStage() : const PreviousStage(),
            ),
    ),
  );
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
