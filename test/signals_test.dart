import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

void main() {
  late Signals signals;

  setUp(() {
    signals = Signals();
  });

  group("Signals", () {
    group("Basic Operations", () {
      test("should initialize signal with default value on first read", () {
        var callCount = 0;
        final signal = Signal<int>(() => ++callCount);

        expect(
          signals.read(signal),
          equals(1),
          reason: "Signal should initialize with default value on first read",
        );
        expect(
          signals.read(signal),
          equals(1),
          reason: "Signal should maintain value on subsequent reads",
        );
      });

      test("should set and read signal values", () {
        final signal = Signal.constant(0);

        signals.set(signal, 123);

        expect(
          signals.read(signal),
          equals(123),
          reason: "Signal should return the value that was set",
        );
      });

      test("should update signal values", () {
        final signal = Signal.constant(42);

        signals
          ..set(signal, 5)
          ..update(signal, (value) => value * 2);

        expect(
          signals.read(signal),
          equals(10),
          reason: "Signal should have updated value after update operation",
        );
      });

      test("should handle multiple signals independently", () {
        final signal1 = Signal.constant(0);
        final signal2 = Signal.constant(0);

        signals
          ..set(signal1, 100)
          ..set(signal2, 200);

        expect(
          signals.read(signal1),
          equals(100),
          reason: "First signal should maintain its independent value",
        );
        expect(
          signals.read(signal2),
          equals(200),
          reason: "Second signal should maintain its independent value",
        );
      });

      test("should maintain signal values across multiple reads", () {
        final signal = Signal.constant(0);

        signals.set(signal, 42);

        expect(
          signals.read(signal),
          equals(42),
          reason: "Signal should return consistent value on first read",
        );
        expect(
          signals.read(signal),
          equals(42),
          reason: "Signal should return consistent value on second read",
        );
        expect(
          signals.read(signal),
          equals(42),
          reason: "Signal should return consistent value on third read",
        );
      });
    });

    group("Signal Data Management", () {
      test("should return correct SignalData type", () {
        final signal = Signal.constant(42);

        final data = signals.signalData(signal);

        expect(
          data,
          isA<ConstantSignalData<int>>(),
          reason: "Signal data should be of correct type",
        );
        expect(
          data.value,
          equals(42),
          reason: "Signal data should contain the signal value",
        );
      });

      test("should preserve debug labels in signal data", () {
        final signal = Signal.constant(42, debugLabel: "test signal");

        signals.set(signal, 123);
        final data = signals.signalData(signal);

        expect(
          data.debugLabel,
          equals("test signal"),
          reason: "Signal data should preserve debug label",
        );
      });

      test("should throw error for wrong signal type", () {
        final intSignal = Signal.constant(42);
        signals.set(intSignal, 123);

        expect(
          () => signals.signalData(intSignal as Signal<String>),
          throwsA(isA<TypeError>()),
        );
      });
    });

    group("Subscriptions", () {
      test("should notify listeners when signal value changes", () {
        final signal = Signal.constant(0);
        var callCount = 0;
        int? lastOldValue;
        int? lastNewValue;

        final subscription = signals.listen<int>(signal, (oldValue, newValue) {
          callCount++;
          lastOldValue = oldValue;
          lastNewValue = newValue;
        });

        signals.set(signal, 42);

        expect(
          callCount,
          equals(1),
          reason: "Listener should be called once when signal value changes",
        );
        expect(
          lastOldValue,
          equals(0),
          reason: "Listener should receive old value",
        );
        expect(
          lastNewValue,
          equals(42),
          reason: "Listener should receive new value",
        );

        subscription.cancel();
      });

      test("should handle multiple listeners for same signal", () {
        final signal = Signal.constant(0);
        var callCount1 = 0;
        var callCount2 = 0;

        final subscription1 = signals.listen<int>(signal, (_, _) {
          callCount1++;
        });

        final subscription2 = signals.listen<int>(signal, (_, _) {
          callCount2++;
        });

        signals.set(signal, 42);

        expect(
          callCount1,
          equals(1),
          reason: "First listener should be called when signal changes",
        );
        expect(
          callCount2,
          equals(1),
          reason: "Second listener should be called when signal changes",
        );

        subscription1.cancel();
        subscription2.cancel();
      });

      test("should not notify cancelled subscriptions", () {
        final signal = Signal.constant(0);
        var callCount = 0;

        final subscription = signals.listen<int>(signal, (_, _) {
          callCount++;
        });

        signals.set(signal, 42);
        expect(
          callCount,
          equals(1),
          reason: "Listener should be called before cancellation",
        );

        subscription.cancel();
        signals.set(signal, 69);

        expect(
          callCount,
          equals(1),
          reason: "Listener should not be called after cancellation",
        );
      });

      test("should handle multiple subscriptions for different signals", () {
        final signal1 = Signal.constant(0);
        final signal2 = Signal.constant(0);
        var callCount1 = 0;
        var callCount2 = 0;

        final subscription1 = signals.listen<int>(signal1, (_, _) {
          callCount1++;
        });

        final subscription2 = signals.listen<int>(signal2, (_, _) {
          callCount2++;
        });

        signals.set(signal1, 42);
        expect(
          callCount1,
          equals(1),
          reason: "First listener should be called for first signal",
        );
        expect(
          callCount2,
          equals(0),
          reason: "Second listener should not be called for first signal",
        );

        signals.set(signal2, 24);
        expect(
          callCount1,
          equals(1),
          reason: "First listener should not be called for second signal",
        );
        expect(
          callCount2,
          equals(1),
          reason: "Second listener should be called for second signal",
        );

        subscription1.cancel();
        subscription2.cancel();
      });
    });

    group("Derived Signals", () {
      test("should create derived signal from single dependency", () {
        final baseSignal = Signal.constant(10);
        final derivedSignal = Signal.constant(0);

        signals.set(baseSignal, 5);

        final result = signals.derive<int>(derivedSignal, (derivedSignals) {
          return derivedSignals.read(baseSignal) * 2;
        });

        expect(
          result,
          equals(10),
          reason: "Derive should return computed value",
        );
        expect(
          signals.read(derivedSignal),
          equals(10),
          reason: "Derived signal should store computed value",
        );
      });

      test("should update derived signal when dependency changes", () {
        final baseSignal = Signal.constant(1);
        final derivedSignal = Signal.constant(0);

        signals
          ..set(baseSignal, 3)
          ..derive<int>(derivedSignal, (derivedSignals) {
            return derivedSignals.read(baseSignal) * 3;
          });

        expect(
          signals.read(derivedSignal),
          equals(9),
          reason: "Derived signal should compute initial value",
        );

        signals.set(baseSignal, 4);
        expect(
          signals.read(derivedSignal),
          equals(12),
          reason: "Derived signal should update when dependency changes",
        );
      });

      test("should handle derived signals with multiple dependencies", () {
        final signal1 = Signal.constant(0);
        final signal2 = Signal.constant(0);
        final derivedSignal = Signal.constant(0);

        signals
          ..set(signal1, 3)
          ..set(signal2, 4)
          ..derive<int>(derivedSignal, (derivedSignals) {
            return derivedSignals.read(signal1) + derivedSignals.read(signal2);
          });

        expect(
          signals.read(derivedSignal),
          equals(7),
          reason:
              "Derived signal should compute value from multiple dependencies",
        );

        signals.set(signal1, 5);
        expect(
          signals.read(derivedSignal),
          equals(9),
          reason: "Derived signal should update when first dependency changes",
        );

        signals.set(signal2, 6);
        expect(
          signals.read(derivedSignal),
          equals(11),
          reason: "Derived signal should update when second dependency changes",
        );
      });

      test("should handle chained derived signals", () {
        final baseSignal = Signal.constant(0);
        final derivedSignal1 = Signal.constant(0);
        final derivedSignal2 = Signal.constant(0);

        signals
          ..set(baseSignal, 2)
          ..derive<int>(derivedSignal1, (derivedSignals) {
            return derivedSignals.read(baseSignal) * 3;
          })
          ..derive<int>(derivedSignal2, (derivedSignals) {
            return derivedSignals.read(derivedSignal1) + 1;
          });

        expect(
          signals.read(derivedSignal1),
          equals(6),
          reason: "First derived signal should compute initial value",
        );
        expect(
          signals.read(derivedSignal2),
          equals(7),
          reason: "Second derived signal should compute initial value",
        );

        signals.set(baseSignal, 3);
        expect(
          signals.read(derivedSignal1),
          equals(9),
          reason: "First derived signal should update when base signal changes",
        );
        expect(
          signals.read(derivedSignal2),
          equals(10),
          reason:
              "Second derived signal should update when base signal changes",
        );
      });

      test(
        "should follow the signals it reads now, not those it read first",
        () {
          final far = Signal.constant(false);
          final near = Signal.constant(1);
          final away = Signal.constant(10);
          var runs = 0;
          final shown = Signal.derived((signals) {
            runs++;
            return signals.read(far) ? signals.read(away) : signals.read(near);
          }, initialValue: 0);
          final doubled = Signal.derived(
            (signals) => signals.read(shown) * 2,
            initialValue: 0,
          );
          expect(
            signals.read(doubled),
            2,
            reason: "it should start from the signal it reads first",
          );

          signals
            ..set(far, true)
            ..set(away, 11);
          expect(
            (signals.read(shown), signals.read(doubled)),
            (11, 22),
            reason: "a signal it started to read later should change it too",
          );

          final before = runs;
          signals.set(near, 2);
          expect(
            runs,
            before,
            reason: "a signal it no longer reads should leave it alone",
          );
        },
      );

      test("should notify listeners of derived signal changes", () {
        final baseSignal = Signal.constant(0);
        final derivedSignal = Signal.constant(0);
        var notificationCount = 0;
        int? lastOldValue;
        int? lastNewValue;

        signals
          ..set(baseSignal, 5)
          ..derive<int>(derivedSignal, (derivedSignals) {
            return derivedSignals.read(baseSignal) * 2;
          });

        final subscription = signals.listen<int>(derivedSignal, (old, new_) {
          notificationCount++;
          lastOldValue = old;
          lastNewValue = new_;
        });

        signals.set(baseSignal, 7);

        expect(
          notificationCount,
          equals(1),
          reason:
              "Derived signal listener should be notified when dependency changes",
        );
        expect(
          lastOldValue,
          equals(10),
          reason: "Listener should receive old derived value",
        );
        expect(
          lastNewValue,
          equals(14),
          reason: "Listener should receive new derived value",
        );

        subscription.cancel();
      });

      test("should clean up dependencies when signal is replaced", () {
        final baseSignal = Signal.constant(0);
        final derivedSignal = Signal.constant(0);
        var derivedCallCount = 0;

        signals
          ..set(baseSignal, 5)
          ..derive<int>(derivedSignal, (derivedSignals) {
            derivedCallCount++;
            return derivedSignals.read(baseSignal) * 2;
          });

        expect(
          signals.read(derivedSignal),
          equals(10),
          reason: "Derived signal should compute value from dependency",
        );
        expect(
          derivedCallCount,
          equals(1),
          reason: "Derive function should be called once initially",
        );

        signals
          ..set(derivedSignal, 99)
          ..set(baseSignal, 10);
        expect(
          signals.read(derivedSignal),
          equals(99),
          reason: "Overridden signal should retain overridden value",
        );
        expect(
          derivedCallCount,
          equals(1),
          reason: "Derive function should not be called after override",
        );
      });
    });

    group("Cloning and Patching", () {
      test("should create clone of signal values", () {
        final signal1 = Signal.constant(0);
        final signal2 = Signal.constant("");

        signals
          ..set(signal1, 42)
          ..set(signal2, "hello");

        final clone = signals.clone();

        expect(
          clone.length,
          equals(2),
          reason: "Clone should contain all signal values",
        );
        expect(
          clone[signal1]?.value,
          equals(42),
          reason: "Clone should contain first signal value",
        );
        expect(
          clone[signal2]?.value,
          equals("hello"),
          reason: "Clone should contain second signal value",
        );
      });

      test("should not affect original when modifying cloned data", () {
        final signal = Signal.constant(0);

        signals.set(signal, 42);
        final clone = signals.clone();

        clone[signal] = const ConstantSignalData(99);

        expect(
          signals.read(signal),
          equals(42),
          reason:
              "Original signals should not be affected by clone modifications",
        );
      });

      test("should patch signals from clone data", () {
        final signal1 = Signal.constant(0);
        final signal2 = Signal.constant("");

        signals
          ..set(signal1, 42)
          ..set(signal2, "hello");

        final clone = signals.clone();

        signals
          ..set(signal1, 99)
          ..set(signal2, "world");

        expect(
          signals.read(signal1),
          equals(99),
          reason: "Signal should have modified value before patch",
        );
        expect(
          signals.read(signal2),
          equals("world"),
          reason: "Signal should have modified value before patch",
        );

        signals.patchAll(clone);

        expect(
          signals.read(signal1),
          equals(42),
          reason: "Signal should be restored to clone value after patch",
        );
        expect(
          signals.read(signal2),
          equals("hello"),
          reason: "Signal should be restored to clone value after patch",
        );
      });

      test("should reset signals not in patch data to default values", () {
        final signal1 = Signal.constant(10);
        final signal2 = Signal.constant(20);

        signals
          ..set(signal1, 42)
          ..set(signal2, 84);

        final partialClone = {signal1: const ConstantSignalData(100)};

        signals.patchAll(partialClone);

        expect(
          signals.read(signal1),
          equals(100),
          reason: "First signal should be updated by partial patch",
        );
        expect(
          signals.read(signal2),
          equals(20),
          reason: "Second signal should retain original value in partial patch",
        );
      });

      test("should notify listeners during patch operations", () {
        final signal = Signal.constant(0);
        var notificationCount = 0;

        signals.set(signal, 42);

        final subscription = signals.listen<int>(signal, (_, _) {
          notificationCount++;
        });

        final patchData = {signal: const ConstantSignalData(99)};
        signals.patchAll(patchData);

        expect(
          notificationCount,
          equals(1),
          reason:
              "Listener should be notified when signal value changes during patch",
        );

        subscription.cancel();
      });
    });

    group("Snapshots", () {
      test("restoring a snapshot twice gives the same computed state", () {
        final counter = Signal<int>.computed(
          (_, old) => old + 1,
          initialValue: 0,
          debugLabel: "counter",
        );
        signals.read(counter);
        final snapshot = signals.clone();
        final captured = signals.read(counter);

        for (var round = 0; round < 2; round++) {
          signals
            ..tick(16.ms)
            ..tick(16.ms)
            ..patchAll(snapshot);

          expect(
            signals.read(counter),
            equals(captured),
            reason:
                "Rewind $round must restore the captured value instead of a shared, mutated object",
          );
        }
      });

      test("cloning does not share derived data with the registry", () {
        final source = Signal.constant(1, debugLabel: "source");
        final doubled = Signal<int>.derived(
          (signals) => signals.read(source) * 2,
          initialValue: 0,
          debugLabel: "doubled",
        );
        signals.read(doubled);
        final snapshot = signals.clone();

        signals.set(source, 5);

        expect(
          snapshot[doubled]?.value,
          equals(2),
          reason: "Updating the live registry must not change the snapshot",
        );

        signals.patchAll(snapshot);
        expect(
          signals.read(doubled),
          equals(2),
          reason: "The derived signal should be restored to its captured value",
        );

        signals.set(source, 3);
        expect(
          signals.read(doubled),
          equals(6),
          reason:
              "The restored derived signal should still react to its source",
        );
      });

      test("notifies dependents of a reset signal with the reset value", () {
        final source = Signal.constant(1, debugLabel: "source");
        final doubled = Signal<int>.derived(
          (signals) => signals.read(source) * 2,
          initialValue: -1,
          debugLabel: "doubled",
        );
        final snapshot = signals.clone();
        signals.set(source, 5);

        final notified = <int>[];
        final subscription = signals.listen<int>(
          doubled,
          (_, value) => notified.add(value),
        );
        signals
          ..read(doubled)
          ..patchAll(snapshot);

        expect(
          notified.last,
          equals(2),
          reason:
              "Subscribers should see the value derived from the reset source, not a stale or initial value",
        );
        expect(
          signals.read(doubled),
          equals(notified.last),
          reason: "The last notification should match what is read afterwards",
        );
        subscription.cancel();
      });
    });

    group("Restoring a world", () {
      test("notifies a signal the world sets that was never written", () {
        final height = Signal.constant(0, debugLabel: "height");
        final world = (Signals()..set(height, 7)).clone();
        final notified = <int>[];
        final subscription = signals.listen<int>(
          height,
          (_, value) => notified.add(value),
        );

        signals.patchAll(world);

        expect(
          notified,
          equals([7]),
          reason:
              "A signal at its initial value that the world sets has "
              "changed, so whoever watches it should hear of it",
        );
        subscription.cancel();
      });
    });

    group("Edge Cases", () {
      test("should handle null values", () {
        final signal = Signal<String?>(() => null);

        expect(
          signals.read(signal),
          isNull,
          reason: "Signal should handle null default value",
        );

        signals.set(signal, "not null");
        expect(
          signals.read(signal),
          equals("not null"),
          reason: "Signal should handle non-null value after null",
        );

        signals.set(signal, null);
        expect(
          signals.read(signal),
          isNull,
          reason: "Signal should handle setting value back to null",
        );
      });

      test("should handle empty collections", () {
        final listSignal = Signal<List<int>>.constant([]);
        final mapSignal = Signal<Map<String, int>>.constant({});

        signals
          ..set(listSignal, [1, 2, 3])
          ..set(mapSignal, {"key": 42});

        expect(
          signals.read(listSignal),
          equals([1, 2, 3]),
          reason: "Signal should handle list collections",
        );
        expect(
          signals.read(mapSignal),
          equals({"key": 42}),
          reason: "Signal should handle map collections",
        );
      });

      test("should handle complex nested objects", () {
        final complexSignal = Signal<Map<String, List<int>>>.constant({});

        final complexValue = {
          "list1": [1, 2, 3],
          "list2": [4, 5, 6],
        };

        signals.set(complexSignal, complexValue);

        expect(
          signals.read(complexSignal),
          equals(complexValue),
          reason: "Signal should handle complex nested objects",
        );
      });

      test("should handle signals with same default values", () {
        final signal1 = Signal.constant(42);
        final signal2 = Signal.constant(42);

        signals
          ..set(signal1, 100)
          ..set(signal2, 200);

        expect(
          signals.read(signal1),
          equals(100),
          reason: "First signal should maintain its value despite same default",
        );
        expect(
          signals.read(signal2),
          equals(200),
          reason:
              "Second signal should maintain its value despite same default",
        );
      });
    });

    group("Performance", () {
      test("should handle many signals efficiently", () {
        const count = 1000;
        final testSignals = <Signal<int>>[];
        final stopwatch = Stopwatch()..start();
        for (var i = 0; i < count; i++) {
          testSignals.add(Signal.constant(i));
        }
        stopwatch.stop();
        final creationTime = stopwatch.elapsed;

        stopwatch
          ..reset()
          ..start();
        for (var i = 0; i < count; i++) {
          signals.set(testSignals[i], i * 2);
        }
        stopwatch.stop();
        final settingTime = stopwatch.elapsed;

        stopwatch
          ..reset()
          ..start();
        for (var i = 0; i < count; i++) {
          expect(
            signals.read(testSignals[i]),
            equals(i * 2),
            reason: "Signal $i should have correct computed value",
          );
        }
        stopwatch.stop();
        final readingTime = stopwatch.elapsed;

        expect(
          creationTime,
          lessThan(200.ms),
          reason: "Signal creation took too long",
        );
        expect(
          settingTime,
          lessThan(200.ms),
          reason: "Signal setting took too long",
        );
        expect(
          readingTime,
          lessThan(200.ms),
          reason: "Signal reading took too long",
        );
      });

      test("should handle many subscriptions efficiently", () {
        final signal = Signal.constant(0);
        const count = 1000;
        final subscriptions = <SignalSubscription<int>>[];
        var totalNotifications = 0;
        final stopwatch = Stopwatch()..start();
        for (var i = 0; i < count; i++) {
          subscriptions.add(
            signals.listen<int>(signal, (_, _) {
              totalNotifications++;
            }),
          );
        }
        stopwatch.stop();
        final subscriptionTime = stopwatch.elapsed;

        stopwatch
          ..reset()
          ..start();
        signals.set(signal, 42);
        stopwatch.stop();
        final notificationTime = stopwatch.elapsed;

        expect(
          totalNotifications,
          equals(count),
          reason:
              "All listeners should be notified for their respective signals",
        );

        stopwatch
          ..reset()
          ..start();
        for (final subscription in subscriptions) {
          subscription.cancel();
        }
        stopwatch.stop();
        final cleanupTime = stopwatch.elapsed;

        expect(
          subscriptionTime,
          lessThan(50.ms),
          reason: "Subscription time should be less than 50ms",
        );
        expect(
          notificationTime,
          lessThan(50.ms),
          reason: "Notification time should be less than 50ms",
        );
        expect(
          cleanupTime,
          lessThan(50.ms),
          reason: "Cleanup time should be less than 50ms",
        );
      });
    });
    group("Error Handling", () {
      test("should throw error for mismatched signal types", () {
        final intSignal = Signal.constant(42);
        signals.set(intSignal, 123);

        expect(
          () => signals.signalData(intSignal as Signal<String>),
          throwsA(isA<TypeError>()),
        );
      });

      test("should handle listeners that throw exceptions", () {
        final signal = Signal.constant(0);

        signals.listen<int>(signal, (_, _) {
          throw Exception("Test exception");
        });

        expect(
          () => signals.set(signal, 42),
          throwsException,
          reason: "Setting signal should propagate listener exceptions",
        );
      });
    });
  });

  group("SignalSubscription", () {
    test("should invoke callback with correct types", () {
      final signal = Signal.constant(0);
      int? receivedOld;
      int? receivedNew;

      SignalSubscription<int>(signal, (old, new_) {
        receivedOld = old;
        receivedNew = new_;
      }, signals).call(5, 10);

      expect(
        receivedOld,
        equals(5),
        reason: "Subscription callback should receive correct old value",
      );
      expect(
        receivedNew,
        equals(10),
        reason: "Subscription callback should receive correct new value",
      );
    });
  });
}
