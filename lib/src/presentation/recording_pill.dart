import "dart:async";

import "package:flutter_hooks/flutter_hooks.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/presentation/take_recorder.dart";

/// Says that the performance is being recorded and for how long, with a
/// button that stops it and saves it, and one that calls [onHide] when that
/// is given. Nothing while no performance is recorded.
class RecordingPill extends StatelessWidget {
  /// Creates the pill.
  const RecordingPill({this.onHide, super.key});

  /// Takes the pill away while the recording goes on.
  final VoidCallback? onHide;

  @override
  Widget build(BuildContext context) {
    final recorder = TakeRecorderScope.maybeOf(context);
    if (recorder == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: recorder,
      builder: (context, _) => recorder.isRecording
          ? _Pill(recorder: recorder, onHide: onHide)
          : const SizedBox.shrink(),
    );
  }
}

class _Pill extends HookWidget {
  const _Pill({required this.recorder, required this.onHide});

  final TakeRecorder recorder;
  final VoidCallback? onHide;

  @override
  Widget build(BuildContext context) {
    final seconds = useState(recorder.elapsed.inSeconds);
    useEffect(
      () => Timer.periodic(
        250.ms,
        (_) => seconds.value = recorder.elapsed.inSeconds,
      ).cancel,
      [recorder],
    );
    return Material(
      key: const ValueKey("recording"),
      color: ChromeColors.navy,
      shape: const StadiumBorder(side: BorderSide(color: ChromeColors.line)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 5, 5, 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const RecordingDot(label: "Recording this performance"),
            const SizedBox(width: 10),
            Text(
              "Rec ${Duration(seconds: seconds.value).clockLabel}",
              style: 15.0.chrome(weight: 600),
            ),
            const SizedBox(width: 10),
            _PillButton(
              key: const ValueKey("recording_stop"),
              icon: Icons.stop_rounded,
              message: "Stop recording and save the performance",
              onPressed: () => unawaited(recorder.close()),
            ),
            if (onHide case final hide?) ...[
              const SizedBox(width: 5),
              _PillButton(
                key: const ValueKey("recording_hide"),
                icon: Icons.visibility_off_rounded,
                message: "Hide this from the screen and keep recording",
                onPressed: hide,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PillButton extends StatelessWidget {
  const _PillButton({
    required this.icon,
    required this.message,
    required this.onPressed,
    super.key,
  });

  final IconData icon;
  final String message;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: message,
    textStyle: 13.0.chrome(),
    decoration: BoxDecoration(
      color: ChromeColors.raised,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Material(
      color: ChromeColors.raised,
      shape: const CircleBorder(),
      child: InkWell(
        canRequestFocus: false,
        customBorder: const CircleBorder(),
        onTap: onPressed,
        child: SizedBox.square(
          dimension: 34,
          child: Icon(icon, size: 19, color: ChromeColors.text),
        ),
      ),
    ),
  );
}

/// The [RecordingPill] in the corner of the only screen there is, which the
/// audience sees too: it can be hidden for the rest of the recording. The
/// dock then still stops it.
class RecordingBadge extends HookWidget {
  /// Creates the badge.
  const RecordingBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final hidden = useState<TakeRecorder?>(null);
    final recorder = TakeRecorderScope.maybeOf(context);
    if (recorder == null || hidden.value == recorder) {
      return const SizedBox.shrink();
    }
    return SafeArea(
      minimum: const EdgeInsets.all(16),
      child: Align(
        alignment: Alignment.topRight,
        child: RecordingPill(onHide: () => hidden.value = recorder),
      ),
    );
  }
}

/// A red dot that slowly pulses, off under reduced motion: something is being
/// recorded, which screen readers hear as [label].
class RecordingDot extends HookWidget {
  /// Creates the dot.
  const RecordingDot({required this.label, super.key});

  /// What is being recorded.
  final String label;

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
      label: label,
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
