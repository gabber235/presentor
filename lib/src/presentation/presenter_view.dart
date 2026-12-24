import "dart:async";
import "dart:math";

import "package:clock/clock.dart";
import "package:flutter/foundation.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/presentation/take_recorder.dart";

export "presentation_history.dart"
    hide PresentationHistoryScope, ProjectorSurface;
export "presenter_interface.dart";
export "typing_guard.dart";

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
    final slide = min(position.slide, slides.length - 1);
    final steps = presentor.playthrough.steps(slide);
    final stage = min(position.stage, steps.length - 1);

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
          if (slide < slideCount) _Answers(slideId: presentor.slides[slide].id),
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

/// Who is marked as right on a slide that takes answers: every player with
/// their digit key, lit when marked. A click marks or unmarks them, as
/// their digit does. Nothing on a slide that asks nothing.
class _Answers extends ConsumerWidget {
  const _Answers({required this.slideId});

  final String slideId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scores = Scores.of(context);
    final question = scores.questionOf(slideId);
    if (question == null || question.accepting?.call(ref.watch) == false) {
      return const SizedBox.shrink();
    }
    final marked = scores.markedOn(slideId);
    return Padding(
      padding: const EdgeInsets.only(right: 20),
      child: Semantics(
        container: true,
        label: marked.isEmpty
            ? "Nobody marked right"
            : "Marked right: ${marked.map((player) => player.name).join(", ")}",
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (index, player) in scores.players.indexed)
              _AnswerButton(
                player: player,
                digit: index < 9 ? index + 1 : null,
                marked: scores.isMarked(slideId, player),
              ),
          ],
        ),
      ),
    );
  }
}

class _AnswerButton extends StatelessWidget {
  const _AnswerButton({
    required this.player,
    required this.digit,
    required this.marked,
  });

  final Player player;
  final int? digit;
  final bool marked;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: digit == null ? player.name : "${player.name}: press $digit",
      textStyle: 13.0.chrome(),
      decoration: BoxDecoration(
        color: ChromeColors.raised,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: ValueKey(("answer", player.id)),
          onTap: () => Actions.maybeInvoke(context, ToggleAnswer(player)),
          customBorder: const CircleBorder(),
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: AnimatedOpacity(
              duration: 150.ms,
              opacity: marked ? 1 : 0.35,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  PlayerFace(player: player, size: 40),
                  Positioned(
                    right: -4,
                    bottom: -4,
                    child: !marked && digit == null
                        ? const SizedBox.shrink()
                        : Container(
                            width: 20,
                            height: 20,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: marked ? _live : ChromeColors.navy,
                              shape: BoxShape.circle,
                            ),
                            child: marked
                                ? const Icon(Icons.check_rounded, size: 14)
                                : Text(
                                    "$digit",
                                    style: 12.0.chrome(weight: 700),
                                  ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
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

/// How far the talk is off its plan as a short signed time, such as
/// `-0:20` when behind and `+0:15` when ahead, with its color and what it
/// means in words; `null` when on time or without a plan.
({String short, String words, Color color})? _paceOf(Duration? off) {
  if (off == null) return null;
  final seconds = Duration(seconds: off.inSeconds);
  if (seconds == Duration.zero) return null;
  final time = seconds.abs().clockLabel;
  return seconds.isNegative
      ? (short: "+$time", words: "$time ahead", color: ChromeColors.accentLight)
      : (short: "\u2212$time", words: "$time behind", color: ChromeColors.ink);
}

/// The talk clock in a pill: how far the talk is off its plan, the time,
/// and a button to pause or resume it, with a pulsing dot while rehearsing.
/// Pressing the pill opens a menu with the plan, the time of day and the
/// rehearsals.
class PresenterClock extends HookWidget {
  /// Creates the clock.
  const PresenterClock({super.key});

  @override
  Widget build(BuildContext context) {
    final presentor = PresenterScene.of(context).presentor;
    final timing = Presentation.maybeTalkTimingOf(context);
    final clock = presentor.talkClock;
    useListenable(clock);
    useListenable(timing);
    final pace = useState(_paceOf(timing?.offPlan));
    useTicker((_) {
      final next = _paceOf(timing?.offPlan);
      if (next?.short != pace.value?.short) pace.value = next;
    });
    final current = pace.value;
    final running = clock.state == TalkClockState.running;

    return _Popover(
      popover: (close) =>
          _ClockMenu(presentor: presentor, timing: timing, close: close),
      builder: (toggle) => Material(
        color: ChromeColors.navy,
        shape: const StadiumBorder(),
        child: InkWell(
          onTap: toggle,
          customBorder: const StadiumBorder(),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 6, 6, 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (timing?.isRehearsing ?? false) ...[
                  const _RecordingDot(),
                  const SizedBox(width: 12),
                ],
                if (current != null) ...[
                  Semantics(
                    label: current.words,
                    excludeSemantics: true,
                    child: Text(
                      current.short,
                      style: 16.0.chrome(color: current.color, weight: 600),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                PresentationClock(presentor: presentor, size: 30),
                const SizedBox(width: 10),
                if (clock.state == TalkClockState.waiting)
                  const SizedBox(width: 8)
                else
                  _RoundButton(
                    icon: running
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    tooltip: running ? "Pause the clock" : "Resume the clock",
                    onPressed: running ? clock.pause : clock.resume,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A round icon button on the chrome.
class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      textStyle: 13.0.chrome(),
      decoration: BoxDecoration(
        color: ChromeColors.raised,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Material(
        color: ChromeColors.raised,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: SizedBox.square(
            dimension: 38,
            child: Icon(icon, size: 22, color: ChromeColors.text),
          ),
        ),
      ),
    );
  }
}

/// A red dot that slowly pulses, off under reduced motion: a rehearsal is
/// being recorded.
class _RecordingDot extends HookWidget {
  const _RecordingDot();

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final controller = useAnimationController(duration: 1600.ms);
    useEffect(() {
      if (still) {
        controller.value = 0;
      } else {
        unawaited(controller.repeat(reverse: true));
      }
      return null;
    }, [still]);
    final opacity = useAnimation(
      controller.drive(Tween(begin: 1.0, end: 0.35)),
    );
    return Semantics(
      label: "Rehearsing",
      child: Opacity(
        opacity: opacity,
        child: Container(
          width: 10,
          height: 10,
          decoration: const BoxDecoration(
            color: ChromeColors.ink,
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}

/// The talk in numbers, the time of day, and the actions on the clock and
/// rehearsals.
class _ClockMenu extends HookWidget {
  const _ClockMenu({
    required this.presentor,
    required this.timing,
    required this.close,
  });

  final Presentor presentor;
  final TalkTiming? timing;
  final VoidCallback close;

  @override
  Widget build(BuildContext context) {
    final timing = this.timing;
    final clock = presentor.talkClock;
    useListenable(clock);
    useListenable(timing);
    final seconds = useState(clock.elapsed.inSeconds);
    useTicker((_) => seconds.value = clock.elapsed.inSeconds);
    final waiting = clock.state == TalkClockState.waiting;
    final running = clock.state == TalkClockState.running;
    final total = timing?.plan.total;
    final elapsed = Duration(seconds: seconds.value).clockLabel;
    final pace = timing?.offPlan;
    final paceLabel = _paceOf(pace);

    void then(VoidCallback action) {
      close();
      action();
    }

    return SizedBox(
      width: 300,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _MenuRow(
            label: "Talk",
            value: Text(
              waiting
                  ? "Starts at the next step"
                  : total == null
                  ? elapsed
                  : "$elapsed of ${total.clockLabel}",
              style: 15.0.chrome(weight: 600),
            ),
          ),
          if (pace != null)
            _MenuRow(
              label: "Pace",
              value: Text(
                paceLabel?.words ?? "On time",
                style: 15.0.chrome(
                  weight: 600,
                  color: paceLabel?.color ?? _live,
                ),
              ),
            ),
          const _MenuRow(label: "Time now", value: _TimeOfDay()),
          Container(
            height: 1,
            margin: const EdgeInsets.symmetric(vertical: 8),
            color: ChromeColors.line,
          ),
          if (!waiting) ...[
            _MenuAction(
              icon: running ? Icons.pause_rounded : Icons.play_arrow_rounded,
              label: running ? "Pause clock" : "Resume clock",
              onPressed: () => then(running ? clock.pause : clock.resume),
            ),
            _MenuAction(
              icon: Icons.restart_alt_rounded,
              label: "Restart clock",
              onPressed: () => then(clock.restart),
            ),
          ],
          if (timing != null && timing.canRehearse && timing.isRehearsing)
            _MenuAction(
              icon: Icons.stop_rounded,
              iconColor: ChromeColors.ink,
              label: "Stop rehearsal",
              onPressed: () => then(() => unawaited(timing.stopRehearsal())),
            )
          else if (timing != null && timing.canRehearse)
            _MenuAction(
              icon: Icons.fiber_manual_record_rounded,
              iconColor: ChromeColors.ink,
              label: "Start rehearsal",
              onPressed: () => then(timing.startRehearsal),
            ),
          if (timing != null && timing.isRehearsing && waiting)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
              child: Text(
                "Recording starts at the next step.",
                style: 13.0.chrome(color: ChromeColors.muted, weight: 400),
              ),
            ),
        ],
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.label, required this.value});

  final String label;
  final Widget value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      child: Row(
        children: [
          Text(
            label,
            style: 15.0.chrome(color: ChromeColors.muted, weight: 400),
          ),
          const Spacer(),
          value,
        ],
      ),
    );
  }
}

class _MenuAction extends StatelessWidget {
  const _MenuAction({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.iconColor = ChromeColors.text,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(8),
      hoverColor: ChromeColors.raised,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: Row(
          children: [
            Icon(icon, size: 20, color: iconColor),
            const SizedBox(width: 12),
            Text(label, style: 15.0.chrome()),
          ],
        ),
      ),
    );
  }
}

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

/// The time on the current step, against its [planned] time when it has
/// one, turning red once past it, and the time [usually] spent on it in
/// earlier rehearsals.
class _StepClock extends HookWidget {
  const _StepClock({
    required this.clock,
    required this.planned,
    required this.usually,
  });

  final TalkClock clock;
  final Duration? planned;
  final Duration? Function() usually;

  @override
  Widget build(BuildContext context) {
    final seconds = useState(clock.stepTime.inSeconds);
    useTicker((_) => seconds.value = clock.stepTime.inSeconds);
    final spent = Duration(seconds: seconds.value);
    final planned = this.planned;
    final usually = this.usually();
    final over = planned != null && spent > planned;
    final style = 15.0.chrome(color: ChromeColors.muted, weight: 400);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: spent.clockLabel,
            style: 15.0.chrome(
              color: over ? ChromeColors.ink : ChromeColors.text,
              weight: 600,
            ),
          ),
          TextSpan(
            text: planned == null
                ? " on this step"
                : " of ${planned.clockLabel} planned",
          ),
          if (usually != null)
            TextSpan(text: ", usually ${usually.clockLabel}"),
        ],
      ),
      style: style,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

class _TimeOfDay extends HookWidget {
  const _TimeOfDay();

  @override
  Widget build(BuildContext context) {
    String now() {
      final time = clock.now();
      return "${time.hour}:${time.minute.toString().padLeft(2, "0")}";
    }

    final label = useState(now());
    useTicker((_) => label.value = now());
    return Semantics(
      label: "Time of day ${label.value}",
      excludeSemantics: true,
      child: Text(label.value, style: 15.0.chrome(weight: 600)),
    );
  }
}

/// "Now" with what the audience sees: a dot in its color and, unless they
/// see the slide as presented, what they see instead.
class _NowLabel extends StatelessWidget {
  const _NowLabel({required this.audience, required this.style});

  final AudienceView audience;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        AnimatedContainer(
          duration: 200.ms,
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: audience._dot,
            shape: BoxShape.circle,
            border: Border.all(color: ChromeColors.muted, width: 0.5),
          ),
        ),
        const SizedBox(width: 8),
        Text("Now", style: style.copyWith(color: ChromeColors.text)),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            audience.label.replaceFirst("Audience", "audience"),
            style: style,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

/// The slide as the audience sees it ([PresenterLivePicture]) with a bar
/// that fills while the step animates, and the next step
/// ([PresenterNextPicture]) with how long the slide has been shown. Give it
/// a bounded size.
class PresenterNowAndNext extends StatelessWidget {
  /// Creates the two pictures.
  const PresenterNowAndNext({super.key});

  @override
  Widget build(BuildContext context) {
    final PresenterScene(
      :presentor,
      :audience,
      :canvasSize,
      :slide,
      :step,
      :next,
    ) = PresenterScene.of(
      context,
    );
    final aspectRatio = canvasSize.aspectRatio;
    final nextLabel = switch (next) {
      null => "End of the presentation",
      PresentationPosition(slide: final after) when after == slide =>
        "Next step",
      _ => "Next slide",
    };
    final label = 15.0.chrome(color: ChromeColors.muted, weight: 400);
    return LayoutBuilder(
      builder: (context, constraints) {
        final nowWidth = min(
          constraints.maxWidth,
          constraints.maxHeight * 0.5 * aspectRatio,
        );
        const labelHeight = 15 * 1.25 + 8;
        final nextHeight =
            constraints.maxHeight -
            2 * labelHeight -
            nowWidth / aspectRatio -
            18 -
            20;
        final nextWidth = max(
          0.0,
          min(nowWidth - 120, nextHeight * aspectRatio),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _NowLabel(audience: audience, style: label),
            const SizedBox(height: 8),
            SizedBox(width: nowWidth, child: const PresenterLivePicture()),
            const SizedBox(height: 10),
            SizedBox(
              width: nowWidth,
              child: _ReadyBar(presentor: presentor, step: step),
            ),
            const Spacer(),
            Text(nextLabel, style: label),
            const SizedBox(height: 8),
            SizedBox(
              width: nowWidth,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  SizedBox(
                    width: nextWidth,
                    child: const PresenterNextPicture(),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Align(
                      alignment: Alignment.bottomRight,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: _SlideTime(presentor: presentor),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SlideTime extends HookWidget {
  const _SlideTime({required this.presentor});

  final Presentor presentor;

  @override
  Widget build(BuildContext context) {
    final clock = presentor.talkClock;
    final seconds = useState(clock.slideTime.inSeconds);
    useTicker((_) => seconds.value = clock.slideTime.inSeconds);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          Duration(seconds: seconds.value).clockLabel,
          style: 28.0.chrome(weight: 600, height: 1),
        ),
        const SizedBox(height: 4),
        Text(
          "on this slide",
          style: 14.0.chrome(color: ChromeColors.muted, weight: 400),
        ),
      ],
    );
  }
}

/// Fills while the current step animates, and turns green once it waits for
/// the next press.
///
/// It is cut into one segment per note the step says while it animates, so
/// the presenter sees the moment each next note is due.
class _ReadyBar extends HookWidget {
  const _ReadyBar({required this.presentor, required this.step});

  final Presentor presentor;
  final ScriptStep step;

  @override
  Widget build(BuildContext context) {
    final duration = step.duration;
    double played() => duration <= Duration.zero
        ? 1
        : (presentor.stageTime.inMicroseconds / duration.inMicroseconds).clamp(
            0,
            1,
          );

    final progress = useState(played());
    useTicker((_) => progress.value = played());
    final cuts = {
      for (final note in step.notes)
        if (note.at > Duration.zero && note.at < duration)
          note.at.inMicroseconds / duration.inMicroseconds,
    }.toList()..sort();
    final ready = progress.value >= 1;
    return Semantics(
      label: ready ? "Step has played" : "Step is playing",
      excludeSemantics: true,
      child: SizedBox(
        height: 10,
        width: double.infinity,
        child: CustomPaint(
          painter: _ReadyBarPainter(progress: progress.value, cuts: cuts),
        ),
      ),
    );
  }
}

class _ReadyBarPainter extends CustomPainter {
  _ReadyBarPainter({required this.progress, required this.cuts});

  /// How far the step has played, from 0 to 1.
  final double progress;

  /// Where the notes said while the step animates fall, from 0 to 1.
  final List<double> cuts;

  static const _gap = 4.0;

  @override
  void paint(Canvas canvas, Size size) {
    final ready = progress >= 1;
    final fill = Paint()..color = ready ? _live : ChromeColors.accentLight;
    final track = Paint()..color = ChromeColors.line;
    final bounds = [0.0, ...cuts, 1.0];
    for (var index = 0; index < bounds.length - 1; index++) {
      final from = bounds[index] * size.width + (index == 0 ? 0 : _gap / 2);
      final to =
          bounds[index + 1] * size.width -
          (index == bounds.length - 2 ? 0 : _gap / 2);
      if (to <= from) continue;
      final radius = Radius.circular(size.height / 2);
      final segment = RRect.fromLTRBR(from, 0, to, size.height, radius);
      canvas.drawRRect(segment, track);
      final filled = (progress * size.width).clamp(from, to);
      if (filled <= from) continue;
      canvas
        ..save()
        ..clipRRect(segment)
        ..drawRect(Rect.fromLTRB(from, 0, filled, size.height), fill)
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_ReadyBarPainter oldDelegate) =>
      oldDelegate.progress != progress || !listEquals(oldDelegate.cuts, cuts);
}

/// The slides as the audience sees them right now, animations, drawings,
/// laser and blank screen included, scaled down to fit.
///
/// It takes input like the slides do: the slides themselves, the pen and the
/// laser, and a tap on a blank screen lifts it.
class PresenterLivePicture extends StatelessWidget {
  /// Creates the live picture.
  const PresenterLivePicture({super.key});

  @override
  Widget build(BuildContext context) {
    final PresenterScene(
      :presentor,
      :slide,
      :canvasSize,
      :title,
      :audience,
      :ink,
    ) = PresenterScene.of(
      context,
    );
    return AspectRatio(
      aspectRatio: canvasSize.aspectRatio,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: ChromeColors.line),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SlideMirror(
            child: DesignCanvas(
              designSize: canvasSize,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  PresentedSlides(presentor: presentor, title: title),
                  if (ink != null)
                    InkLayer(ink: ink, slide: slide, tool: audience.tool),
                  if (audience.blank case final color?)
                    GestureDetector(
                      onTap: () =>
                          Actions.maybeInvoke(context, const ShowSlides()),
                      child: ColoredBox(
                        key: const ValueKey("presenter_blank"),
                        color: color,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The step after this one as it looks once it has played, or a flag at the
/// end of the deck. It gives nothing away: see [SpoilerSafe].
class PresenterNextPicture extends StatelessWidget {
  /// Creates the picture.
  const PresenterNextPicture({super.key});

  @override
  Widget build(BuildContext context) {
    final PresenterScene(:presentor, :next, :canvasSize, :title) =
        PresenterScene.of(context);
    if (next == null) return const _EndCard();
    return AspectRatio(
      aspectRatio: canvasSize.aspectRatio,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: ChromeColors.line),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SlidePicture(
            key: ValueKey(next.slide),
            slides: presentor.slides,
            index: next.slide,
            stage: next.stage,
            canvasSize: canvasSize,
            title: title,
          ),
        ),
      ),
    );
  }
}

class _EndCard extends StatelessWidget {
  const _EndCard();

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: ChromeColors.raised,
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Center(
          child: Icon(
            Icons.flag_rounded,
            size: 40,
            color: ChromeColors.muted,
            semanticLabel: "No more slides",
          ),
        ),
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
          _ScreenButton(audience: audience),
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
            onPressed: () => invoke(const ToggleFullscreen()),
          ),
        ],
      ),
    );
  }
}

/// The notes of every step of the slide: past steps dim, the current one
/// large and framed, and the ones to come smaller, with buttons for the
/// size of the text. Give it a bounded height.
class PresenterNotes extends HookWidget {
  /// Creates the notes.
  const PresenterNotes({super.key});

  static const _smallest = 0.7;
  static const _largest = 1.9;
  static const _scaleStep = 0.15;

  @override
  Widget build(BuildContext context) {
    final PresenterScene(:presentor, :steps, :stage, :slide) =
        PresenterScene.of(context);
    final textScale = useState(1.0);
    final scale = textScale.value;
    void onScale(double scale) => textScale.value = scale;
    final currentKey = useMemoized(GlobalKey.new);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    useEffect(() {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final current = currentKey.currentContext;
        if (current == null || !current.mounted) return;
        Scrollable.ensureVisible(
          current,
          alignment: 0.2,
          duration: reduceMotion ? Duration.zero : 300.ms,
          curve: Curves.easeOutCubic,
        );
      });
      return null;
    }, [slide, stage, scale]);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: ChromeColors.raised,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 14, 14, 4),
            child: Row(
              children: [
                Text(
                  "Step ${stage + 1} of ${steps.length}",
                  style: 15.0.chrome(color: ChromeColors.muted, weight: 400),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: _StepClock(
                    clock: presentor.talkClock,
                    planned: steps[stage].planned,
                    usually: () => Presentation.maybeTalkTimingOf(
                      context,
                    )?.usually(presentor.playthrough.stageKey(slide, stage)),
                  ),
                ),
                _SizeButton(
                  label: "A−",
                  tooltip: "Smaller text",
                  onPressed: scale > _smallest
                      ? () => onScale(max(_smallest, scale - _scaleStep))
                      : null,
                ),
                const SizedBox(width: 4),
                _SizeButton(
                  label: "A+",
                  tooltip: "Larger text",
                  onPressed: scale < _largest
                      ? () => onScale(min(_largest, scale + _scaleStep))
                      : null,
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (index, step) in steps.indexed)
                    _Step(
                      key: index == stage ? currentKey : null,
                      presentor: presentor,
                      number: index + 1,
                      notes: step.notes,
                      when: index.compareTo(stage),
                      scale: scale,
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The notes of step [number]. [when] is negative for a step that has been
/// shown, zero for the current one and positive for one to come. A secret
/// note is covered in a step to come and while the secrets are hidden.
///
/// Every step has the same padding and frame width, so the text of all
/// steps starts at the same place; only the current one shows its frame.
class _Step extends StatelessWidget {
  const _Step({
    required this.presentor,
    required this.number,
    required this.notes,
    required this.when,
    required this.scale,
    super.key,
  });

  final Presentor presentor;
  final int number;
  final List<ScriptNote> notes;
  final int when;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final current = when == 0;
    final covered = when > 0 || SecretMode.hiddenOf(context);
    final notes = [
      for (final note in this.notes)
        if (covered) note.covered else note,
    ];
    final size =
        switch (when) {
          < 0 => 20.0,
          0 => 32.0,
          _ => 22.0,
        } *
        scale;
    final color = switch (when) {
      < 0 => ChromeColors.muted,
      0 => ChromeColors.text,
      _ => const Color(0xFFC9D1DD),
    };
    final style = size.chrome(
      color: color,
      weight: current ? 500 : 400,
      height: 1.35,
    );

    return AnimatedContainer(
      duration: 200.ms,
      margin: const EdgeInsets.symmetric(vertical: 3),
      padding: const EdgeInsets.fromLTRB(16, 12, 18, 12),
      decoration: BoxDecoration(
        color: current ? ChromeColors.navy : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: current ? ChromeColors.accent : Colors.transparent,
          width: 2,
        ),
      ),
      child: Opacity(
        opacity: when < 0 ? 0.6 : 1,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            SizedBox(
              width: 40 * scale,
              child: Text(
                "$number",
                style: (size * 0.7).chrome(
                  color: current
                      ? ChromeColors.accentLight
                      : ChromeColors.muted,
                  weight: 600,
                  height: 1.35,
                ),
              ),
            ),
            Expanded(
              child: notes.isEmpty
                  ? Text(
                      current ? "No notes for this step" : "No notes",
                      style: style.copyWith(color: ChromeColors.muted),
                    )
                  : current
                  ? _TimedNotes(
                      presentor: presentor,
                      notes: notes,
                      style: style,
                      scale: scale,
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (index, note) in notes.indexed)
                          _NoteLine(
                            lineHeight: style.fontSize! * style.height!,
                            first: index == 0,
                            marked: notes.length > 1,
                            scale: scale,
                            marker: _Dot(size: 7 * scale, color: color),
                            child: Text(note.text, style: style),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The color of the notes of the current step that are not due yet, and of
/// those long done: clearly darker than the note being said, yet readable.
const _dimNote = Color(0xFF6E7A8E);

/// How long a note fades after the next one is due: slowly, so a note the
/// presenter is still finishing stays readable while the eye moves on.
const _noteFade = Duration(seconds: 6);

/// How long a note glows once it is due, to draw the eye to it.
const _noteArrival = Duration(milliseconds: 1200);

/// The notes of the current step, following the animation.
///
/// The note the step has reached last is bright with a filled dot, and
/// glows for a moment when it is due. Notes before it fade slowly. The next
/// note has a ring before it that fills up, with the seconds left, until it
/// is due; later notes are dim.
class _TimedNotes extends HookWidget {
  const _TimedNotes({
    required this.presentor,
    required this.notes,
    required this.style,
    required this.scale,
  });

  final Presentor presentor;
  final List<ScriptNote> notes;
  final TextStyle style;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final now = useState(presentor.stageTime);
    useTicker((_) {
      final time = presentor.stageTime;
      if (time != now.value) now.value = time;
    });
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final time = now.value;
    final reached = notes.lastIndexWhere((note) => note.at <= time);

    double since(Duration moment, Duration span) =>
        ((time - moment).inMicroseconds / span.inMicroseconds).clamp(0, 1);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, note) in notes.indexed)
          if (index < reached)
            _NoteLine(
              lineHeight: style.fontSize! * style.height!,
              first: index == 0,
              marked: notes.length > 1,
              scale: scale,
              marker: _Dot(size: 8 * scale, color: _dimNote),
              child: Text(
                note.text,
                style: style.copyWith(
                  color: Color.lerp(
                    ChromeColors.text,
                    _dimNote,
                    since(notes[index + 1].at, _noteFade),
                  ),
                ),
              ),
            )
          else if (index == reached)
            _NoteLine(
              lineHeight: style.fontSize! * style.height!,
              first: index == 0,
              marked: notes.length > 1,
              scale: scale,
              glow: reduceMotion || notes.length < 2
                  ? 0
                  : 1 - since(note.at, _noteArrival),
              marker: _Dot(size: 12 * scale, color: ChromeColors.accentLight),
              child: Text(note.text, style: style),
            )
          else if (index == reached + 1)
            _NoteLine(
              lineHeight: style.fontSize! * style.height!,
              first: index == 0,
              marked: true,
              scale: scale,
              marker: _Countdown(
                size: 34 * scale,
                left: note.at - time,
                filled: since(
                  reached < 0 ? Duration.zero : notes[reached].at,
                  note.at - (reached < 0 ? Duration.zero : notes[reached].at),
                ),
              ),
              child: Text(note.text, style: style.copyWith(color: _dimNote)),
            )
          else
            _NoteLine(
              lineHeight: style.fontSize! * style.height!,
              first: index == 0,
              marked: true,
              scale: scale,
              marker: _Dot(
                size: 8 * scale,
                color: ChromeColors.line,
                hollow: true,
              ),
              child: Text(note.text, style: style.copyWith(color: _dimNote)),
            ),
      ],
    );
  }
}

/// One note with its [marker] before it, in a column of the same width for
/// every note, so their text lines up. Without [marked] the column stays
/// empty, as for a step with a single note. [glow] lights up the note, from
/// 0 to 1.
class _NoteLine extends StatelessWidget {
  const _NoteLine({
    required this.lineHeight,
    required this.first,
    required this.marked,
    required this.scale,
    required this.marker,
    required this.child,
    this.glow = 0,
  });

  /// The height of the note's first line, which the marker is centered on.
  final double lineHeight;
  final bool first;
  final bool marked;
  final double scale;
  final Widget marker;
  final Widget child;
  final double glow;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: first ? 0 : 10 * scale),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: ChromeColors.accent.withValues(alpha: 0.35 * glow),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 50 * scale,
              height: lineHeight,
              child: marked ? Center(child: marker) : null,
            ),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.size, required this.color, this.hollow = false});

  final double size;
  final Color color;
  final bool hollow;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: hollow ? null : color,
        border: hollow ? Border.all(color: color, width: 1.5) : null,
      ),
    );
  }
}

/// A ring that fills as the next note comes due, [filled] from 0 to 1, with
/// the whole seconds [left] in it.
class _Countdown extends StatelessWidget {
  const _Countdown({
    required this.size,
    required this.left,
    required this.filled,
  });

  final double size;
  final Duration left;
  final double filled;

  @override
  Widget build(BuildContext context) {
    final seconds = (left.inMilliseconds / 1000).ceil();
    final close = left <= const Duration(seconds: 1);
    return Semantics(
      label: "Next note in $seconds seconds",
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _RingPainter(
            filled: filled,
            color: close ? ChromeColors.text : ChromeColors.accentLight,
          ),
          child: Center(
            child: Text(
              "$seconds",
              style: (size * 0.48).chrome(
                color: close ? ChromeColors.text : ChromeColors.accentLight,
                weight: 600,
                height: 1,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.filled, required this.color});

  final double filled;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.1;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    canvas
      ..drawArc(
        rect,
        0,
        2 * pi,
        false,
        Paint()
          ..color = ChromeColors.line
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke,
      )
      ..drawArc(
        rect,
        -pi / 2,
        2 * pi * filled,
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = stroke,
      );
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      oldDelegate.filled != filled || oldDelegate.color != color;
}

class _SizeButton extends StatelessWidget {
  const _SizeButton({
    required this.label,
    required this.tooltip,
    required this.onPressed,
  });

  final String label;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: ChromeColors.navy,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(8),
          hoverColor: ChromeColors.line,
          child: SizedBox(
            width: 38,
            height: 32,
            child: Center(
              child: Text(
                label,
                style: 14.0.chrome(
                  color: onPressed == null
                      ? ChromeColors.line
                      : ChromeColors.muted,
                  weight: 600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Every slide of the deck in a row, the current one outlined, to jump to
/// with a click. The pictures give nothing away: see [SpoilerSafe].
class PresenterSlideStrip extends HookWidget {
  /// Creates the row, 96 high.
  const PresenterSlideStrip({super.key});

  static const _thumbWidth = 118.0;
  static const _extent = _thumbWidth + 10;

  @override
  Widget build(BuildContext context) {
    final PresenterScene(:presentor, slide: current, :canvasSize, :title) =
        PresenterScene.of(context);
    final slides = presentor.slides;
    final controller = useScrollController();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    useEffect(() {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!controller.hasClients) return;
        final position = controller.position;
        final target =
            (current * _extent - (position.viewportDimension - _extent) / 2)
                .clamp(0.0, position.maxScrollExtent);
        if (reduceMotion) {
          controller.jumpTo(target);
          return;
        }
        controller.animateTo(
          target,
          duration: 300.ms,
          curve: Curves.easeOutCubic,
        );
      });
      return null;
    }, [current]);

    return SizedBox(
      height: 96,
      child: ListView.builder(
        controller: controller,
        scrollDirection: Axis.horizontal,
        itemExtent: _extent,
        itemCount: slides.length,
        itemBuilder: (context, index) {
          final slide = slides[index];
          final isCurrent = index == current;
          final label = ["${index + 1}", ?slide.label].join(" ");
          return Padding(
            padding: const EdgeInsets.only(right: 10, top: 3, left: 3),
            child: Semantics(
              button: true,
              selected: isCurrent,
              label: "Go to slide $label",
              child: GestureDetector(
                onTap: () => Actions.maybeInvoke(context, GoToSlide(index)),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AspectRatio(
                        aspectRatio: canvasSize.aspectRatio,
                        child: DecoratedBox(
                          position: DecorationPosition.foreground,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: isCurrent
                                  ? ChromeColors.accent
                                  : ChromeColors.line,
                              width: isCurrent ? 3 : 1,
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: SlidePicture(
                              slides: slides,
                              index: index,
                              canvasSize: canvasSize,
                              title: title,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      ExcludeSemantics(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: 12.0.chrome(
                            color: isCurrent
                                ? ChromeColors.text
                                : ChromeColors.muted,
                            weight: isCurrent ? 600 : 400,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// One dock button for a black or white screen: it offers both in a
/// popover above it, and while the screen is blank, shows the slides again.
class _ScreenButton extends StatelessWidget {
  const _ScreenButton({required this.audience});

  final AudienceView audience;

  @override
  Widget build(BuildContext context) {
    void invoke(Intent intent) => Actions.maybeInvoke(context, intent);
    final blank = audience.blank;
    if (blank != null) {
      return DockButton(
        icon: blank == Colors.white
            ? Icons.rectangle_rounded
            : Icons.rectangle_outlined,
        label: "Show the slides",
        keyLabel: blank == Colors.white ? "W" : "B",
        active: true,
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
