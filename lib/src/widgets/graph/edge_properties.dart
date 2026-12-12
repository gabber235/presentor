import "package:presentor/presentor.dart";

/// Properties for managing edge animation with separate start and end progress signals.
class EdgeProperties {
  /// Creates the properties of an edge from its two progress signals.
  const EdgeProperties({
    required this.tailProgress,
    required this.headProgress,
  });

  /// Creates EdgeProperties with constant signals for both start and end progress.
  factory EdgeProperties.constant({
    double startValue = 0.0,
    double endValue = 0.0,
    String? debugLabel,
  }) {
    return EdgeProperties(
      tailProgress: Signal<double>.constant(
        startValue,
        debugLabel: childDebugLabel(debugLabel, "start"),
      ),
      headProgress: Signal<double>.constant(
        endValue,
        debugLabel: childDebugLabel(debugLabel, "end"),
      ),
    );
  }

  /// Creates [count] hidden edges labelled `"${label}_$index"`.
  static List<EdgeProperties> list(int count, {String? label}) => labeledList(
    count,
    (_, label) => EdgeProperties.constant(debugLabel: label),
    label: label,
  );

  /// How far the tail of the edge has moved along it, from 0 to 1.
  final Signal<double> tailProgress;

  /// How far the head of the edge has moved along it, from 0 to 1.
  final Signal<double> headProgress;

  /// Returns a copy with debug labels overridden.
  EdgeProperties overrideDebugLabel(String label) {
    return EdgeProperties(
      tailProgress: tailProgress.fillinDebugLabel(
        "${label}_start",
        force: true,
      ),
      headProgress: headProgress.fillinDebugLabel("${label}_end", force: true),
    );
  }

  /// How much of the edge is drawn, its tail and head each kept between 0
  /// and 1, or null when nothing of it is drawn. Watches both signals.
  (double tail, double head)? watchDrawn(WidgetRef ref) {
    final tail = ref.watch(tailProgress).clamp(0.0, 1.0);
    final head = ref.watch(headProgress).clamp(0.0, 1.0);
    return head > tail ? (tail, head) : null;
  }

  /// Whether any of the edge is drawn right now.
  bool isVisible(AnimationRef ref) {
    return ref.read(headProgress) - ref.read<double>(tailProgress) > 0.0;
  }
}
