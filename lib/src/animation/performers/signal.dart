import "package:presentor/src/animation/animator.dart";
import "package:presentor/src/core/signal.dart";

/// A single step that gives [signal] new data, such as a fixed value or a link to other signals.
class SignalFrame<T> extends FramePerformer {
  /// Creates a step that gives [signal] the data [signalData], at the moment [at] when known.
  SignalFrame(this.signal, this.signalData, {this.at});

  /// Creates a step that sets [signal] to [value].
  factory SignalFrame.constant(Signal<T> signal, T value, {Duration? at}) {
    return SignalFrame(signal, ConstantSignalData(value), at: at);
  }

  /// The signal that changes.
  final Signal<T> signal;

  /// The data the signal gets.
  final SignalData<T> signalData;

  @override
  final Duration? at;

  /// The value the signal has after this step.
  T get value => signalData.value;

  @override
  void apply(AnimationRef ref) {
    ref.signals.setSignalData(signal, signalData);
  }
}
