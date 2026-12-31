import "package:flutter/scheduler.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// What a widget uses to read and change signals, handed to [ConsumerWidget.build] and kept as [ConsumerState.ref].
abstract class WidgetRef {
  /// The current value of [signal], without rebuilding when it changes.
  T read<T>(Signal<T> signal);

  /// The current value of [signal], and rebuilds the widget whenever it changes.
  T watch<T>(Signal<T> signal);

  /// Sets [signal] to [value].
  void set<T>(Signal<T> signal, T value);

  /// Sets [signal] to what [update] makes of its current value.
  void updateSignal<T>(Signal<T> signal, T Function(T) update);

  /// Makes [signal] follow what [compute] works out from other signals and its old value, at most once per [debounceTime].
  void compute<T>(
    Signal<T> signal,
    T Function(DerivedSignals signals, T old) compute, {
    Duration debounceTime = Duration.zero,
  });
}

/// A stateless widget that builds with a [WidgetRef], so it can watch signals and rebuild when they change.
abstract class ConsumerWidget extends ConsumerStatefulWidget {
  /// Creates a consumer widget.
  const ConsumerWidget({super.key});

  /// Builds the widget; values read with [WidgetRef.watch] rebuild it when they change.
  Widget build(BuildContext context, WidgetRef ref);

  @override
  // ignore: library_private_types_in_public_api
  _ConsumerState createState() => _ConsumerState();
}

class _ConsumerState extends ConsumerState<ConsumerWidget> {
  @override
  Widget build(BuildContext context) {
    return widget.build(context, ref);
  }
}

/// A stateful widget whose [ConsumerState] has a [WidgetRef] to watch signals with.
abstract class ConsumerStatefulWidget extends StatefulWidget {
  /// Creates a consumer stateful widget.
  const ConsumerStatefulWidget({super.key});

  @override
  ConsumerState createState();

  @override
  ConsumerStatefulElement createElement() {
    return ConsumerStatefulElement(this);
  }
}

/// The state of a [ConsumerStatefulWidget], with [ref] to read and watch signals.
abstract class ConsumerState<T extends ConsumerStatefulWidget>
    extends State<T> {
  /// Reads, watches and changes signals from this state.
  late final WidgetRef ref = context as WidgetRef;
}

/// The element behind consumer widgets: it subscribes to the signals a build watched and rebuilds when one changes.
class ConsumerStatefulElement extends StatefulElement
    with HookElement
    implements WidgetRef {
  /// Creates the element for [widget].
  ConsumerStatefulElement(ConsumerStatefulWidget super.widget);

  Map<Signal, SignalSubscription> _subscriptions = {};
  Map<Signal, SignalSubscription>? _previousSubscriptions;
  bool _isWaiting = false;

  @override
  ConsumerStatefulWidget get widget => super.widget as ConsumerStatefulWidget;

  void _assertNotDisposed() {
    if (!mounted) {
      throw StateError('Cannot use "ref" after the widget was disposed.');
    }
  }

  @override
  Widget build() {
    _previousSubscriptions = _subscriptions;
    _subscriptions = {};
    try {
      return super.build();
    } finally {
      _cancelAll(_previousSubscriptions!);
      _previousSubscriptions = null;
    }
  }

  @override
  void unmount() {
    _cancelAll(_subscriptions);
    super.unmount();
  }

  void _cancelAll(Map<Signal, SignalSubscription> subscriptions) {
    for (final subscription in subscriptions.values) {
      subscription.cancel();
    }
    subscriptions.clear();
  }

  @override
  T read<T>(Signal<T> signal) {
    _assertNotDisposed();

    return Presentation.signalsOf(this, listen: false).read(signal);
  }

  @override
  T watch<T>(Signal<T> signal) {
    _assertNotDisposed();

    final signals = Presentation.signalsOf(this);
    if (!_subscriptions.containsKey(signal)) {
      _subscriptions[signal] =
          _reuseSubscription(signals, signal) ??
          signals.listen(
            signal,
            _isBeside ? (_, _) => _followBeside() : (_, _) => _follow(),
          );
    }

    return signals.read(signal);
  }

  bool get _isBeside =>
      getInheritedWidgetOfExactType<PresentationData>()?.isBeside ?? false;

  void _follow() {
    if (mounted) markNeedsBuild();
  }

  void _followBeside() {
    final scheduler = SchedulerBinding.instance;
    if (scheduler.schedulerPhase != SchedulerPhase.persistentCallbacks) {
      return _follow();
    }
    if (_isWaiting) return;
    _isWaiting = true;
    scheduler.addPostFrameCallback((_) {
      _isWaiting = false;
      _follow();
    });
  }

  SignalSubscription? _reuseSubscription(Signals signals, Signal signal) {
    final previous = _previousSubscriptions?.remove(signal);
    if (previous == null) return null;
    if (identical(previous.signals, signals)) return previous;

    previous.cancel();
    return null;
  }

  @override
  void set<T>(Signal<T> signal, T value) {
    _assertNotDisposed();

    Presentation.signalsOf(this, listen: false).set(signal, value);
  }

  @override
  void updateSignal<T>(Signal<T> signal, T Function(T) update) {
    _assertNotDisposed();

    Presentation.signalsOf(this, listen: false).update(signal, update);
  }

  @override
  void compute<T>(
    Signal<T> signal,
    T Function(DerivedSignals signals, T old) compute, {
    Duration debounceTime = Duration.zero,
  }) {
    _assertNotDisposed();

    Presentation.signalsOf(
      this,
      listen: false,
    ).compute(signal, compute, debounceTime: debounceTime);
  }
}

/// A widget that watches signals inline, through [builder], without its own class.
class ConsumerBuilder extends ConsumerWidget {
  /// Creates a consumer that builds with [builder].
  const ConsumerBuilder({required this.builder, super.key});

  /// Builds the child with access to signals through the [WidgetRef].
  final Widget Function(BuildContext context, WidgetRef ref) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return builder(context, ref);
  }
}
