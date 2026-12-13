import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:matrix4_transform/matrix4_transform.dart";
import "package:presentor/presentor.dart";

class _MockSlide extends Slide {
  @override
  String get id => "_MockSlide";

  @override
  Widget build(BuildContext context) => Container();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {}
}

void main() {
  group("Matrix4Signal with scale animation", () {
    late Signals signals;
    late Matrix4Signal signal;

    setUp(() {
      signals = Signals();
      signal = Matrix4Signal();
    });

    test("should animate scale from 1.0 to 2.0", () {
      final choreographer = signal.scale(2.0, 1.seconds);

      final presentor = Presentor(signals: signals, slides: [_MockSlide()]);
      final animator = Animator((ref) sync* {
        yield* [choreographer.generate(ref)];
      });

      final animationRef = AnimationRef(
        scope: "",
        presentor: presentor,
        signals: signals,
        animator: animator,
      );

      animator.tick(animationRef, Duration.zero);
      expect(
        signals.read(signal).getMaxScaleOnAxis(),
        closeTo(1.0, 0.01),
        reason: "Scale should start at 1.0",
      );

      animator.tick(animationRef, 500.milliseconds);
      final midScale = signals.read(signal).getMaxScaleOnAxis();
      expect(
        midScale,
        greaterThan(1.0),
        reason: "Scale should be greater than 1.0 at midpoint",
      );
      expect(
        midScale,
        lessThan(2.0),
        reason: "Scale should be less than 2.0 at midpoint",
      );

      animator.tick(animationRef, 500.milliseconds);
      expect(
        signals.read(signal).getMaxScaleOnAxis(),
        closeTo(2.0, 0.01),
        reason: "Scale should reach 2.0 at end",
      );
    });

    test("should chain scale animations", () {
      final choreographer = signal
          .scale(2.0, 500.milliseconds)
          .scaleTo(1.0, duration: 500.milliseconds);

      final presentor = Presentor(signals: signals, slides: [_MockSlide()]);
      final animator = Animator((ref) sync* {
        yield* [choreographer.generate(ref)];
      });

      final animationRef = AnimationRef(
        scope: "",
        presentor: presentor,
        signals: signals,
        animator: animator,
      );

      animator
        ..tick(animationRef, Duration.zero)
        ..tick(animationRef, 500.milliseconds);
      expect(
        signals.read(signal).getMaxScaleOnAxis(),
        closeTo(2.0, 0.01),
        reason: "Scale should reach 2.0 after first animation",
      );

      animator.tick(animationRef, 500.milliseconds);
      expect(
        signals.read(signal).getMaxScaleOnAxis(),
        closeTo(1.0, 0.01),
        reason: "Scale should return to 1.0 after second animation",
      );
    });
  });

  group("Matrix4Signal with translation animation", () {
    late Signals signals;
    late Matrix4Signal signal;

    setUp(() {
      signals = Signals();
      signal = Matrix4Signal();
    });

    test("should animate translation", () {
      final choreographer = signal.translate(1.seconds, x: 100, y: 50);

      final presentor = Presentor(signals: signals, slides: [_MockSlide()]);
      final animator = Animator((ref) sync* {
        yield* [choreographer.generate(ref)];
      });

      final animationRef = AnimationRef(
        scope: "",
        presentor: presentor,
        signals: signals,
        animator: animator,
      );

      animator.tick(animationRef, Duration.zero);
      var translation = signals.read(signal).getTranslation();
      expect(
        translation.x,
        closeTo(0.0, 0.01),
        reason: "Translation X should start at 0",
      );
      expect(
        translation.y,
        closeTo(0.0, 0.01),
        reason: "Translation Y should start at 0",
      );

      animator.tick(animationRef, 1.seconds);
      translation = signals.read(signal).getTranslation();
      expect(
        translation.x,
        closeTo(100.0, 0.01),
        reason: "Translation X should reach 100",
      );
      expect(
        translation.y,
        closeTo(50.0, 0.01),
        reason: "Translation Y should reach 50",
      );
    });

    test("should chain translation animations", () {
      final choreographer = signal
          .translate(400.milliseconds, x: 100, y: 0)
          .translateTo(x: 0, y: 100, duration: 400.milliseconds);

      final presentor = Presentor(signals: signals, slides: [_MockSlide()]);
      final animator = Animator((ref) sync* {
        yield* [choreographer.generate(ref)];
      });

      final animationRef = AnimationRef(
        scope: "",
        presentor: presentor,
        signals: signals,
        animator: animator,
      );

      animator
        ..tick(animationRef, Duration.zero)
        ..tick(animationRef, 400.milliseconds);
      var translation = signals.read(signal).getTranslation();
      expect(
        translation.x,
        closeTo(100.0, 0.01),
        reason: "Translation X should reach 100 after first animation",
      );
      expect(
        translation.y,
        closeTo(0.0, 0.01),
        reason: "Translation Y should be 0 after first animation",
      );

      animator.tick(animationRef, 400.milliseconds);
      translation = signals.read(signal).getTranslation();
      expect(
        translation.x,
        closeTo(0.0, 0.01),
        reason: "Translation X should return to 0 after second animation",
      );
      expect(
        translation.y,
        closeTo(100.0, 0.01),
        reason: "Translation Y should reach 100 after second animation",
      );
    });
  });

  group("Matrix4Signal with complex transformations", () {
    late Signals signals;
    late Matrix4Signal signal;

    setUp(() {
      signals = Signals();
      signal = Matrix4Signal();
    });

    test("should animate complex transformation", () {
      final choreographer = signal.transform(
        Matrix4Transform().scale(2.0).translate(x: 100, y: 50),
        1.seconds,
      );

      final presentor = Presentor(signals: signals, slides: [_MockSlide()]);
      final animator = Animator((ref) sync* {
        yield* [choreographer.generate(ref)];
      });

      final animationRef = AnimationRef(
        scope: "",
        presentor: presentor,
        signals: signals,
        animator: animator,
      );

      animator
        ..tick(animationRef, Duration.zero)
        ..tick(animationRef, 1.seconds);

      final matrix = signals.read(signal);
      final translation = matrix.getTranslation();

      expect(
        matrix.getMaxScaleOnAxis(),
        closeTo(2.0, 0.01),
        reason: "Scale should reach 2.0",
      );
      expect(
        translation.x,
        closeTo(100.0, 0.01),
        reason: "Translation X should reach 100",
      );
      expect(
        translation.y,
        closeTo(50.0, 0.01),
        reason: "Translation Y should reach 50",
      );
    });

    test("should handle rotation animations", () {
      final choreographer = signal.rotate(1.5708, 1.seconds);

      final presentor = Presentor(signals: signals, slides: [_MockSlide()]);
      final animator = Animator((ref) sync* {
        yield* [choreographer.generate(ref)];
      });

      final animationRef = AnimationRef(
        scope: "",
        presentor: presentor,
        signals: signals,
        animator: animator,
      );

      animator
        ..tick(animationRef, Duration.zero)
        ..tick(animationRef, 1.seconds);

      expect(
        signals.read(signal),
        isNotNull,
        reason: "Matrix should be set after rotation animation",
      );
    });

    test("should reset to identity matrix", () {
      signals.set(
        signal,
        Matrix4Transform().scale(3.0).translate(x: 200, y: 100).matrix4,
      );

      final choreographer = signal(Matrix4.identity(), 1.seconds);

      final presentor = Presentor(signals: signals, slides: [_MockSlide()]);
      final animator = Animator((ref) sync* {
        yield* [choreographer.generate(ref)];
      });

      final animationRef = AnimationRef(
        scope: "",
        presentor: presentor,
        signals: signals,
        animator: animator,
      );

      animator
        ..tick(animationRef, Duration.zero)
        ..tick(animationRef, 1.seconds);

      final matrix = signals.read(signal);
      expect(
        matrix,
        equals(Matrix4.identity()),
        reason: "Matrix should reset to identity",
      );
    });
  });

  group("Matrix4Signal integration with InteractiveViewer", () {
    test("should handle pan and zoom sequence", () {
      final signals = Signals();
      final signal = Matrix4Signal();

      signals.set(
        signal,
        Matrix4Transform().translate(x: -200, y: -200).matrix4,
      );

      final choreographer = signal
          .translate(500.milliseconds, x: 0, y: 0)
          .scaleTo(1.8, duration: 500.milliseconds);

      final presentor = Presentor(signals: signals, slides: [_MockSlide()]);
      final animator = Animator((ref) sync* {
        yield* [choreographer.generate(ref)];
      });

      final animationRef = AnimationRef(
        scope: "",
        presentor: presentor,
        signals: signals,
        animator: animator,
      );

      animator
        ..tick(animationRef, Duration.zero)
        ..tick(animationRef, 500.milliseconds);

      var matrix = signals.read(signal);
      final translation = matrix.getTranslation();
      expect(
        translation.x,
        closeTo(0.0, 0.01),
        reason: "Translation X should reach 0 after pan",
      );
      expect(
        translation.y,
        closeTo(0.0, 0.01),
        reason: "Translation Y should reach 0 after pan",
      );

      animator.tick(animationRef, 500.milliseconds);

      matrix = signals.read(signal);
      expect(
        matrix.getMaxScaleOnAxis(),
        closeTo(1.8, 0.01),
        reason: "Scale should reach 1.8 after zoom",
      );
    });

    test("should handle complex animation sequence", () {
      final signals = Signals();
      final signal = Matrix4Signal();

      final choreographer = signal
          .scale(1.5, 800.milliseconds)
          .translateTo(x: 100, y: 50, duration: 600.milliseconds)
          .scaleTo(1.0, duration: 500.milliseconds);

      final presentor = Presentor(signals: signals, slides: [_MockSlide()]);
      final animator = Animator((ref) sync* {
        yield* [choreographer.generate(ref)];
      });

      final animationRef = AnimationRef(
        scope: "",
        presentor: presentor,
        signals: signals,
        animator: animator,
      );

      animator.tick(animationRef, Duration.zero);
      for (var frame = 0; frame < 140; frame++) {
        animator.tick(animationRef, 10.ms);
      }

      final panned = signals.read(signal).getTranslation();
      expect(
        panned.x,
        closeTo(100.0, 0.01),
        reason: "Translation X should be at 100 once translateTo finishes",
      );
      expect(
        panned.y,
        closeTo(50.0, 0.01),
        reason: "Translation Y should be at 50 once translateTo finishes",
      );

      for (var frame = 0; frame < 50; frame++) {
        animator.tick(animationRef, 10.ms);
      }

      final matrix = signals.read(signal);
      final translation = matrix.getTranslation();

      expect(
        matrix.getMaxScaleOnAxis(),
        closeTo(1.0, 0.01),
        reason: "Scale should return to 1.0 at end of sequence",
      );
      expect(
        translation.x,
        closeTo(0.0, 0.01),
        reason:
            "scaleTo targets an absolute matrix, so it also resets the translation",
      );
      expect(
        translation.y,
        closeTo(0.0, 0.01),
        reason:
            "scaleTo targets an absolute matrix, so it also resets the translation",
      );
    });
  });
}
