import "dart:async";
import "dart:math";

import "package:clock/clock.dart";
import "package:flutter/foundation.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/presentation/drawing_buttons.dart";
import "package:presentor/src/presentation/recording_pill.dart";

part "presenter_clock.dart";
part "presenter_notes.dart";
part "presenter_pictures.dart";
part "presenter_slide_strip.dart";
part "presenter_toolbar.dart";

/// What the audience sees besides the slide, as the presenter view reports
/// it: a [blank] screen of that color, the [overview] of all slides, or the
/// slide with a presenter [tool] picked.
@immutable
class AudienceView {
  /// Describes what the audience sees.
  const AudienceView({
    this.blank,
    this.tool,
    this.overview = false,
    this.onOtherScreen = false,
    this.fullscreen = false,
    this.asking,
  });

  /// What the presentation asks the presenter before it does it, such as
  /// whether to reveal every secret, or `null` when it asks nothing.
  final PendingConfirmation? asking;

  /// The color of the blank screen the audience sees, or `null` when no blank screen is up.
  final Color? blank;

  /// The presenter tool picked, if any.
  final PresenterTool? tool;

  /// Whether the audience sees the slide overview.
  final bool overview;

  /// Whether the slides are fullscreen on another screen than the presenter
  /// view, so the two can swap screens.
  final bool onOtherScreen;

  /// Whether the slides fill their screen.
  final bool fullscreen;

  /// Whether the audience sees the slide as it is presented.
  bool get isLive => blank == null && !overview && tool == null;

  /// What the audience sees, in words for the presenter, such as "Audience sees a black screen".
  String get label => switch (this) {
    AudienceView(blank: Colors.black) => "Audience sees a black screen",
    AudienceView(blank: Colors.white) => "Audience sees a white screen",
    AudienceView(blank: _?) => "Audience sees a blank screen",
    AudienceView(overview: true) => "Audience sees all slides",
    AudienceView(tool: PresenterTool.pen) => "Pen is on",
    AudienceView(tool: PresenterTool.laser) => "Laser is on",
    _ => "Audience sees the slide",
  };

  Color get _dot => switch (this) {
    AudienceView(blank: final color?) => color,
    AudienceView(overview: true) => ChromeColors.accentLight,
    AudienceView(tool: _?) => ChromeColors.ink,
    _ => _live,
  };
}

/// The color of what is live or done in the presenter view: the audience
/// seeing the slide, and a step that has played.
const _live = Color(0xFF3FBF7F);

/// The color of the slides already shown in the progress bar.
const _shown = Color(0xFF5B6B86);

/// What the presenter sees while the audience sees the slides: the
/// [PresenterInterface.layout] of the deck, or the [DefaultPresenterLayout].
///
/// The buttons send the presentation's intents, such as [NextStage],
/// [BlankScreen] and [GoToSlide], to the [Actions] around this view, so they
/// work exactly like their keys. The question the presentation asks before
/// something that cannot be undone ([AudienceView.asking]) shows over the
/// layout, whatever the layout is, and a text field in the layout keeps its
/// keys to itself ([TypingGuard]). It needs the theme of the slides around
/// it, as a [Presentation] has.
class PresenterView extends HookWidget {
  /// Creates the presenter view of [presentor].
  const PresenterView({
    required this.presentor,
    required this.canvasSize,
    this.title,
    this.audience = const AudienceView(),
    this.ink,
    super.key,
  });

  /// The presentation shown.
  final Presentor presentor;

  /// The size slides are laid out at before they are scaled down.
  final Size canvasSize;

  /// The name of the deck, shown in slide footers.
  final String? title;

  /// What the audience sees, for the label over the live picture.
  final AudienceView audience;

  /// The drawings and laser dot of the slides. The live picture shows them
  /// and, while [audience] has a tool, draws or points into them. Without
  /// it the live picture shows only the slides.
  final SlideInk? ink;

  @override
  Widget build(BuildContext context) {
    final position = useValueListenable(presentor.position);
    useEffect(presentor.keepAwake, [presentor]);
    final layout = PresenterInterface.of(context).layout;
    final slides = presentor.slides;
    final slide = presentor.shownSlideIndex;
    final steps = presentor.playthrough.steps(slide);
    final stage = presentor.hasEnded
        ? steps.length - 1
        : min(position.stage, steps.length - 1);

    return PresenterScene(
      presentor: presentor,
      slide: slide,
      stage: stage,
      steps: steps,
      next: stage + 1 < steps.length
          ? PresentationPosition(slide, stage + 1)
          : slide + 1 < slides.length
          ? PresentationPosition(slide + 1)
          : null,
      canvasSize: canvasSize,
      title: title,
      audience: audience,
      ink: ink,
      child: Material(
        color: ChromeColors.navy,
        child: DefaultTextStyle(
          style: 16.0.chrome(),
          child: Stack(
            fit: StackFit.expand,
            children: [
              TypingGuard(
                child: layout == null
                    ? const DefaultPresenterLayout()
                    : Builder(builder: layout),
              ),
              if (audience.asking case final asking?)
                Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 96),
                    child: ChromeSurface(
                      child: ConfirmationPrompt(
                        key: ValueKey(asking.operation),
                        pending: asking,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The presenter view as Presentor lays it out.
///
/// Its heart is the script: the speaker notes of every step of the slide
/// ([AnimationRef.say]), the current step large. Beside it are the slide as
/// the audience sees it, live, and the next step, a bar that fills while the step animates, and
/// buttons to move on, blank the screen and draw. Above are where the
/// presentation is, what the audience sees, the time of day and the
/// presentation clock; below, every slide to jump to. The deck's
/// [PresenterInterface.panels] stand right of the notes and its
/// [PresenterInterface.actions] above the slides.
class DefaultPresenterLayout extends StatelessWidget {
  /// Creates the layout, inside a [PresenterView].
  const DefaultPresenterLayout({super.key});

  @override
  Widget build(BuildContext context) {
    final PresenterInterface(:actions, :panels) = PresenterInterface.of(
      context,
    );
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PresenterTopBar(),
          const SizedBox(height: 16),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) => Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width:
                        (constraints.maxWidth * (panels.isEmpty ? 0.4 : 0.34))
                            .clamp(320, 600),
                    child: const PresenterNowAndNext(),
                  ),
                  const SizedBox(width: 16),
                  const Expanded(child: PresenterNotes()),
                  if (panels.isNotEmpty) ...[
                    const SizedBox(width: 16),
                    SizedBox(
                      width: (constraints.maxWidth * 0.24).clamp(220, 380),
                      child: const PresenterPanels(),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (actions.isNotEmpty) ...[
            const PresenterActions(),
            const SizedBox(height: 16),
          ],
          const Row(
            children: [
              Expanded(child: PresenterSlideStrip()),
              SizedBox(width: 16),
              PresenterToolbar(),
            ],
          ),
        ],
      ),
    );
  }
}

/// A button for every one of the deck's [PresenterInterface.actions].
class PresenterActions extends StatelessWidget {
  /// Creates the buttons.
  const PresenterActions({super.key});

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final action in PresenterInterface.of(context).actions)
        PresenterActionButton(action, key: ValueKey(("action", action.id))),
    ],
  );
}

/// The deck's [PresenterInterface.panels] below each other, scrolling when
/// they do not fit. Give it a bounded height.
class PresenterPanels extends StatelessWidget {
  /// Creates the panels.
  const PresenterPanels({super.key});

  @override
  Widget build(BuildContext context) {
    final panels = PresenterInterface.of(context).panels;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, panel) in panels.indexed)
            Container(
              margin: EdgeInsets.only(top: index == 0 ? 0 : 16),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: ChromeColors.raised,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    panel.title,
                    style: 15.0.chrome(color: ChromeColors.muted, weight: 400),
                  ),
                  const SizedBox(height: 10),
                  Builder(builder: panel.builder),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Where the presentation is, whether its secrets are hidden, who answered
/// the question of the slide right, and the [PresenterClock].
class PresenterTopBar extends StatelessWidget {
  /// Creates the bar.
  const PresenterTopBar({super.key});

  @override
  Widget build(BuildContext context) {
    final PresenterScene(:presentor, :slide) = PresenterScene.of(context);
    final slideCount = presentor.slides.length;
    return Container(
      height: 64,
      padding: const EdgeInsets.fromLTRB(20, 0, 8, 0),
      decoration: BoxDecoration(
        color: ChromeColors.raised,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Semantics(
            label: "Slide ${slide + 1} of $slideCount",
            excludeSemantics: true,
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: "${slide + 1}",
                    style: 20.0.chrome(weight: 600),
                  ),
                  TextSpan(
                    text: " / $slideCount",
                    style: 20.0.chrome(color: ChromeColors.muted, weight: 400),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: _Progress(slide: slide, slideCount: slideCount),
          ),
          const SizedBox(width: 20),
          const _ReviewPill(),
          const _SecretsPill(),
          for (final item in PresentationContributions.of(context))
            ?item.presenterHeader,
          const Padding(
            padding: EdgeInsets.only(right: 10),
            child: RecordingPill(),
          ),
          const PresenterClock(),
        ],
      ),
    );
  }
}

/// Where the talk was left while something earlier is reviewed; a click
/// returns there, as R does. Going to another slide gives that place up.
class _ReviewPill extends StatelessWidget {
  const _ReviewPill();

  @override
  Widget build(BuildContext context) {
    final presentor = PresenterScene.of(context).presentor;
    return ValueListenableBuilder(
      valueListenable: presentor.parked,
      builder: (context, live, _) {
        if (live == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Semantics(
            button: true,
            child: Material(
              color: ChromeColors.accent,
              shape: const StadiumBorder(),
              child: InkWell(
                key: const ValueKey("return_to_live"),
                onTap: () => Actions.maybeInvoke(context, const ReturnToLive()),
                customBorder: const StadiumBorder(),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        "Reviewing. Return to slide ${live.slide + 1}, "
                        "step ${live.stage + 1}",
                        style: 15.0.chrome(weight: 600),
                      ),
                      const SizedBox(width: 10),
                      const ExcludeSemantics(child: ChromeKeyCap("R")),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// A lock while the secrets of the deck are hidden ([SecretMode]); a click
/// asks to reveal them, as Shift + H does. Nothing in a deck without
/// secrets or while they show.
class _SecretsPill extends StatelessWidget {
  const _SecretsPill();

  @override
  Widget build(BuildContext context) {
    final secrets = SecretMode.switchOf(context);
    if (secrets == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: secrets,
      builder: (context, _) {
        if (!secrets.hidden) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Tooltip(
            message: "Secrets hidden: Shift + H twice reveals them",
            textStyle: 13.0.chrome(),
            decoration: BoxDecoration(
              color: ChromeColors.raised,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Material(
              color: ChromeColors.navy,
              shape: const StadiumBorder(),
              child: InkWell(
                key: const ValueKey("secrets_hidden"),
                onTap: () =>
                    Actions.maybeInvoke(context, const ToggleSecrets()),
                customBorder: const StadiumBorder(),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.lock_rounded,
                        size: 18,
                        color: ChromeColors.text,
                      ),
                      const SizedBox(width: 8),
                      Text("Hidden", style: 15.0.chrome(weight: 600)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// One segment per slide: the shown ones lit, the current one wider.
class _Progress extends StatelessWidget {
  const _Progress({required this.slide, required this.slideCount});

  final int slide;
  final int slideCount;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: "Slide ${slide + 1} of $slideCount",
      excludeSemantics: true,
      child: Row(
        children: [
          for (var index = 0; index < slideCount; index++) ...[
            if (index > 0) const SizedBox(width: 4),
            Expanded(
              flex: index == slide ? 16 : 10,
              child: AnimatedContainer(
                duration: 250.ms,
                height: 8,
                decoration: BoxDecoration(
                  color: index == slide
                      ? ChromeColors.accent
                      : index < slide
                      ? _shown
                      : ChromeColors.line,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
