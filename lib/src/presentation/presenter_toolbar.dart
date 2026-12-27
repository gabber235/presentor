part of "presenter_view.dart";

/// Shows [popover] in a chrome panel next to what [builder] builds, below
/// it and aligned to its right edge, or centered [above] it. The builder
/// gets a callback that opens or closes it; a tap anywhere else closes it.
class _Popover extends HookWidget {
  const _Popover({
    required this.popover,
    required this.builder,
    this.above = false,
  });

  final Widget Function(VoidCallback close) popover;
  final Widget Function(VoidCallback toggle) builder;
  final bool above;

  @override
  Widget build(BuildContext context) {
    final controller = useMemoized(OverlayPortalController.new);
    final link = useMemoized(LayerLink.new);
    final group = useMemoized(Object.new);
    void toggle() =>
        controller.isShowing ? controller.hide() : controller.show();

    return OverlayPortal(
      controller: controller,
      overlayChildBuilder: (context) => Align(
        alignment: Alignment.topLeft,
        child: CompositedTransformFollower(
          link: link,
          targetAnchor: above ? Alignment.topCenter : Alignment.bottomRight,
          followerAnchor: above ? Alignment.bottomCenter : Alignment.topRight,
          offset: Offset(0, above ? -10 : 10),
          child: TapRegion(
            groupId: group,
            onTapOutside: (_) => controller.hide(),
            child: Material(
              // Solid, unlike the floating chrome, so the notes under it do
              // not show through.
              color: ChromeColors.navy,
              borderRadius: BorderRadius.circular(16),
              child: ChromeSurface(child: popover(controller.hide)),
            ),
          ),
        ),
      ),
      child: TapRegion(
        groupId: group,
        child: CompositedTransformTarget(link: link, child: builder(toggle)),
      ),
    );
  }
}

/// The presenter's buttons: moving on and back, the pen and the laser,
/// blanking the screen and the slides window's fullscreen. Each sends the
/// intent of its key.
class PresenterToolbar extends StatelessWidget {
  /// Creates the buttons.
  const PresenterToolbar({super.key});

  @override
  Widget build(BuildContext context) {
    final PresenterScene(:audience, :ink, :slide) = PresenterScene.of(context);
    void invoke(Intent intent) => Actions.maybeInvoke(context, intent);
    final pen = audience.tool == PresenterTool.pen;

    return ChromeSurface(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          DockButton(
            icon: Icons.arrow_back_rounded,
            label: "Previous step",
            keyLabel: "←",
            onPressed: () => invoke(const PreviousStage()),
          ),
          DockButton(
            icon: Icons.arrow_forward_rounded,
            label: "Next step",
            keyLabel: "→",
            onPressed: () => invoke(const NextStage()),
          ),
          DockButton(
            icon: Icons.replay_rounded,
            label: "Play this step again",
            keyLabel: "⇧R",
            onPressed: () => invoke(const RestartStage()),
          ),
          const DockSeparator(),
          DockButton(
            icon: Icons.edit_rounded,
            label: "Pen",
            keyLabel: "D",
            active: pen,
            onPressed: () => invoke(const ToggleTool(PresenterTool.pen)),
          ),
          if (ink != null)
            ListenableBuilder(
              listenable: ink,
              builder: (context, _) {
                if (!pen && ink.strokesOf(slide).isEmpty) {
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
            active: audience.tool == PresenterTool.laser,
            onPressed: () => invoke(const ToggleTool(PresenterTool.laser)),
          ),
          const LiveSoundButtons(),
          const TakeRecorderButton(),
          const DockSeparator(),
          ScreenButton(blank: audience.blank),
          const DockSeparator(),
          if (audience.onOtherScreen)
            DockButton(
              icon: Icons.swap_horiz_rounded,
              label: "Swap screens",
              keyLabel: "X",
              onPressed: () => invoke(const SwapScreens()),
            ),
          DockButton(
            icon: Icons.fullscreen_rounded,
            label: "Slides fullscreen",
            keyLabel: "F",
            active: audience.fullscreen,
            onPressed: () => invoke(const ToggleFullscreen()),
          ),
        ],
      ),
    );
  }
}

/// One dock button for a black or white screen: it offers both in a
/// popover above it, and while the screen is blank, shows the slides again.
class ScreenButton extends StatelessWidget {
  /// Offers blanking or restores the slides when already blank.
  const ScreenButton({this.blank, super.key});

  /// The colour covering the slides.
  final Color? blank;

  @override
  Widget build(BuildContext context) {
    void invoke(Intent intent) => Actions.maybeInvoke(context, intent);
    if (blank != null) {
      return DockButton(
        icon: blank == Colors.white
            ? Icons.rectangle_rounded
            : Icons.rectangle_outlined,
        label: "Show the slides",
        keyLabel: blank == Colors.white ? "W" : "B",
        onPressed: () => invoke(const ShowSlides()),
      );
    }
    return _Popover(
      above: true,
      popover: (close) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (color, name, key) in [
            (Colors.black, "Black", "B"),
            (Colors.white, "White", "W"),
          ]) ...[
            if (color == Colors.white) const SizedBox(width: 8),
            _Swatch(
              color: color,
              label: "$name screen",
              text: "$name  $key",
              onPressed: () {
                close();
                invoke(BlankScreen(color));
              },
            ),
          ],
        ],
      ),
      builder: (toggle) => DockButton(
        icon: Icons.rectangle_outlined,
        label: "Black or white screen",
        keyLabel: "B W",
        onPressed: toggle,
      ),
    );
  }
}

/// A screen color to pick, drawn as a small screen of that color.
class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.color,
    required this.label,
    required this.text,
    required this.onPressed,
  });

  final Color color;
  final String label;
  final String text;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onPressed,
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            width: 96,
            height: 60,
            alignment: Alignment.bottomCenter,
            padding: const EdgeInsets.only(bottom: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: ChromeColors.line),
            ),
            child: Text(
              text,
              style: 12.0.chrome(
                weight: 600,
                color: color == Colors.white ? _shown : ChromeColors.muted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
