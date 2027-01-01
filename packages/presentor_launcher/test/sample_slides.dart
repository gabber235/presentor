import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Shows [text] at its one stage.
class TextSlide extends Slide {
  const TextSlide(this.text) : id = text;

  @override
  final String id;

  final String text;

  @override
  Widget build(BuildContext context) => Center(child: Text(text));

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {});
  }
}

/// Cannot be built.
class BrokenSlide extends Slide {
  const BrokenSlide();

  @override
  String get id => "_BrokenSlide";

  @override
  Widget build(BuildContext context) => throw const FormatException("broken");

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {});
  }
}

final _step = Signal.constant("unset", debugLabel: "step label");

/// Shows "one", "two" and "three" at its three stages, and "unset" before
/// its animation runs.
class ThreeStageSlide extends Slide {
  const ThreeStageSlide();

  @override
  String get id => "_ThreeStageSlide";

  @override
  Widget build(BuildContext context) => Center(child: SignaledText(_step));

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    for (final label in ["one", "two", "three"]) {
      yield ref.stage(label, (ref) sync* {
        ref.set(_step, label);
      });
    }
  }
}
