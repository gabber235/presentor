import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/engine.dart";
import "package:presentor/presentor.dart";

class MockSlide extends Slide {
  @override
  String get id => "MockSlide";

  @override
  Widget build(BuildContext context) => Container();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {}
}

/// A slide that plays [generator] over [page].
class ScriptedSlide extends Slide {
  const ScriptedSlide(
    this.generator, {
    this.id = "ScriptedSlide",
    this.page = const SizedBox(),
    this.hasFooter = true,
    Turn Function(AnimationRef ref)? turn,
  }) : _turn = turn;

  final ScriptGenerator generator;

  @override
  final String id;

  /// What the slide draws, or `null` for an empty page under the actors.
  final Widget? page;

  @override
  final bool hasFooter;

  final Turn Function(AnimationRef ref)? _turn;

  @override
  Widget? build(BuildContext context) => page;

  @override
  Turn turn(AnimationRef ref) => _turn?.call(ref) ?? super.turn(ref);

  @override
  Iterable<Script> script(AnimationRef ref) => generator(ref);
}

/// A slide that brings nothing on stage: no page of its own and no footer.
class BareSlide extends Slide {
  @override
  String get id => "BareSlide";

  @override
  bool get hasFooter => false;

  @override
  Iterable<Script> script(AnimationRef ref) sync* {}
}

/// Provides [signals] to [child] the way a [Presentation] does.
Widget presentationHarness(Signals signals, Widget child) => PresentationData(
  presentor: Presentor(signals: signals, slides: [BareSlide()]),
  signals: signals,
  child: Directionality(textDirection: TextDirection.ltr, child: child),
);

/// Runs an animation script outside of a widget tree.
class AnimationHarness {
  factory AnimationHarness(
    ScriptGenerator animation, {
    Overrides overrides = Overrides.none,
  }) {
    final signals = Signals(overrides: overrides);
    final animator = Animator(animation);
    return AnimationHarness._(
      signals,
      animator,
      animator.refIn(Presentor(signals: signals, slides: [BareSlide()])),
    );
  }

  AnimationHarness._(this.signals, this.animator, this.ref);

  final Signals signals;
  final Animator animator;
  final AnimationRef ref;

  T read<T>(Signal<T> signal) => signals.read(signal);

  AnimatorResult tick([Duration delta = Duration.zero]) =>
      animator.tick(ref, delta);

  /// Ticks in [frame] sized steps until [total] has passed.
  AnimatorResult run(
    Duration total, {
    Duration frame = const Duration(milliseconds: 10),
  }) {
    var result = tick();
    var remaining = total;
    while (remaining > Duration.zero) {
      final step = remaining < frame ? remaining : frame;
      result = tick(step);
      remaining -= step;
    }
    return result;
  }

  /// Ticks a frame at a time on the frame grid ([FrameTime.frameAfter]),
  /// as a presentation at 60 frames a second does, until [total] has
  /// passed.
  AnimatorResult playFrames(Duration total) {
    var result = tick();
    var time = Duration.zero;
    while (time < total) {
      final next = time.frameAfter;
      final end = next < total ? next : total;
      result = tick(end - time);
      time = end;
    }
    return result;
  }
}

/// A script that counts how often it was played.
class CountingScript extends ContextScript {
  int played = 0;

  @override
  Script resolve(AnimationRef ref) {
    played++;
    return nothing;
  }
}

/// Sets [signal] to [value] and takes one frame.
Script frameOf<T>(Signal<T> signal, T value) =>
    [signal.set(value), nextFrame].sequence();

/// Finders for widgets of package:material_ui, which flutter_test's own
/// finders do not match because they look for the SDK's Material widgets.
extension MaterialUiFinders on CommonFinders {
  /// Finds the material_ui [Tooltip] with [message].
  Finder tooltip(String message) => byWidgetPredicate(
    (widget) => widget is Tooltip && widget.message == message,
    description: 'Tooltip "$message"',
  );
}
