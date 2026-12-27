import "dart:async";
import "dart:convert";

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/recovery.dart";
import "package:presentor/src/presentation/take_recorder.dart";
import "package:presentor_timing/takes.dart";

/// The immutable performance sampled by a preview or film.
class TakeReplayScope extends InheritedWidget {
  /// Samples [resolved] at [at] without accepting any live input.
  const TakeReplayScope({
    required this.resolved,
    required this.at,
    required super.child,
    super.key,
  });

  /// The edited recording.
  final ResolvedTake resolved;

  /// Time on the output clock.
  final Duration at;

  /// The recording around [context], if it is replaying a performance.
  static TakeReplayScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TakeReplayScope>();

  @override
  bool updateShouldNotify(TakeReplayScope oldWidget) =>
      oldWidget.resolved != resolved || oldWidget.at != at;
}

/// The named state that a live interaction needs to reproduce its picture.
/// Put this in [Deck.builder]. Each codec is versioned like recovery data.
class TakeSignals extends InheritedWidget {
  /// Records and replays [saved] under their stable keys.
  const TakeSignals({required this.saved, required super.child, super.key});

  /// The data used by the interaction, including simulation state.
  final List<SavedSignal> saved;

  /// Sources contributed by this scope and the scopes above it.
  static List<TakeSource> sourcesOf(BuildContext context, Presentor show) {
    final saved = savedOf(context);
    return saved.isEmpty ? const [] : [TakeSignalSource(show.signals, saved)];
  }

  /// The state named by this scope and the scopes above it, outermost first.
  static List<SavedSignal> savedOf(BuildContext context) {
    final scopes = <TakeSignals>[];
    context.visitAncestorElements((element) {
      if (element.widget case final TakeSignals scope) scopes.add(scope);
      return true;
    });
    return [for (final scope in scopes.reversed) ...scope.saved];
  }

  /// The recorded values to apply after reconstructing the slide.
  /// An incompatible codec fails explicitly instead of showing live defaults.
  static Map<Signal, SignalData> stateOf(BuildContext context) {
    final replay = TakeReplayScope.maybeOf(context);
    if (replay == null) return const {};
    final entries = replay.resolved.recordedStateAt(replay.at);
    final data = <Signal, SignalData>{};
    final keys = <String>{};
    context.visitAncestorElements((element) {
      if (element.widget case final TakeSignals scope) {
        for (final saved in scope.saved) {
          if (!keys.add(saved.key)) {
            throw FormatException(
              "The recorded state key ${saved.key} is declared twice",
            );
          }
          if (!entries.containsKey(saved.key)) continue;
          try {
            data[saved.signal] = saved.load(entries[saved.key]);
          } on Exception catch (error) {
            throw FormatException(
              "The recording cannot restore ${saved.key}: $error",
            );
          }
        }
      }
      return true;
    });
    final missing = entries.keys.where((key) => !keys.contains(key)).toList();
    if (missing.isNotEmpty) {
      throw FormatException(
        "The talk no longer declares recorded state ${missing.join(", ")}",
      );
    }
    return data;
  }

  @override
  bool updateShouldNotify(TakeSignals oldWidget) => oldWidget.saved != saved;
}

/// Records changed samples atomically after one synchronous frame of writes.
class TakeSignalSource implements TakeSource {
  /// Samples [saved] from the live [signals].
  TakeSignalSource(this.signals, this.saved) {
    final keys = saved.map((entry) => entry.key).toSet();
    if (keys.length != saved.length) {
      throw ArgumentError("Every recorded signal needs a unique key");
    }
  }

  /// The live registry.
  final Signals signals;

  /// The state and its codecs.
  final List<SavedSignal> saved;

  @override
  String get name => "state";

  Map<String, Object?> _sample() => {
    for (final entry in saved) entry.key: entry.capture(signals),
  };

  @override
  Object? get initial => _sample();

  @override
  VoidCallback record(TakeRecorder recorder) {
    final before = {
      for (final entry in saved) entry.key: jsonEncode(entry.capture(signals)),
    };
    final dirty = <SavedSignal>{};
    var active = true;
    var pending = false;
    void sample() {
      pending = false;
      if (!active || !recorder.isRecording) return;
      final values = <String, Object?>{};
      for (final entry in dirty) {
        final value = entry.capture(signals);
        final encoded = jsonEncode(value);
        if (encoded == before[entry.key]) continue;
        before[entry.key] = encoded;
        values[entry.key] = value;
      }
      dirty.clear();
      if (values.isEmpty) return;
      recorder.accept(operation: "state.sample@1", result: values);
    }

    final subscriptions = [
      for (final entry in saved)
        signals.listen(entry.signal, (_, _) {
          if (!active) return;
          dirty.add(entry);
          if (pending) return;
          pending = true;
          scheduleMicrotask(sample);
        }),
    ];
    return () {
      if (pending) sample();
      active = false;
      for (final subscription in subscriptions) {
        subscription.cancel();
      }
    };
  }
}

/// State replay uses accepted samples and never reruns a live operation.
extension TakeState on ResolvedTake {
  /// The complete named state at [at] on the output clock.
  Map<String, Object?> recordedStateAt(Duration at) {
    final initial = take.manifest.initial["state"];
    final values = <String, Object?>{
      if (initial is Map) ...initial.cast<String, Object?>(),
    };
    for (final outcome in happenedBy(at)) {
      final operation = outcome.record.operation;
      if (!operation.startsWith("state.")) continue;
      if (operation != "state.sample@1") {
        throw FormatException("This version cannot restore $operation");
      }
      values.addAll(outcome.record.result);
    }
    return values;
  }
}
