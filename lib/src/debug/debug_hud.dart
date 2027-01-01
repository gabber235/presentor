import "package:flutter_hooks/flutter_hooks.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/animation/animator.dart";

/// A panel for tuning slides: where the presentation is, a slider to scrub
/// through the current stage, and the value of every signal, updated every
/// frame.
///
/// Scrubbing plays the slide again from its start to the picked moment, the
/// way going back a stage does. Signals and values made with
/// [Animator.remember], such as a countdown, come out the same; random
/// choices from [random] are fixed per slide while the HUD measures and
/// scrubs; anything else a script does besides setting signals happens
/// again on every scrub. After scrubbing the stage plays on from there.
class DebugHud extends HookWidget {
  /// Creates the panel for [presentor].
  const DebugHud({required this.presentor, super.key});

  /// The presentation the panel shows and controls.
  final Presentor presentor;

  @override
  Widget build(BuildContext context) {
    final frame = useState(0);
    useTicker((_) => frame.value++);

    final slide = presentor.currentSlideIndex;
    final animator = presentor.currentSlide == null
        ? null
        : presentor.animationRef.animator;
    final stage = animator?.stage ?? 0;
    final stageCount = useMemoized(
      () => animator == null ? null : presentor.playthrough.stageCount(slide),
      [presentor, slide, animator],
    );
    final duration = useMemoized(
      () => animator == null
          ? null
          : presentor.playthrough.steps(slide).elementAtOrNull(stage)?.duration,
      [presentor, slide, animator, stage],
    );

    final numbers = 14.0.chrome(color: ChromeColors.muted);
    return Align(
      alignment: Alignment.topRight,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: ChromeSurface(
            key: const ValueKey("debug_hud"),
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          const TextSpan(text: "Slide "),
                          TextSpan(
                            text: "${slide + 1}",
                            style: 14.0.chrome(weight: 650),
                          ),
                          TextSpan(text: " of ${presentor.slides.length}"),
                        ],
                      ),
                      style: numbers,
                    ),
                    const Spacer(),
                    if (animator != null)
                      Text.rich(
                        TextSpan(
                          children: [
                            const TextSpan(text: "Stage "),
                            TextSpan(
                              text: "${stage + 1}",
                              style: 14.0.chrome(weight: 650),
                            ),
                            TextSpan(text: " of ${stageCount ?? "?"}"),
                          ],
                        ),
                        style: numbers,
                      ),
                  ],
                ),
                if (animator != null && duration != null) ...[
                  const SizedBox(height: 20),
                  Text(
                    "Timeline",
                    style: 13.0.chrome(weight: 600, color: ChromeColors.muted),
                  ),
                  const SizedBox(height: 10),
                  _Timeline(
                    stage: stage,
                    stageCount: stageCount ?? stage + 1,
                    time: animator.stageTime < duration
                        ? animator.stageTime
                        : duration,
                    duration: duration,
                    onScrub: (time) => presentor.jumpTo(
                      PresentationPosition(slide, stage),
                      time: time,
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                Flexible(child: _SignalList(signals: presentor.signals)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One bar per stage of the slide: the stages before the current one
/// filled, the current stage wide with a handle to scrub through it, and
/// the stages after it empty.
class _Timeline extends StatelessWidget {
  const _Timeline({
    required this.stage,
    required this.stageCount,
    required this.time,
    required this.duration,
    required this.onScrub,
  });

  final int stage;
  final int stageCount;
  final Duration time;
  final Duration duration;
  final ValueChanged<Duration> onScrub;

  @override
  Widget build(BuildContext context) {
    Widget bar(Color color) => Container(
      height: 6,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(3),
      ),
    );
    final mono = 12.0
        .chrome(color: ChromeColors.muted)
        .copyWith(fontFamily: jetBrainsMonoFamily);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (var index = 0; index < stageCount; index++) ...[
              if (index > 0) const SizedBox(width: 6),
              if (index == stage)
                Expanded(
                  flex: 4,
                  child: _Scrubber(
                    progress: duration == Duration.zero
                        ? 1
                        : time.inMicroseconds / duration.inMicroseconds,
                    onScrub: duration == Duration.zero
                        ? null
                        : (fraction) => onScrub(duration * fraction),
                  ),
                )
              else
                Expanded(
                  child: bar(
                    index < stage ? const Color(0xFF6C7A91) : ChromeColors.line,
                  ),
                ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Text(time.seconds, style: mono),
            const Spacer(),
            Text(duration.seconds, style: mono),
          ],
        ),
      ],
    );
  }
}

/// The bar of the current stage, filled up to [progress], with a handle
/// that scrubs through the stage when dragged or tapped.
class _Scrubber extends StatelessWidget {
  const _Scrubber({required this.progress, required this.onScrub});

  final double progress;
  final ValueChanged<double>? onScrub;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        void scrub(Offset local) =>
            onScrub?.call((local.dx / width).clamp(0.0, 1.0));
        final x = width * progress.clamp(0.0, 1.0);
        return GestureDetector(
          key: const ValueKey("debug_hud_scrub"),
          behavior: HitTestBehavior.opaque,
          onTapDown: (details) => scrub(details.localPosition),
          onHorizontalDragUpdate: (details) => scrub(details.localPosition),
          child: SizedBox(
            height: 24,
            child: Stack(
              alignment: Alignment.centerLeft,
              clipBehavior: Clip.none,
              children: [
                Container(
                  height: 6,
                  decoration: BoxDecoration(
                    color: ChromeColors.line,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                Container(
                  width: x,
                  height: 6,
                  decoration: BoxDecoration(
                    color: ChromeColors.accentLight,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                Positioned(
                  left: x - 9,
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: ChromeColors.accentLight.withValues(alpha: 0.4),
                        width: 4,
                        strokeAlign: BorderSide.strokeAlignOutside,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The signals that differ from their default value, with the ones that
/// changed since the last frame highlighted.
class _SignalList extends HookWidget {
  const _SignalList({required this.signals});

  final Signals signals;

  @override
  Widget build(BuildContext context) {
    final previous = useRef(<Signal, Object?>{});
    final current = signals.debugValues;
    final changed = {
      for (final MapEntry(key: signal, value: value) in current.entries)
        if (previous.value.containsKey(signal) &&
            previous.value[signal] != value)
          signal,
    };
    previous.value = current;

    final rows = [
      for (final MapEntry(key: signal, value: value) in current.entries)
        if (value != signals.initialData(signal).value)
          (
            label: signal.debugLabel ?? "${signal.runtimeType}",
            value: value.debugText,
            changed: changed.contains(signal),
          ),
    ]..sort((a, b) => a.label.compareTo(b.label));

    final mono = 12.0
        .chrome(weight: 400, height: 1.6)
        .copyWith(fontFamily: jetBrainsMonoFamily);
    final name = mono.copyWith(color: ChromeColors.muted);
    final live = mono.copyWith(color: ChromeColors.accentLight);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Text(
                "Changed signals",
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: 13.0.chrome(weight: 600, color: ChromeColors.muted),
              ),
            ),
            Text(
              "${rows.length} of ${current.length}",
              style: 12.0.chrome(color: ChromeColors.muted),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Flexible(
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: rows.length,
            itemBuilder: (context, index) {
              final row = rows[index];
              return Row(
                children: [
                  Expanded(
                    child: Text(
                      row.label,
                      style: name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 12),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 170),
                    child: Text(
                      row.value,
                      style: row.changed ? live : mono,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

extension on Duration {
  /// This duration in seconds with two decimals, such as `"1.25 s"`.
  String get seconds =>
      "${(inMicroseconds / Duration.microsecondsPerSecond).toStringAsFixed(2)} s";
}

extension on Object? {
  /// A short description of a signal value.
  String get debugText => switch (this) {
    final double value => value.toStringAsFixed(2),
    final Size value =>
      "${value.width.toStringAsFixed(0)} × ${value.height.toStringAsFixed(0)}",
    final Offset value =>
      "(${value.dx.toStringAsFixed(1)}, ${value.dy.toStringAsFixed(1)})",
    final Matrix4 value when value.isIdentity() => "identity",
    final Matrix4 value => value.debugText,
    final value => switch ("$value") {
      final text when text.startsWith("Instance of") => "${value.runtimeType}",
      final text => text,
    },
  };
}

extension on Matrix4 {
  /// The move and scale of this transform, such as
  /// `"move (12.0, -4.0) scale 1.50"`.
  String get debugText {
    final move = getTranslation();
    return "move (${move.x.toStringAsFixed(1)}, ${move.y.toStringAsFixed(1)}) "
        "scale ${getMaxScaleOnAxis().toStringAsFixed(2)}";
  }
}
