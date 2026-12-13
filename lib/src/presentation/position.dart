import "package:collection/collection.dart";
import "package:flutter/foundation.dart";
import "package:presentor/src/core/slide.dart";
import "package:presentor/src/platform/files.dart";

/// A place in a presentation: a slide and a stage within that slide.
///
/// Written as `"slide:stage"`, for example `"7:2"`. Both numbers start at 0;
/// stage 0 is the first point where the slide waits for input.
@immutable
class PresentationPosition {
  /// Creates the position of [stage] of [slide], both counting from 0.
  const PresentationPosition(this.slide, [this.stage = 0])
    : assert(slide >= 0, "slide must not be negative"),
      assert(stage >= 0, "stage must not be negative");

  /// Parses `"7"` or `"7:2"`. Returns `null` for anything else.
  static PresentationPosition? tryParse(String text) {
    final parts = text.trim().split(":");
    if (parts.isEmpty || parts.length > 2) return null;

    final slide = int.tryParse(parts[0]);
    final stage = parts.length == 2 ? int.tryParse(parts[1]) : 0;
    if (slide == null || stage == null) return null;
    if (slide < 0 || stage < 0) return null;
    return PresentationPosition(slide, stage);
  }

  /// The position given with `--dart-define=PRESENTOR_START=7:2`, if any.
  static PresentationPosition? get fromEnvironment {
    // ignore: do_not_use_environment
    const start = String.fromEnvironment("PRESENTOR_START");
    if (start.isEmpty) return null;
    return tryParse(start);
  }

  /// The first stage of the first slide.
  static const PresentationPosition start = PresentationPosition(0);

  /// The index of the slide, from 0.
  final int slide;

  /// The stage within the slide, from 0.
  final int stage;

  /// Where to continue after the slide list changed from [before] to [after]
  /// during a hot reload.
  ///
  /// Stays on the same slide, the one with the same id ([Slide.id]), when
  /// it is still there, picking the one closest to where it was, and keeps
  /// the stage. When that slide was removed, it shows the slide now at the
  /// same index from its first stage.
  PresentationPosition afterSlidesChanged(
    List<Slide> before,
    List<Slide> after,
  ) {
    final last = after.length - 1;
    if (slide >= before.length) {
      return PresentationPosition(slide.clamp(0, last));
    }

    final id = before[slide].id;
    final closest = minBy([
      for (final (index, candidate) in after.indexed)
        if (candidate.id == id) index,
    ], (index) => (index - slide).abs());
    if (closest == null) return PresentationPosition(slide.clamp(0, last));
    return PresentationPosition(closest, stage);
  }

  @override
  bool operator ==(Object other) =>
      other is PresentationPosition &&
      other.slide == slide &&
      other.stage == stage;

  @override
  int get hashCode => Object.hash(slide, stage);

  @override
  String toString() => "$slide:$stage";
}

/// Remembers where a presentation was, so it can continue there after a
/// restart.
abstract class PositionMemory {
  /// Creates a position memory.
  const PositionMemory();

  /// Remembers the position in a temporary file named after [name], in debug
  /// builds on desktop and mobile only.
  ///
  /// Use a different [name] for every presentation that runs in the same
  /// app. Reading and writing never fail: a missing or broken file reads as
  /// no position, and the memory is not used under `flutter test`.
  const factory PositionMemory.debugFile([String name]) =
      _DebugFilePositionMemory;

  /// Does not remember anything.
  static const PositionMemory none = _NoPositionMemory();

  /// The remembered position, or `null` when there is none.
  PresentationPosition? read();

  /// Remembers [position], replacing what was remembered before.
  void write(PresentationPosition position);
}

class _NoPositionMemory extends PositionMemory {
  const _NoPositionMemory();

  @override
  PresentationPosition? read() => null;

  @override
  void write(PresentationPosition position) {}
}

class _DebugFilePositionMemory extends PositionMemory {
  const _DebugFilePositionMemory([this.name = "presentation"]);

  final String name;

  String? get _path {
    if (!kDebugMode || kIsWeb) return null;
    if (hostEnvironment.containsKey("FLUTTER_TEST")) return null;
    final folder = temporaryFolder;
    return folder == null ? null : "$folder/presentor_$name.position";
  }

  @override
  PresentationPosition? read() {
    final path = _path;
    if (path == null) return null;
    final saved = readTextSync(path);
    return saved == null ? null : PresentationPosition.tryParse(saved);
  }

  @override
  void write(PresentationPosition position) {
    final path = _path;
    if (path == null) return;
    writeTextSync(path, "$position");
  }
}
