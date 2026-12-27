import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/takes.dart";
import "package:simple_presentation/live_network/lab.dart";
import "package:simple_presentation/live_network/painters.dart";
import "package:simple_presentation/live_network/transfer.dart";

/// A file on its way over a link that slows down.
class DownloadSlide extends Slide {
  /// Creates the slide.
  const DownloadSlide();

  @override
  String get id => "Download";

  @override
  String get heading => "Can 50 MB arrive in 20 seconds?";

  @override
  Widget build(BuildContext context) => const _DownloadPage();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("ready", (ref) sync* {
      ref.say("The link carries 40 megabits a second. Will the file make it?");
      yield runningHeading.play();
    });
    yield ref.stage("transfer", (ref) sync* {
      ref
        ..say("After five seconds the link slows down.")
        ..say("Drag the slider to step in, or let someone start a video.")
        ..plan(transferLength);
    });
  }
}

/// How the transfer of this performance went, next to the planned one.
class ResultSlide extends Slide {
  /// Creates the slide.
  const ResultSlide();

  @override
  String get id => "Result";

  @override
  String get heading => "Every second of speed counts";

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Widget build(BuildContext context) => const _ResultPage();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("graph", (ref) sync* {
      ref.say("The file remembers every speed the link had, not only the last");
      yield runningHeading.play(_drawn(1, 1800.ms, curve: Curves.easeInOut));
    });
  }
}

final _drawn = Signal.constant(0.0, debugLabel: "result_drawn");

class _DownloadPage extends ConsumerWidget {
  const _DownloadPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lab = TakeReplayScope.maybeOf(context) == null
        ? NetworkLab.of(Presentation.maybePresentorOf(context)!)
        : null;
    final tokens = context.slide;
    final link = ref.watch(linkHistory);
    final time = ref.watch(transferClock);
    final state = (link ?? plannedLink).stateAt(time);
    return SlideFrame.titled(
      gap: 20,
      child: Column(
        children: [
          Expanded(
            child: CustomPaint(
              size: Size.infinite,
              painter: LinkPainter(state, time, tokens),
            ),
          ),
          SizedBox(
            height: 190,
            child: CustomPaint(
              size: Size.infinite,
              painter: SpeedPainter(link, time, tokens),
            ),
          ),
          const SizedBox(height: 30),
          _Controls(
            lab: lab,
            state: state,
            hasStarted: link != null,
            isRunning:
                lab?.isRunning ?? (link != null && time < transferLength),
          ),
          const SizedBox(height: 34),
        ],
      ),
    );
  }
}

/// The controls, by touch or with Tab. A slider that has the focus gets the
/// arrow keys; Page Up and Page Down, the keys of a clicker, always move the
/// talk.
class _Controls extends StatelessWidget {
  const _Controls({
    required this.lab,
    required this.state,
    required this.hasStarted,
    required this.isRunning,
  });

  final NetworkLab? lab;
  final Transfer state;
  final bool hasStarted;
  final bool isRunning;

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final video = videoColor(tokens);
    final colors = Theme.of(context).colorScheme;
    Widget button(
      String label,
      IconData icon,
      Color background,
      VoidCallback? onTap,
    ) {
      final foreground = onTap == null
          ? colors.onSurface.withValues(alpha: .38)
          : tokens.textOn(background);
      final radius = BorderRadius.circular(18);
      return SlideButton(
        label: label,
        onTap: onTap,
        focusBorder: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: foreground, width: 4),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: onTap == null
                ? colors.onSurface.withValues(alpha: .12)
                : background,
            borderRadius: radius,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 26),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 36, color: foreground),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: tokens.label.copyWith(fontSize: 28, color: foreground),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return FocusTraversalGroup(
      child: Row(
        children: [
          button(
            hasStarted ? "Again" : "Start",
            hasStarted ? Icons.replay_rounded : Icons.play_arrow_rounded,
            colors.primary,
            lab?.begin,
          ),
          const SizedBox(width: 40),
          SizedBox(
            width: 290,
            child: Text.rich(
              TextSpan(
                text: "${state.bandwidth.round()}",
                style: tokens.numbers.copyWith(fontSize: 60),
                children: [TextSpan(text: " Mbit/s", style: tokens.body)],
              ),
              textAlign: TextAlign.right,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 18,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 24),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 40),
              ),
              child: Slider(
                min: slowestLink,
                max: fastestLink,
                value: state.bandwidth,
                semanticFormatterCallback: (value) =>
                    "${value.round()} megabits per second",
                onChanged: isRunning
                    ? (value) => lab?.setBandwidth(value.roundToDouble())
                    : null,
              ),
            ),
          ),
          const SizedBox(width: 24),
          button(
            "Start a video",
            Icons.live_tv_rounded,
            video,
            isRunning && state.videos < mostVideos ? lab?.startVideo : null,
          ),
        ],
      ),
    );
  }
}

class _ResultPage extends ConsumerWidget {
  const _ResultPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final link = ref.watch(linkHistory);
    final end = link == null ? transferLength : ref.watch(transferClock);
    final drawn = ref.watch(_drawn);
    final tokens = context.slide;
    return SlideFrame.titled(
      gap: 20,
      child: Column(
        children: [
          Expanded(
            child: CustomPaint(
              size: Size.infinite,
              painter: ResultPainter(link, end, drawn, tokens),
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            height: 190,
            child: CustomPaint(
              size: Size.infinite,
              painter: SpeedPainter(link ?? plannedLink, end * drawn, tokens),
            ),
          ),
          const SizedBox(height: 34),
        ],
      ),
    );
  }
}
