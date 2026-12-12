import "package:flutter_hooks/flutter_hooks.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Formats a duration as a clock.
extension ClockLabel on Duration {
  /// This duration as a clock: `"9:05"`, or `"1:02:03"` from an hour on.
  String get clockLabel {
    final minutes = inMinutes.remainder(60);
    final seconds = inSeconds.remainder(60).toString().padLeft(2, "0");
    if (inHours == 0) return "$minutes:$seconds";
    return "$inHours:${minutes.toString().padLeft(2, "0")}:$seconds";
  }
}

/// Shows the time in [signal] as a clock, for example the remaining time of
/// a countdown started with `ref.countdown`.
///
/// Shows nothing while the signal is `null`.
class SignaledClock extends ConsumerWidget {
  /// Creates a clock of [signal].
  const SignaledClock(this.signal, {this.style, super.key});

  /// The time shown, or `null` to show nothing.
  final Signal<Duration?> signal;

  /// The text style of the clock, or the default style without one.
  final TextStyle? style;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final time = ref.watch(signal);
    if (time == null) return const SizedBox.shrink();
    return Text(time.clockLabel, style: style);
  }
}

/// A small clock in the top right corner for the presenter, showing the
/// [PresentationClock].
class TimerOverlay extends StatelessWidget {
  /// Creates the overlay for [presentor].
  const TimerOverlay({required this.presentor, super.key});

  /// The presentation whose clock is shown.
  final Presentor presentor;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topRight,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ChromeSurface(
          padding: const EdgeInsets.fromLTRB(14, 12, 18, 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.timer_outlined,
                size: 24,
                color: ChromeColors.muted,
              ),
              const SizedBox(width: 10),
              PresentationClock(presentor: presentor, size: 26),
            ],
          ),
        ),
      ),
    );
  }
}

/// The presenter's clock as text of [size]: the remaining time of
/// [presentationCountdown] while a countdown runs, turning red at zero, and
/// otherwise the [Presentor.talkClock], muted while it waits or is paused.
class PresentationClock extends ConsumerWidget {
  /// Creates the clock of [presentor] at [size].
  const PresentationClock({
    required this.presentor,
    required this.size,
    super.key,
  });

  /// The presentation whose clock is shown.
  final Presentor presentor;

  /// The font size of the clock.
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final countdown = ref.watch(presentationCountdown);
    TextStyle style(Color color) =>
        size.chrome(weight: 600, height: 1, color: color);
    if (countdown != null) {
      return Text(
        countdown.clockLabel,
        style: style(
          countdown == Duration.zero ? ChromeColors.ink : ChromeColors.text,
        ),
      );
    }
    return _TalkTime(clock: presentor.talkClock, style: style);
  }
}

class _TalkTime extends HookWidget {
  const _TalkTime({required this.clock, required this.style});

  final TalkClock clock;
  final TextStyle Function(Color color) style;

  @override
  Widget build(BuildContext context) {
    useListenable(clock);
    final seconds = useState(clock.elapsed.inSeconds);
    useTicker((_) => seconds.value = clock.elapsed.inSeconds);
    return Text(
      Duration(seconds: seconds.value).clockLabel,
      style: style(
        clock.state == TalkClockState.running
            ? ChromeColors.text
            : ChromeColors.muted,
      ),
    );
  }
}
