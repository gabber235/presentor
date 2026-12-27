part of "presenter_view.dart";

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
