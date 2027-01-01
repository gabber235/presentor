import "package:collection/collection.dart" show DeepCollectionEquality;
import "package:flutter/foundation.dart" show setEquals;
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Gives the starting value of a signal.
typedef ValueFetcher<T> = T Function();

/// Reads the current value of any signal.
typedef SignalReader = T Function<T>(Signal<T> signal);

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
/// yield opacity(0.0, 500.ms).to(1.0);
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

  /// The data in which this signal holds [value].
  SignalData<T> dataOf(T value) =>
      ConstantSignalData<T>(value, debugLabel: debugLabel);

  /// A rule that gives this signal the value [value] works out, for as long
  /// as it is attached.
  ///
  /// A script holds it with `script.withBinding(...)`. The signal keeps its
  /// own value underneath, which shows again once the rule is gone. The rule
  /// has to be a pure function of what it reads, and it cannot read this
  /// signal itself.
  ///
  /// ```dart
  /// final theme = music.bind((read) => read(score) >= 10 ? victory : quiz);
  /// ```
  Binding<T> bind(T Function(SignalReader read) value, {int priority = 0}) =>
      Binding<T>(this, value, priority: priority);

  @override
  bool operator ==(Object other) =>
      other is Signal && identical(identity, other.identity);

  @override
  int get hashCode => identityHashCode(identity);

  /// Moves this signal to [to] over [duration], starting at [from] or its
  /// value when the move begins. Chain further moves with [TweenChain.to].
  ///
  /// Without a [builder], [defaultTween] chooses how to interpolate the values.
  TweenScript<T> call(
    T to,
    Duration duration, {
    T? from,
    Curve curve = Curves.easeInOutCubic,
    TweenBuilder<T>? builder,
  }) => TweenScript<T>.derived(
    signal: this,
    end: (_) => to,
    duration: duration,
    begin: from == null ? null : (_) => from,
    curve: curve,
    builder: builder,
  );

  /// Moves this signal to [to] over [duration] out of whatever move it is
  /// still in, at the speed it has: the old move plays on underneath while
  /// this one takes over.
  ///
  /// When next is pressed while it is under way, the show goes straight on to
  /// the next stage and everything that moves then plays on to its end beside
  /// it, so the picture never stops or jumps. Use it for a move that several
  /// stages share, such as that of a camera.
  ///
  /// ```dart
  /// yield position.flow(overview, 2.seconds);
  /// ```
  TweenScript<T> flow(
    T to,
    Duration duration, {
    Curve curve = const FlowCurve(),
    TweenBuilder<T>? builder,
  }) => TweenScript<T>.derived(
    signal: this,
    end: (_) => to,
    duration: duration,
    curve: curve,
    builder: builder,
    flows: true,
  );

  /// Sets this signal to [value] as soon as the player reaches this step.
  ///
  /// ```dart
  /// yield [digit1.set(2), digit2.set(5)].stagger(100.ms);
  /// ```
  TweenScript<T> set(T value) => call(value, Duration.zero);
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

/// The value a [Knob] was given from outside, until an animation gives it
/// another.
class GivenSignalData<T> extends ConstantSignalData<T> {
  /// Creates data that holds [value].
  const GivenSignalData(super.value, {super.debugLabel});
}

/// Signal data that works its value out from other signals, and does so again
/// when one of them changes.
sealed class ReactiveSignalData<T> extends SignalData<T> {
  /// Creates data that starts at [value].
  ReactiveSignalData(this.value, {super.debugLabel});

  @override
  T value;

  /// The signals read last time, whose changes make it work out its value
  /// again.
  Set<Signal> dependencies = <Signal>{};

  /// Works out the value now, reporting which signals it reads.
  ComputeResult<T> refresh(Signals signals);
}

/// Signal data that derives its value from other signals.
class DerivedSignalData<T> extends ReactiveSignalData<T> {
  /// Creates data that follows [derive], starting at [value].
  DerivedSignalData(this.derive, super.value, {super.debugLabel});

  /// Works out the value from other signals.
  final T Function(DerivedSignals) derive;

  @override
  ComputeResult<T> refresh(Signals signals) => recompute(signals);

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
class ComputedSignalData<T> extends ReactiveSignalData<T> {
  /// Creates data that runs [compute] every tick, starting at [value].
  ComputedSignalData(
    this.compute,
    super.value, {
    super.debugLabel,
    this.debounceTime = Duration.zero,
  });

  /// Works out the value from other signals and the old value.
  final T Function(DerivedSignals signals, T old) compute;

  /// The least time between two runs of [compute]; zero runs it every tick.
  final Duration debounceTime;

  /// The time since [compute] last ran, for the debounce.
  Duration elapsed = Duration.zero;

  @override
  ComputeResult<T> refresh(Signals signals) => recompute(signals, force: true);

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

/// A rule for the value of [target], made with [Signal.bind].
///
/// It describes what should hold and does nothing by itself. It holds while
/// it is attached to [Signals], which a script does for as long as it plays.
class Binding<T> {
  /// Creates a rule that gives [target] what [value] works out.
  const Binding(this.target, this.value, {this.priority = 0});

  /// The signal that gets the value.
  final Signal<T> target;

  /// Works out the value from other signals.
  final T Function(SignalReader read) value;

  /// Which of several bindings on one signal shows: the highest, and among
  /// equal ones the innermost of the newest owner.
  final int priority;
}

/// A [Binding] that lies over the own value of a signal, from
/// [Signals.attach] until [release].
class SignalLayer<T> {
  SignalLayer._(this._signals, this.binding, this.owner, this.depth);

  final Signals _signals;

  /// The rule it follows.
  final Binding<T> binding;

  /// The age of who attached it; a higher owner lies over a lower one.
  final int owner;

  /// How deep in its owner it was attached; a deeper layer lies on top.
  final int depth;

  late T _value;
  bool _hasValue = false;
  bool _isAttached = false;
  bool _isSuspended = false;
  Set<Signal> _dependencies = {};

  /// The value it gives its signal while it lies on top.
  T get value => _value;

  /// Whether it still lies on its signal, also while it is suspended.
  bool get isAttached => _isAttached;

  /// Whether it is set aside with [suspend].
  bool get isSuspended => _isSuspended;

  /// Takes the layer away, which shows what lies underneath.
  void release() => _signals._releaseLayer(this);

  /// Sets the layer aside until [resume], as if it were not there.
  void suspend() => _signals._suspendLayer(this, isSuspended: true);

  /// Puts a suspended layer back in its place, at its present value.
  void resume() => _signals._suspendLayer(this, isSuspended: false);

  bool _covers(SignalLayer other) {
    final order = binding.priority.compareTo(other.binding.priority);
    if (order != 0) return order > 0;
    if (owner != other.owner) return owner > other.owner;
    return depth >= other.depth;
  }

  void _compute() {
    final reader = DerivedSignals(signals: _signals);
    _value = binding.value(reader.read);
    _hasValue = true;
    _dependencies = reader.dependencies;
  }
}

/// One change of the registry: what has to be worked out again because of
/// it, what became different, and how to take it back.
class _Change {
  /// Derived and computed signals that may have to be worked out again.
  final staleData = <Signal>{};

  /// Layers that may have to be worked out again.
  final staleLayers = <SignalLayer>{};

  /// Signals and layers to work out whatever their dependencies did.
  final forced = <Object>{};

  /// Signals and layers that are being worked out, to find a cycle.
  final running = <Object>{};

  /// Signals that show something else than before, with what they showed.
  final changed = <Signal, Object?>{};

  /// Signals of which the top layer may be another one, with what they showed.
  final restacked = <Signal, Object?>{};

  final undo = <void Function()>[];

  void rollBack() {
    for (final step in undo.reversed) {
      step();
    }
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
  Signals({Overrides overrides = Overrides.none}) : _overrides = overrides;

  /// The values from outside the code the deck plays these signals with:
  /// its knobs and the times of its stages, beats and marks, by key.
  Overrides get overrides => _overrides;
  Overrides _overrides;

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

  /// How often these signals changed: it grows with every write to a signal,
  /// every binding that comes, goes or is set aside, and every new value a
  /// computed signal gets, and never otherwise.
  ///
  /// Whoever acts on what the signals hold, such as an animation that waits
  /// for them to get somewhere, compares it with the number it saw last to
  /// know whether there is anything new to look at.
  int get revision => _revision;
  int _revision = 0;

  final Map<Signal, Set<Signal>> _dependents = {};
  final Map<Signal, List<SignalSubscription>> _subscriptions = {};

  /// The layers on every signal that ever had one, the lowest first.
  final Map<Signal, List<SignalLayer>> _layers = {};
  final Map<Signal, Set<SignalLayer>> _layerDependents = {};

  _Change? _change;
  Map<Signal, Object?>? _batched;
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
    final readers = [
      ...?_dependents[signal],
      for (final layer in _layerDependents[signal] ?? const <SignalLayer>{})
        layer.binding.target,
    ];
    for (final dependent in readers) {
      if (seen.add(dependent) && _isWatched(dependent, seen)) return true;
    }
    return false;
  }

  /// Gets the SignalData for a signal, initializing it with the default value if needed.
  ///
  /// This is the signal's own value, without the bindings that lie over it;
  /// [read] gives the value it shows.
  SignalData<T> signalData<T>(Signal<T> signal) {
    final known = _signals[signal];
    if (known != null) return _typed(signal, known);

    final data = _signals[signal] = initialData(signal);
    if (data is ComputedSignalData) _computed.add(signal);
    _noteClock(signal);
    if (data is ReactiveSignalData) {
      _link(signal, from: const {}, to: data.refresh(this).dependencies);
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

  SignalLayer? _topLayer(Signal signal) {
    final layers = _layers[signal];
    if (layers == null) return null;
    for (final layer in layers.reversed) {
      if (!layer._isSuspended) return layer;
    }
    return null;
  }

  Object? _shown(Signal signal) {
    final layer = _topLayer(signal);
    return layer == null ? signalData(signal).value : layer._value;
  }

  /// Makes one change with [edit], works out everything that follows from it
  /// once, and then tells the subscribers.
  ///
  /// When something cannot be worked out the registry is left as it was. A
  /// change that [mustHold] stays: the error is reported, and what could not
  /// be worked out keeps the value it had.
  void _apply(
    void Function(_Change change) edit, {
    bool isActivity = true,
    bool reportsErrors = false,
    bool mustHold = false,
  }) {
    final outer = _change;
    final change = _change = _Change();
    try {
      edit(change);
      _settle(change, mustHold: mustHold);
    } on Object {
      change.rollBack();
      rethrow;
    } finally {
      _change = outer;
    }
    _revision++;
    _announce(
      change.changed,
      isActivity: isActivity,
      reportsErrors: reportsErrors,
    );
  }

  void _settle(_Change change, {required bool mustHold}) {
    change.changed.keys.toList().forEach(_markReaders);
    change.restacked.keys.toList().forEach(_markReaders);
    final work = [
      for (final signal in change.staleData) () => _refreshData(signal),
      for (final layer in change.staleLayers) () => _refreshLayer(layer),
      for (final signal in change.restacked.keys) () => _refresh(signal),
    ];
    for (final step in work) {
      if (!mustHold) {
        step();
        continue;
      }
      _reporting("while taking a binding away", step);
    }
  }

  static void _reporting(String what, void Function() run) {
    try {
      run();
    } on Object catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: "presentor",
          context: ErrorDescription(what),
        ),
      );
    }
  }

  void _announce(
    Map<Signal, Object?> changed, {
    required bool isActivity,
    required bool reportsErrors,
  }) {
    if (_batched case final batched?) {
      for (final MapEntry(key: signal, value: before) in changed.entries) {
        batched.putIfAbsent(signal, () => before);
      }
      return;
    }
    for (final MapEntry(key: signal, value: before) in changed.entries) {
      if (!_subscriptions.containsKey(signal)) continue;
      void tell() => _notifySubscribers(signal, before, read(signal));
      reportsErrors ? _reporting("while telling a subscriber", tell) : tell();
    }
    if (isActivity) _activity.notify();
  }

  /// Marks everything that reads [signal] as possibly out of date.
  void _markReaders(Signal signal) {
    final change = _change!;
    for (final reader in _dependents[signal] ?? const <Signal>{}) {
      if (!change.staleData.add(reader)) continue;
      if (_topLayer(reader) == null) _markReaders(reader);
    }
    for (final layer in _layerDependents[signal] ?? const <SignalLayer>{}) {
      if (!change.staleLayers.add(layer)) continue;
      final target = layer.binding.target;
      if (identical(_topLayer(target), layer)) _markReaders(target);
    }
  }

  /// Brings what [signal] shows up to date within the current change.
  void _refresh(Signal signal) {
    final change = _change;
    if (change == null) return;
    final layer = _topLayer(signal);
    layer == null ? _refreshData(signal) : _refreshLayer(layer);
    if (!change.restacked.containsKey(signal)) return;
    final before = change.restacked.remove(signal);
    if (before != _shown(signal)) {
      change.changed.putIfAbsent(signal, () => before);
    }
  }

  /// Whether [node] has to be worked out: one of [dependencies] changed.
  ///
  /// They are brought up to date in the order they were read, and only up to
  /// the first that changed, since what is read after it can be different now.
  bool _isOutdated(_Change change, Object node, Set<Signal> dependencies) {
    if (change.forced.remove(node)) return true;
    for (final dependency in dependencies.toList()) {
      _refresh(dependency);
      if (change.changed.containsKey(dependency)) return true;
    }
    return false;
  }

  void _guard(_Change change, Object node, String label, void Function() run) {
    if (!change.running.add(node)) {
      throw StateError("The value of $label depends on itself");
    }
    try {
      run();
    } finally {
      change.running.remove(node);
    }
  }

  void _refreshData(Signal signal) {
    final change = _change!;
    if (!change.staleData.contains(signal)) return;
    _guard(change, signal, signal.debugLabel ?? "a signal", () {
      final data = _signals[signal];
      if (data is! ReactiveSignalData) return;
      if (!_isOutdated(change, signal, data.dependencies)) return;
      final before = data.value;
      final dependencies = data.dependencies;
      change.undo.add(() {
        _link(signal, from: data.dependencies, to: dependencies);
        data
          ..value = before
          ..dependencies = dependencies;
      });
      _follow(signal, data.refresh(this));
      if (_topLayer(signal) != null) return;
      if (change.restacked.containsKey(signal)) return;
      change.changed.putIfAbsent(signal, () => before);
    });
    change.staleData.remove(signal);
  }

  void _refreshLayer(SignalLayer layer) {
    final change = _change!;
    if (!change.staleLayers.contains(layer)) return;
    final target = layer.binding.target;
    final label = "the binding on ${target.debugLabel ?? "a signal"}";
    _guard(change, layer, label, () {
      if (layer._isSuspended) return;
      if (!_isOutdated(change, layer, layer._dependencies)) return;
      final before = layer._hasValue ? layer._value : null;
      final hadValue = layer._hasValue;
      final dependencies = layer._dependencies;
      change.undo.add(() {
        _linkLayer(layer, from: layer._dependencies, to: dependencies);
        layer._dependencies = dependencies;
        if (hadValue) layer._value = before;
      });
      layer._compute();
      _linkLayer(layer, from: dependencies, to: layer._dependencies);
      if (!setEquals(dependencies, layer._dependencies)) _rejectCycle(layer);
      if (!hadValue || before == layer._value) return;
      if (!identical(_topLayer(target), layer)) return;
      if (change.restacked.containsKey(target)) return;
      change.changed.putIfAbsent(target, () => before);
    });
    change.staleLayers.remove(layer);
  }

  /// Throws when the value of [layer] follows from its own target, also
  /// through layers and values that lie covered now.
  void _rejectCycle(SignalLayer layer) {
    final target = layer.binding.target;
    final seen = <Signal>{};
    final open = [...layer._dependencies];
    while (open.isNotEmpty) {
      final signal = open.removeLast();
      if (signal == target) {
        throw StateError(
          "The binding on ${target.debugLabel ?? "a signal"} depends on itself",
        );
      }
      if (!seen.add(signal)) continue;
      for (final below in _layers[signal] ?? const <SignalLayer>[]) {
        open.addAll(below._dependencies);
      }
      final data = _signals[signal];
      if (data is ReactiveSignalData) open.addAll(data.dependencies);
    }
  }

  void _link(
    Signal signal, {
    required Set<Signal> from,
    required Set<Signal> to,
  }) {
    for (final dependency in from) {
      _dependents[dependency]?.remove(signal);
    }
    for (final dependency in to) {
      _dependents.putIfAbsent(dependency, () => {}).add(signal);
    }
  }

  void _linkLayer(
    SignalLayer layer, {
    required Set<Signal> from,
    required Set<Signal> to,
  }) {
    for (final dependency in from) {
      _layerDependents[dependency]?.remove(layer);
    }
    for (final dependency in to) {
      _layerDependents.putIfAbsent(dependency, () => {}).add(layer);
    }
  }

  /// Gives [signal] the data [data] in the place of what it had.
  void _install(Signal signal, SignalData data) {
    final old = _signals[signal];
    _link(
      signal,
      from: old is ReactiveSignalData ? old.dependencies : const {},
      to: data is ReactiveSignalData ? data.dependencies : const {},
    );
    _signals[signal] = data;
    data is ComputedSignalData
        ? _computed.add(signal)
        : _computed.remove(signal);
  }

  void _write(_Change change, Signal signal, SignalData data) {
    final old = signalData(signal);
    if (_topLayer(signal) == null) {
      change.changed.putIfAbsent(signal, () => old.value);
    }
    change.undo.add(() => _install(signal, old));
    _install(signal, data);
    if (data is! ReactiveSignalData) return;
    change.staleData.add(signal);
    change.forced.add(signal);
  }

  /// Puts [binding] over the value of its target until the layer that comes
  /// back is released.
  ///
  /// Of several layers on one signal the one with the highest priority
  /// shows, then the one of the newest [owner], then the one at the greatest
  /// [depth], then the last attached. A binding whose value would follow from
  /// its own target is refused with a [StateError].
  SignalLayer<T> attach<T>(Binding<T> binding, {int owner = 0, int depth = 0}) {
    final layer = SignalLayer<T>._(this, binding, owner, depth);
    final signal = binding.target;
    signalData(signal);
    final layers = _layers.putIfAbsent(signal, () => []);
    _apply((change) {
      change.restacked[signal] = _shown(signal);
      final index = layers.lastIndexWhere(layer._covers) + 1;
      layers.insert(index, layer);
      layer._isAttached = true;
      change.undo.add(() {
        layers.remove(layer);
        layer._isAttached = false;
      });
      change.staleLayers.add(layer);
      change.forced.add(layer);
    }, reportsErrors: true);
    return layer;
  }

  void _releaseLayer(SignalLayer layer) {
    if (!layer._isAttached) return;
    final signal = layer.binding.target;
    _apply(
      (change) {
        change.restacked[signal] = _shown(signal);
        _layers[signal]!.remove(layer);
        layer._isAttached = false;
        _linkLayer(layer, from: layer._dependencies, to: const {});
      },
      reportsErrors: true,
      mustHold: true,
    );
  }

  void _suspendLayer(SignalLayer layer, {required bool isSuspended}) {
    if (!layer._isAttached || layer._isSuspended == isSuspended) return;
    final signal = layer.binding.target;
    _apply(
      (change) {
        change.restacked[signal] = _shown(signal);
        layer._isSuspended = isSuspended;
        change.undo.add(() => layer._isSuspended = !isSuspended);
        if (isSuspended) return;
        change.staleLayers.add(layer);
        change.forced.add(layer);
      },
      reportsErrors: true,
      mustHold: isSuspended,
    );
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
    signalData(signal);
    final isAlone =
        _layers[signal] == null &&
        (_dependents[signal]?.isEmpty ?? true) &&
        (_layerDependents[signal]?.isEmpty ?? true);
    if (notify && !(isAlone && newData is ConstantSignalData)) {
      return _apply((change) => _write(change, signal, newData));
    }
    final before = read(signal);
    _install(signal, newData);
    _revision++;
    if (newData is ReactiveSignalData<T>) {
      _follow(signal, newData.refresh(this));
    }
    _announce(
      notify ? {signal: before} : const {},
      isActivity: true,
      reportsErrors: false,
    );
  }

  /// Gives all signals in [writes] their new data as one change.
  ///
  /// Whatever follows from them is worked out once, from all of them
  /// together. When that throws, none of the writes stays. Subscribers hear
  /// of it afterwards; an error in one of those is reported to [FlutterError]
  /// and changes nothing. Make the data with [Signal.dataOf].
  void publish(Map<Signal, SignalData> writes) {
    if (writes.isEmpty) return;
    _apply(
      (change) =>
          writes.forEach((signal, data) => _write(change, signal, data)),
      reportsErrors: true,
    );
  }

  /// Runs [body] and tells subscribers what it changed only when it is done:
  /// once for every signal that ended up different.
  ///
  /// Reads and derived signals are up to date within [body].
  T batch<T>(T Function() body) {
    if (_batched != null) return body();
    final revision = _revision;
    final batched = _batched = {};
    try {
      return body();
    } finally {
      _batched = null;
      batched.removeWhere((signal, before) => before == read(signal));
      _announce(
        batched,
        isActivity: revision != _revision,
        reportsErrors: true,
      );
    }
  }

  /// Reads the current value of a signal.
  /// If the signal has not been set before, it will be initialized with its default value.
  ///
  /// While a [Binding] lies over the signal this is the value it gives.
  T read<T>(Signal<T> signal) {
    if (_change != null) _refresh(signal);
    final layer = _topLayer(signal);
    if (layer != null) return layer._value as T;
    return signalData(signal).value;
  }

  /// Whether what [signal] shows is worked out from [other] at this moment,
  /// also through signals in between. A signal that does not read [other]
  /// now, such as a light that is of the day only by day, does not follow it.
  bool isFollowing(Signal signal, Signal other) {
    final seen = <Signal>{};
    bool reads(Signal at) {
      if (at == other) return true;
      if (!seen.add(at)) return false;
      if (_topLayer(at) case final layer?) {
        return layer._dependencies.any(reads);
      }
      return switch (signalData(at)) {
        ReactiveSignalData(:final dependencies) => dependencies.any(reads),
        _ => false,
      };
    }

    return signal != other && reads(signal);
  }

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
  ///
  /// A [Binding] on the signal keeps showing its own value; what is set here
  /// shows once the binding is gone.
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
        if (speed != 0) set(clock, signalData(clock).value + speed * seconds);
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
    final before = data.value;
    _follow(signal, data.recompute(this, delta: delta));
    if (before == data.value) return;
    _apply((change) {
      if (_topLayer(signal) == null) change.changed[signal] = before;
    }, isActivity: false);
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
  ///
  /// Bindings are not part of [data]. Those that are attached stay, and they
  /// and what derives from a bound signal are worked out for the new state.
  void patchAll(Map<Signal, SignalData> data) {
    final previous = {
      for (final signal in _subscriptions.keys)
        if (_signals.containsKey(signal) || _topLayer(signal) != null)
          signal: _shown(signal),
    };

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

    _refreshReadersOf(_layers.keys);

    // A watched signal changes when [data] holds another value, also when it
    // had none before and stood at its initial value.
    final changed = <Signal, Object?>{};
    for (final signal in [..._subscriptions.keys]) {
      final isKnown = previous.containsKey(signal);
      if (!isKnown && !_signals.containsKey(signal)) continue;
      final oldValue = isKnown ? previous[signal] : initialData(signal).value;
      if (read(signal) != oldValue) changed[signal] = oldValue;
    }
    _announce(changed, isActivity: true, reportsErrors: false);
  }

  /// Works out the layers on [signals] again, and every derived signal that
  /// follows from one of [signals], since a value that was restored may come
  /// from when other layers were there.
  void _refreshReadersOf(Iterable<Signal> signals) {
    if (signals.isEmpty) return;
    final outer = _change;
    final change = _change = _Change();
    try {
      for (final signal in signals) {
        change.staleLayers.addAll(_layers[signal] ?? const []);
        _markReaders(signal);
      }
      change.staleData.removeWhere(
        (signal) => _signals[signal] is! DerivedSignalData,
      );
      change.forced
        ..addAll(change.staleData)
        ..addAll(change.staleLayers);
      _settle(change, mustHold: true);
    } finally {
      _change = outer;
    }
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
      if (signal.identity case final Knob<Object> knob)
        KnobSetting(
          knob,
          data.value as Object,
          problem: knob.problemIn(overrides),
        ),
  ];

  /// The current value of every signal that has one, for debugging tools
  /// such as the [DebugHud].
  Map<Signal, Object?> get debugValues => {
    for (final signal in _signals.keys) signal: _shown(signal),
  };

  /// A copy of the values these signals have underneath the bindings that lie
  /// over them, with every derived value as it is without those bindings.
  ///
  /// It is a world to play on from: restore it with [patchAll], and whatever
  /// held a binding puts it back itself. For a picture of what the signals
  /// show, use [still].
  Map<Signal, SignalData> clone() {
    final values = _signals.map(
      (signal, value) => MapEntry(signal, value.copy()),
    );
    final bound = _bound.toList();
    if (bound.isEmpty) return values;
    final bare = Signals(overrides: overrides)
      ..patchAll(values)
      .._refreshReadersOf(bound);
    return bare._signals;
  }

  /// A copy of what these signals show, in which what a binding gives is the
  /// signal's own value.
  ///
  /// Restored with [patchAll] it shows the same picture where the bindings
  /// are not. To play on from this moment, use [clone].
  Map<Signal, SignalData> still() => {
    for (final MapEntry(key: signal, value: data) in _signals.entries)
      signal: switch (_topLayer(signal)) {
        null => data.copy(),
        final layer => signal.dataOf(layer._value),
      },
  };

  /// Whether these signals show the same values as [other]. What follows from
  /// others, such as a derived signal, is the same when they are.
  bool hold(Signals other) {
    bool isOwn(SignalData data) => data is! ReactiveSignalData;
    final own = {
      for (final signals in [this, other])
        for (final MapEntry(key: signal, value: data)
            in signals._signals.entries.toList())
          if (isOwn(data) || signals._topLayer(signal) != null) signal,
    };
    return own.every((signal) => read(signal) == other.read(signal));
  }

  /// The signals a binding lies over now.
  Iterable<Signal> get _bound =>
      _layers.keys.where((signal) => _topLayer(signal) != null);
}

/// Lets a tool that shows a slide change its knobs while it shows.
extension KnobSignals on Signals {
  /// Gives every [Knob] the value [given] has for it from here on, also one
  /// that was read already, so a slide that shows it follows while it is
  /// changed in Studio. A knob an animation set or moved keeps what the
  /// animation gave it. The other settings of [given] are left alone.
  void giveKnobs(Overrides given) {
    final before = _overrides;
    final next = before.replacing(StudioSetting.knob, given);
    if (next == before) return;
    _overrides = next;
    final changed = [
      for (final MapEntry(key: signal, value: data) in _signals.entries)
        if ((signal.identity, data) case (
          Knob(:final name),
          GivenSignalData(),
        ) when !_isSame(name, before, next))
          signal,
    ];
    if (changed.isEmpty) return;
    _apply((change) {
      for (final signal in changed) {
        _write(change, signal, initialData(signal));
      }
    });
  }

  static bool _isSame(String knob, Overrides one, Overrides other) =>
      const DeepCollectionEquality().equals(
        one.valueOf<Object>(StudioSetting.knob, knob),
        other.valueOf<Object>(StudioSetting.knob, knob),
      );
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
