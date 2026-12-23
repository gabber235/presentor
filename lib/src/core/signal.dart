import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Gives the starting value of a signal.
typedef ValueFetcher<T> = T Function();

/// Builds the debug label of a signal that belongs to a labelled parent.
///
/// Returns `null` when [parent] has no label, so unlabeled parents do not
/// produce labels such as `"null_opacity"`.
String? childDebugLabel(String? parent, String suffix) {
  if (parent == null) return null;
  return "${parent}_$suffix";
}

/// Creates [count] values with [create], labelling each one after [label]
/// and its index: `"card_0"`, `"card_1"` and so on.
///
/// The labels within one list are always unique. Without a [label] the
/// values get no label either. The `list` methods of the signal types, such
/// as [Signal.list] and `TransitionProperties.hiddenList`, are built on this.
List<T> labeledList<T>(
  int count,
  T Function(int index, String? label) create, {
  String? label,
}) => List.generate(
  count,
  (index) => create(index, childDebugLabel(label, "$index")),
);

/// A Signal is a composable, animatable property identifier.
///
/// Signals are the core reactive building blocks of the Presentor framework.
/// Unlike traditional state management where entire objects must be updated,
/// signals allow for fine-grained animation and updates of individual properties
/// without affecting other parts of your data structure.
///
/// Key benefits of Signals:
/// - **Composability**: Animation logic can be reused across any signal of the same type,
///   regardless of where it appears in your object hierarchy.
/// - **Modularity**: Animation logic can be defined once and applied consistently to any
///   matching signal type anywhere in your application.
/// - **Reusability**: Define animation patterns (like bounces, fades, slides)
///   once and apply them to any appropriate signal.
///
/// Importantly, a Signal itself doesn't store any value - it's just an identifier.
/// The actual value is stored in the [Signals] registry. This separation allows
/// for centralized state management while maintaining type safety.
///
/// Example:
/// ```dart
/// // Define a signal (it only needs to know how to create its default value)
/// final opacity = Signal<double>(() => 1.0);
///
/// // Use in animation
/// yield* ref(opacity(0.0, 500.ms).to(1.0));
///
/// // Use in UI
/// SignaledOpacity(signal: opacity, child: myWidget)
/// ```
class Signal<T> {
  /// Creates a signal with a dynamic value generator.
  /// This is useful when the value depends on runtime conditions.
  factory Signal(ValueFetcher<T> valueGetter, {String? debugLabel}) =>
      Signal.constant(valueGetter(), debugLabel: debugLabel);

  /// Creates a signal with a constant value.
  factory Signal.constant(T value, {String? debugLabel}) => Signal.internal(
    () => ConstantSignalData<T>(value, debugLabel: debugLabel),
    debugLabel: debugLabel,
  );

  /// Creates a signal from a factory of its data; the named constructors are easier to use.
  const Signal.internal(this.dataFactory, {this.debugLabel, Signal<T>? origin})
    : _origin = origin;

  /// Creates a signal that derives its value from other signals.
  factory Signal.derived(
    T Function(DerivedSignals) derive, {
    required T initialValue,
    String? debugLabel,
  }) => Signal.internal(
    () => DerivedSignalData<T>(derive, initialValue, debugLabel: debugLabel),
    debugLabel: debugLabel,
  );

  /// Creates a signal that computes its value on every tick.
  factory Signal.computed(
    T Function(DerivedSignals signals, T old) compute, {
    required T initialValue,
    String? debugLabel,
    Duration debounceTime = Duration.zero,
  }) => Signal.internal(
    () => ComputedSignalData<T>(
      compute,
      initialValue,
      debugLabel: debugLabel,
      debounceTime: debounceTime,
    ),
    debugLabel: debugLabel,
  );

  /// Creates [count] signals whose default value is `value(index)`, labelled
  /// `"${label}_$index"`.
  ///
  /// ```dart
  /// final digits = Signal.list(4, (_) => 0, label: "digit");
  /// ```
  static List<Signal<T>> list<T>(
    int count,
    T Function(int index) value, {
    String? label,
  }) => labeledList(
    count,
    (index, label) => Signal.constant(value(index), debugLabel: label),
    label: label,
  );

  /// Factory function to create SignalData for this signal.
  final SignalData<T> Function() dataFactory;

  /// The data this signal starts with in [signals]: what [dataFactory]
  /// makes, unless a kind of signal starts from something the signals were
  /// given, as a [Knob] does. Read it through [Signals.initialData].
  @protected
  SignalData<T> startIn(Signals signals) => dataFactory();

  /// Optional debug label to help distinguish signals during development
  final String? debugLabel;

  final Signal<T>? _origin;

  /// The signal that identifies the state of this signal.
  ///
  /// Copies created by [fillinDebugLabel] keep the identity of the signal they
  /// were created from, so they read and animate the same value.
  Signal<T> get identity => _origin ?? this;

  /// Returns this signal with [label] as its debug label.
  ///
  /// The result is equal to this signal and shares its state; only the label
  /// differs. Returns this signal unchanged when [label] is `null`, or when it
  /// already has a label and [force] is false.
  Signal<T> fillinDebugLabel(String? label, {bool force = false}) {
    if (label == null || (debugLabel != null && !force)) return this;
    return Signal.internal(dataFactory, debugLabel: label, origin: identity);
  }

  @override
  bool operator ==(Object other) =>
      other is Signal && identical(identity, other.identity);

  @override
  int get hashCode => identityHashCode(identity);

  /// Shorthand to create a signal tween choreographer for this signal.
  ///
  /// This allows the elegant syntax:
  /// ```dart
  /// opacity(0.5, 1.seconds)
  /// ```
  ///
  /// Which creates a choreographer that, when executed, will animate this signal
  /// from its current value to 0.5 over 1 second.
  ///
  /// Without a [builder] the tween is picked from the value type with
  /// [defaultTween], so `int`, `Color`, `Offset` and similar signals animate
  /// without extra setup.
  SignalTweenChoreographer<T> call(
    T to,
    Duration duration, {
    T? from,
    Curve curve = Curves.easeInOutCubic,
    Tween<T> Function(T from, T to)? builder,
  }) {
    return SignalTweenChoreographer.constant(
      signal: this,
      begin: from,
      end: to,
      duration: duration,
      curve: curve,
      builder: builder,
    );
  }

  /// Creates a choreographer that sets this signal to [value] at once.
  ///
  /// Unlike [AnimationRef.set], which runs while the animation script is
  /// read, this is a step that can be placed inside `ref.all`, `ref.stagger`
  /// or a delay. Because it is part of the animation it is replayed exactly
  /// when going back a stage. Several sets in a `ref.stagger` give timed
  /// steps:
  ///
  /// ```dart
  /// yield* ref.stagger([digit1.set(2), digit2.set(5)], stagger: 100.ms);
  /// ```
  SignalTweenChoreographer<T> set(T value) => SignalTweenChoreographer.constant(
    signal: this,
    end: value,
    duration: Duration.zero,
    builder: (_, end) => ConstantTween(end),
  );
}

/// The base class for storing signal values.
///
/// This abstraction allows for different types of signal data storage
/// strategies while maintaining a consistent interface.
sealed class SignalData<T> {
  const SignalData({this.debugLabel});

  /// The current value.
  T get value;

  /// Returns an independent copy of this data.
  ///
  /// Snapshots store copies so that later updates of the live registry do not
  /// change them.
  SignalData<T> copy();

  /// Optional debug label to help distinguish signals during development
  final String? debugLabel;

  @override
  String toString() {
    final label = debugLabel != null ? ' "$debugLabel"' : "";
    return "$runtimeType($value$label)";
  }
}

/// Simple signal data that directly stores a constant value.
class ConstantSignalData<T> extends SignalData<T> {
  /// Creates data that holds [value].
  const ConstantSignalData(this.value, {super.debugLabel});
  @override
  final T value;

  @override
  ConstantSignalData<T> copy() => this;
}

/// Signal data that derives its value from other signals.
class DerivedSignalData<T> extends SignalData<T> {
  /// Creates data that follows [derive], starting at [initialValue].
  DerivedSignalData(this.derive, T initialValue, {super.debugLabel})
    : value = initialValue;

  /// Works out the value from other signals.
  final T Function(DerivedSignals) derive;

  @override
  T value;

  /// The signals [derive] read last time, whose changes make it run again.
  Set<Signal> dependencies = <Signal>{};

  @override
  DerivedSignalData<T> copy() =>
      DerivedSignalData<T>(derive, value, debugLabel: debugLabel)
        ..dependencies = {...dependencies};

  /// Runs [derive] again and stores the new value, reporting which signals it now reads.
  ComputeResult<T> recompute(Signals signals) {
    final derivedSignals = DerivedSignals(signals: signals);

    final value = derive(derivedSignals);
    this.value = value;

    final additionalDependencies = derivedSignals.dependencies.difference(
      dependencies,
    );

    final removedDependencies = dependencies.difference(
      derivedSignals.dependencies,
    );

    dependencies = derivedSignals.dependencies;

    return ComputeResult(
      value,
      dependencies: derivedSignals.dependencies,
      additionalDependencies: additionalDependencies,
      removedDependencies: removedDependencies,
    );
  }
}

/// Signal data that computes its value from other signals on every tick.
///
/// Unlike [DerivedSignalData] which only recomputes when dependencies change,
/// [ComputedSignalData] will recalculate its value on every tick, allowing
/// for time-based or other dynamic computations.
///
/// Optionally supports debouncing to limit how frequently the computation runs.
class ComputedSignalData<T> extends SignalData<T> {
  /// Creates data that runs [compute] every tick, starting at [initialValue].
  ComputedSignalData(
    this.compute,
    T initialValue, {
    super.debugLabel,
    this.debounceTime = Duration.zero,
  }) : value = initialValue;

  /// Works out the value from other signals and the old value.
  final T Function(DerivedSignals signals, T old) compute;

  /// The least time between two runs of [compute]; zero runs it every tick.
  final Duration debounceTime;

  @override
  T value;

  /// The signals [compute] read last time.
  Set<Signal> dependencies = <Signal>{};

  /// The time since [compute] last ran, for the debounce.
  Duration elapsed = Duration.zero;

  @override
  ComputedSignalData<T> copy() =>
      ComputedSignalData<T>(
          compute,
          value,
          debugLabel: debugLabel,
          debounceTime: debounceTime,
        )
        ..dependencies = {...dependencies}
        ..elapsed = elapsed;

  /// Runs [compute] again when [debounceTime] has passed since the last run, or at once with [force].
  ComputeResult<T> recompute(
    Signals signals, {
    Duration? delta,
    bool force = false,
  }) {
    assert(
      delta != null || force,
      "Delta duration must be provided unless force is true",
    );
    if (delta != null) {
      elapsed += delta;
    }

    if (elapsed < debounceTime && !force && debounceTime.inMilliseconds > 0) {
      return ComputeResult(
        value,
        dependencies: dependencies,
        additionalDependencies: <Signal>{},
        removedDependencies: <Signal>{},
      );
    }
    elapsed = Duration.zero;

    final derivedSignals = DerivedSignals(signals: signals);

    final newValue = compute(derivedSignals, value);
    value = newValue;

    final additionalDependencies = derivedSignals.dependencies.difference(
      dependencies,
    );

    final removedDependencies = dependencies.difference(
      derivedSignals.dependencies,
    );

    dependencies = derivedSignals.dependencies;

    return ComputeResult(
      newValue,
      dependencies: derivedSignals.dependencies,
      additionalDependencies: additionalDependencies,
      removedDependencies: removedDependencies,
    );
  }
}

/// The outcome of working out a derived or computed signal: its value and which signals it read.
class ComputeResult<T> {
  /// Creates the outcome of a computation that gave [value].
  ComputeResult(
    this.value, {
    required this.dependencies,
    required this.additionalDependencies,
    required this.removedDependencies,
  });

  /// Every signal the computation read.
  final Set<Signal> dependencies;

  /// The signals it read now that it did not read before.
  final Set<Signal> additionalDependencies;

  /// The signals it read before that it no longer reads.
  final Set<Signal> removedDependencies;

  /// The value it worked out.
  final T value;
}

/// What a derived or computed signal reads other signals through, so it knows which ones it depends on.
class DerivedSignals {
  /// Creates a reader over [signals].
  DerivedSignals({required Signals signals}) : _signals = signals;

  /// The signals read so far.
  final Set<Signal> dependencies = <Signal>{};
  final Signals _signals;

  /// The value of [signal], which also becomes a dependency.
  T read<T>(Signal<T> signal) {
    dependencies.add(signal);
    return _signals.read<T>(signal);
  }
}

/// The central registry and manager for all signal values and subscriptions.
///
/// While [Signal] objects are identifiers, the [Signals] class is responsible for:
/// - Storing the current value of each signal
/// - Notifying subscribers when values change
/// - Providing methods to read and update signal values
/// - Managing subscriptions to signal changes
///
/// This centralized approach allows for:
/// - Efficient state snapshots and restoration
/// - Consistent value access throughout the application
/// - Fine-grained control over when and how subscribers are notified
///
/// The [Signals] class is typically instantiated once per presentation
/// and is accessible via [AnimationRef.signals].
class Signals {
  /// Signals with no values yet, in which every [Knob], stage, beat and
  /// mark that [overrides] names has the value it gives instead of the one
  /// of its code.
  Signals({this.overrides = Overrides.none});

  /// The values from outside the code the deck plays these signals with:
  /// its knobs and the times of its stages, beats and marks, by key.
  final Overrides overrides;

  final Map<Signal, SignalData> _signals = {};

  /// The signals whose data is a [ComputedSignalData], which every [tick]
  /// recomputes, in the order they got it.
  final Set<Signal> _computed = {};

  /// Every clock these signals hold, which a [tick] runs on at its speed.
  final Set<ClockSignal> _clocks = {};

  /// Whether a clock runs: its speed is not 0, so the next [tick] changes
  /// its time whether or not anyone watches it.
  bool get hasRunningClocks => _clocks.any((clock) => read(clock.speed) != 0);

  /// Notes the clock [signal] is or is the speed of, when it is new here.
  void _noteClock(Signal signal) {
    switch (signal.identity) {
      case final ClockSignal clock:
        _clocks.add(clock);
      case final ClockSpeedSignal speed:
        _clocks.add(speed.clock);
    }
  }

  /// How often these signals changed: it grows with every write to a signal
  /// and every new value a computed signal gets, and never otherwise.
  ///
  /// Whoever acts on what the signals hold, such as an animation that waits
  /// for them to get somewhere, compares it with the number it saw last to
  /// know whether there is anything new to look at.
  int get revision => _revision;
  int _revision = 0;

  final Map<Signal, Set<Signal>> _dependents = {};
  final Map<Signal, List<SignalSubscription>> _subscriptions = {};
  final _activity = _Activity();

  /// Notifies its listeners whenever a signal is written or starts being
  /// watched, so whoever ticks these signals can start again after resting.
  ///
  /// Recomputing a signal during a [tick] does not count.
  Listenable get activity => _activity;

  /// Whether a computed signal is watched, directly or through a signal
  /// derived from it, so it changes from one [tick] to the next while
  /// someone looks at it.
  bool get hasWatchedComputedSignals {
    for (final MapEntry(key: signal, value: data) in _signals.entries) {
      if (data is! ComputedSignalData) continue;
      if (_isWatched(signal, {signal})) return true;
    }
    return false;
  }

  bool _isWatched(Signal signal, Set<Signal> seen) {
    if (_subscriptions.containsKey(signal)) return true;
    for (final dependent in _dependents[signal] ?? const <Signal>{}) {
      if (seen.add(dependent) && _isWatched(dependent, seen)) return true;
    }
    return false;
  }

  /// Gets the SignalData for a signal, initializing it with the default value if needed.
  SignalData<T> signalData<T>(Signal<T> signal) {
    final known = _signals[signal];
    if (known != null) return _typed(signal, known);

    final data = _signals[signal] = initialData(signal);
    if (data is ComputedSignalData) _computed.add(signal);
    _noteClock(signal);
    switch (data) {
      case ConstantSignalData():
        break;
      case DerivedSignalData():
        final result = data.recompute(this);
        for (final dependentSignal in result.dependencies) {
          _dependents
              .putIfAbsent(dependentSignal, () => <Signal>{})
              .add(signal);
        }
      case ComputedSignalData():
        final result = data.recompute(this, force: true);
        for (final dependentSignal in result.dependencies) {
          _dependents
              .putIfAbsent(dependentSignal, () => <Signal>{})
              .add(signal);
        }
    }

    return _typed(signal, data);
  }

  static SignalData<T> _typed<T>(Signal<T> signal, SignalData data) {
    if (data is SignalData<T>) return data;
    throw StateError("Signal ${signal.runtimeType} is not of type `$T`: $data");
  }

  void _notifySubscribers(Signal signal, Object? oldValue, Object? newValue) {
    final subscriptions = _subscriptions[signal];
    if (subscriptions == null) return;
    for (final subscription in subscriptions.toList()) {
      subscription(oldValue, newValue);
    }
  }

  /// Notifies all relevant subscribers about a signal value change.
  void _notifyListeners<T>(Signal<T> signal, T oldValue, T newValue) {
    _notifySubscribers(signal, oldValue, newValue);

    final dependents = _dependents[signal];
    if (dependents == null || dependents.isEmpty) return;
    for (final dependency in dependents.toList()) {
      if (!dependents.contains(dependency)) continue;
      final data = signalData(dependency);

      switch (data) {
        case ConstantSignalData():
          throw StateError(
            "A dependent data cannot be a constant. Something went wrong with the cleanup",
          );
        case DerivedSignalData(value: final oldValue):
          final result = data.recompute(this);
          _follow(dependency, result);
          _notifyListeners(dependency, oldValue, result.value);
        case ComputedSignalData(value: final oldValue):
          final result = data.recompute(this, force: true);
          _follow(dependency, result);
          _notifyListeners(dependency, oldValue, result.value);
      }
    }
  }

  /// Has [signal] follow the signals it read in [result] and no others, since
  /// what it reads can depend on what it finds.
  void _follow(Signal signal, ComputeResult<Object?> result) {
    for (final dependency in result.removedDependencies) {
      _dependents[dependency]?.remove(signal);
    }
    for (final dependency in result.additionalDependencies) {
      _dependents.putIfAbsent(dependency, () => <Signal>{}).add(signal);
    }
  }

  /// Sets a signal's data with the provided SignalData implementation.
  /// This is a low-level method; most code should use [set] instead.
  void setSignalData<T>(
    Signal<T> signal,
    SignalData<T> newData, {
    bool notify = true,
  }) {
    final oldData = signalData(signal);

    switch (oldData) {
      case ConstantSignalData():
        break;
      case DerivedSignalData(dependencies: final dependencies):
        for (final dependentSignal in dependencies) {
          _dependents[dependentSignal]?.remove(signal);
        }
      case ComputedSignalData(dependencies: final dependencies):
        for (final dependentSignal in dependencies) {
          _dependents[dependentSignal]?.remove(signal);
        }
    }

    _signals[signal] = newData;
    _revision++;
    if (newData is ComputedSignalData) {
      _computed.add(signal);
    } else {
      _computed.remove(signal);
    }

    switch (newData) {
      case ConstantSignalData():
        break;
      case DerivedSignalData():
        final result = newData.recompute(this);
        for (final dependentSignal in result.dependencies) {
          _dependents
              .putIfAbsent(dependentSignal, () => <Signal>{})
              .add(signal);
        }
      case ComputedSignalData():
        final result = newData.recompute(this, force: true);
        for (final dependentSignal in result.dependencies) {
          _dependents
              .putIfAbsent(dependentSignal, () => <Signal>{})
              .add(signal);
        }
    }

    if (notify) {
      _notifyListeners(signal, oldData.value, newData.value);
    }
    _activity.notify();
  }

  /// Reads the current value of a signal.
  /// If the signal has not been set before, it will be initialized with its default value.
  T read<T>(Signal<T> signal) => signalData(signal).value;

  /// Creates a subscription to changes in a signal's value.
  /// Returns a [SignalSubscription] that can be used to cancel the subscription.
  ///
  /// The callback receives both the old and new values, allowing for transition effects.
  SignalSubscription<T> listen<T>(
    Signal<T> signal,
    void Function(T, T) callback,
  ) {
    final subscription = SignalSubscription<T>(signal, callback, this);
    _subscriptions.putIfAbsent(signal, () => []).add(subscription);
    _activity.notify();

    return subscription;
  }

  /// Sets a signal to a specific value.
  /// This will notify any subscribers to the signal about the change.
  void set<T>(Signal<T> signal, T value) => setSignalData(
    signal,
    ConstantSignalData(value, debugLabel: signal.debugLabel),
  );

  /// Derives a signal from other signals.
  T derive<T>(Signal<T> signal, T Function(DerivedSignals) derive) {
    final initialValue = initialData(signal).value;

    final data = DerivedSignalData<T>(
      derive,
      initialValue,
      debugLabel: signal.debugLabel,
    );
    setSignalData(signal, data);
    return read(signal);
  }

  /// Creates a computed signal that recalculates its value on every tick.
  ///
  /// Optionally accepts a [debounceTime] parameter to limit how frequently
  /// the computation runs. If provided, the signal will only recompute after
  /// the specified duration has elapsed since the last computation.
  ///
  /// By default, computed signals recompute on every tick.
  T compute<T>(
    Signal<T> signal,
    T Function(DerivedSignals signals, T old) compute, {
    Duration debounceTime = Duration.zero,
  }) {
    final initialValue = initialData(signal).value;

    final data = ComputedSignalData<T>(
      compute,
      initialValue,
      debugLabel: signal.debugLabel,
      debounceTime: debounceTime,
    );
    setSignalData(signal, data);
    return read(signal);
  }

  /// Plays the signals on by [delta]: runs every [ClockSignal] on at its
  /// speed and recalculates all computed signals.
  ///
  /// Whatever plays an animation calls it with the time of every tick, so
  /// the signals keep time with it, live and headless.
  void tick([Duration delta = Duration.zero]) {
    if (delta > Duration.zero) {
      final seconds = delta.inMicroseconds / Duration.microsecondsPerSecond;
      for (final clock in _clocks.toList()) {
        final speed = read(clock.speed);
        if (speed != 0) set(clock, read(clock) + speed * seconds);
      }
    }
    for (final signal in _computed.toList()) {
      final data = _signals[signal];
      if (data is ComputedSignalData) {
        _recomputeComputedSignal(signal, data, delta);
      }
    }
  }

  /// Helper method to recompute a computed signal with proper type safety
  void _recomputeComputedSignal<T>(
    Signal<T> signal,
    ComputedSignalData<T> data,
    Duration delta,
  ) {
    final oldValue = data.value;
    final result = data.recompute(this, delta: delta);
    _follow(signal, result);
    final newValue = result.value;

    if (oldValue != newValue) {
      _revision++;
      _notifyListeners(signal, oldValue, newValue);
    }
  }

  /// Updates a signal by applying a function to its current value.
  /// This is useful for transformations like:
  /// ```dart
  /// signals.update(counter, (n) => n + 1);
  /// ```
  void update<T>(Signal<T> signal, T Function(T) update) {
    final value = signalData(signal).value;

    setSignalData(
      signal,
      ConstantSignalData(update(value), debugLabel: signal.debugLabel),
    );
  }

  /// Restores the registry to [data], resetting all other signals to their
  /// default values.
  ///
  /// This is primarily used when restoring from a snapshot or rewinding
  /// animations. The registry receives copies of [data], so restoring the same
  /// snapshot again always gives the same state. Derived and computed values
  /// are restored as they were captured instead of being recomputed, and
  /// subscribers are notified once the whole state has been restored.
  void patchAll(Map<Signal, SignalData> data) {
    final previous = Map.of(_signals);

    _revision++;
    _signals
      ..clear()
      ..addAll(data.map((signal, value) => MapEntry(signal, value.copy())));

    _dependents.clear();
    _computed.clear();
    _clocks.clear();
    for (final MapEntry(key: signal, value: value) in _signals.entries) {
      if (value is ComputedSignalData) _computed.add(signal);
      _noteClock(signal);
      final dependencies = switch (value) {
        ConstantSignalData() => const <Signal>{},
        DerivedSignalData(:final dependencies) => dependencies,
        ComputedSignalData(:final dependencies) => dependencies,
      };
      for (final dependency in dependencies) {
        _dependents.putIfAbsent(dependency, () => <Signal>{}).add(signal);
      }
    }

    // A watched signal changes when [data] holds another value, also when it
    // had none before and stood at its initial value.
    for (final signal in [..._subscriptions.keys]) {
      final oldData = previous[signal];
      if (oldData == null && !_signals.containsKey(signal)) continue;
      final oldValue = oldData == null
          ? initialData(signal).value
          : oldData.value;
      final newValue = read(signal);
      if (newValue == oldValue) continue;
      _notifySubscribers(signal, oldValue, newValue);
    }
    _activity.notify();
  }

  /// The number of active subscriptions, exposed so tests can detect leaks.
  @visibleForTesting
  int get subscriptionCount =>
      _subscriptions.values.fold(0, (count, list) => count + list.length);

  /// Removes a subscription from the registry.
  void cancelSubscription<T>(SignalSubscription<T> subscription) {
    final signal = subscription.signal;
    final subscriptions = _subscriptions[signal];
    if (subscriptions == null || !subscriptions.remove(subscription)) return;
    if (subscriptions.isEmpty) _subscriptions.remove(signal);
  }

  /// The data [signal] starts with in these signals: its default, or for a
  /// [Knob] named in [overrides], the value it was given.
  // The signal decides, so every reader agrees on where a signal starts.
  SignalData<T> initialData<T>(Signal<T> signal) =>
      signal.identity.startIn(this);

  /// Every [Knob] that has a value in these signals, which is every knob
  /// that was read, in the order they were first read.
  List<KnobSetting> get knobSettings => [
    for (final MapEntry(key: signal, value: data) in _signals.entries)
      if (signal.identity case final Knob<Object?> knob)
        KnobSetting(knob.name, data.value, knob.fallback),
  ];

  /// The current value of every signal that has one, for debugging tools
  /// such as the [DebugHud].
  Map<Signal, Object?> get debugValues => {
    for (final MapEntry(key: signal, value: data) in _signals.entries)
      signal: data.value,
  };

  /// Creates a copy of the current signal values.
  ///
  /// This is used for creating snapshots that can be restored later,
  /// particularly for animation rewinding functionality.
  Map<Signal, SignalData> clone() {
    return _signals.map((signal, value) => MapEntry(signal, value.copy()));
  }
}

/// Represents a subscription to changes in a signal's value.
///
/// This class links a signal with a callback that should be executed
/// when the signal's value changes. It also provides a method to cancel
/// the subscription.
class SignalSubscription<T> {
  /// Creates a subscription that calls [callback] when [signal] changes in [signals].
  SignalSubscription(this.signal, this.callback, this.signals);

  /// The signal listened to.
  final Signal<T> signal;

  /// Called with the old and the new value on every change.
  final void Function(T, T) callback;

  /// The registry the subscription lives in.
  final Signals signals;

  /// Cancels this subscription, preventing further callbacks from occurring.
  void cancel() {
    signals.cancelSubscription(this);
  }

  /// Calls [callback] with [oldValue] and [newValue].
  void call(dynamic oldValue, dynamic newValue) {
    callback(oldValue as T, newValue as T);
  }
}

class _Activity extends ChangeNotifier {
  void notify() {
    if (hasListeners) notifyListeners();
  }
}
