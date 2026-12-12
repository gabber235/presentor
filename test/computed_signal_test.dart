import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

void main() {
  group("ComputedSignalData", () {
    late Signals signals;

    setUp(() {
      signals = Signals();
    });

    group("Basic Computation", () {
      test("should create computed signal with initial value", () {
        final signal = Signal<int>(() => 0);

        final result = signals.compute<int>(signal, (_, _) => 42);

        expect(
          result,
          equals(42),
          reason: "Compute should return the computed value",
        );
        expect(
          signals.read(signal),
          equals(42),
          reason: "Signal should store the computed value",
        );
      });

      test("should recompute on tick even without dependency changes", () {
        final signal = Signal<int>(() => 0);
        var computeCount = 0;

        signals.compute<int>(signal, (_, _) {
          return ++computeCount;
        });

        expect(
          signals.read(signal),
          equals(1),
          reason: "Signal should have initial computed value",
        );

        signals.tick();
        expect(
          signals.read(signal),
          equals(2),
          reason:
              "Tick should cause recomputation even without dependency changes",
        );

        signals.tick();
        expect(
          signals.read(signal),
          equals(3),
          reason: "Additional tick should continue recomputation",
        );
      });
    });

    group("Dependencies", () {
      test("should access dependencies from other signals", () {
        final baseSignal = Signal<int>(() => 10);
        final computedSignal = Signal<int>(() => 0);

        signals
          ..set(baseSignal, 5)
          ..compute<int>(computedSignal, (derivedSignals, _) {
            final base = derivedSignals.read(baseSignal);
            return base * 2;
          });

        expect(
          signals.read(computedSignal),
          equals(10),
          reason: "Computed signal should derive from base signal value",
        );

        signals.set(baseSignal, 7);
        expect(
          signals.read(computedSignal),
          equals(14),
          reason: "Changing base signal should update computed signal",
        );
      });

      test(
        "should handle computed signals depending on other computed signals",
        () {
          final baseSignal = Signal<int>(() => 1);
          final computedSignal1 = Signal<int>(() => 0);
          final computedSignal2 = Signal<int>(() => 0);

          signals
            ..set(baseSignal, 2)
            ..compute<int>(computedSignal1, (derivedSignals, _) {
              final base = derivedSignals.read(baseSignal);
              return base * 3;
            })
            ..compute<int>(computedSignal2, (derivedSignals, _) {
              final computed1 = derivedSignals.read(computedSignal1);
              return computed1 + 5;
            });

          expect(
            signals.read(computedSignal1),
            equals(6),
            reason: "First computed signal should derive from base signal",
          );
          expect(
            signals.read(computedSignal2),
            equals(11),
            reason:
                "Second computed signal should derive from first computed signal",
          );

          signals.set(baseSignal, 3);
          expect(
            signals.read(computedSignal1),
            equals(9),
            reason: "Changing base signal should update first computed signal",
          );
          expect(
            signals.read(computedSignal2),
            equals(14),
            reason:
                "Changing base signal should update second computed signal that depends on first",
          );
        },
      );

      test("should properly clean up dependencies when signal is replaced", () {
        final baseSignal = Signal<int>(() => 1);
        final computedSignal = Signal<int>(() => 0);

        signals
          ..set(baseSignal, 5)
          ..compute<int>(computedSignal, (derivedSignals, _) {
            final base = derivedSignals.read(baseSignal);
            return base * 2;
          });

        expect(
          signals.read(computedSignal),
          equals(10),
          reason: "Computed signal should have derived value initially",
        );

        signals.set(computedSignal, 99);

        expect(
          signals.read(computedSignal),
          equals(99),
          reason: "Signal should be replaced with constant value",
        );

        signals.set(baseSignal, 10);
        expect(
          signals.read(computedSignal),
          equals(99),
          reason:
              "Changing base signal should not affect computed signal after replacement",
        );
      });
    });

    group("Listeners and Notifications", () {
      test("should notify listeners when computed value changes", () {
        final signal = Signal<int>(() => 0);
        var computeCount = 0;
        var callbackCount = 0;
        int? lastOldValue;
        int? lastNewValue;

        signals.compute<int>(signal, (_, _) {
          return ++computeCount;
        });

        final subscription = signals.listen<int>(signal, (oldValue, newValue) {
          callbackCount++;
          lastOldValue = oldValue;
          lastNewValue = newValue;
        });

        expect(
          signals.read(signal),
          equals(1),
          reason: "Initial value should be 1",
        );

        signals.tick();

        expect(
          callbackCount,
          equals(1),
          reason: "Tick should cause recomputation and notify listeners",
        );
        expect(
          lastOldValue,
          equals(1),
          reason: "Old value should be previous computed value",
        );
        expect(
          lastNewValue,
          equals(2),
          reason: "New value should be updated computed value",
        );
        expect(
          signals.read(signal),
          equals(2),
          reason: "Signal should have updated value from listener callback",
        );

        subscription.cancel();
      });

      test(
        "should only notify listeners when computed value actually changes",
        () {
          final signal = Signal<int>(() => 0);
          var notificationCount = 0;

          signals
            ..compute<int>(signal, (_, _) => 42)
            ..listen<int>(signal, (oldValue, newValue) {
              notificationCount++;
            });

          expect(
            signals.read(signal),
            equals(42),
            reason: "Signal should have constant computed value",
          );

          signals
            ..tick()
            ..tick()
            ..tick();

          expect(
            notificationCount,
            equals(0),
            reason:
                "Should not trigger notifications since value doesn't change",
          );
          expect(
            signals.read(signal),
            equals(42),
            reason: "Signal should retain constant value after multiple ticks",
          );
        },
      );
    });

    group("Multiple Signals", () {
      test("should handle multiple computed signals", () {
        final signal1 = Signal<int>(() => 0);
        final signal2 = Signal<int>(() => 0);
        var compute1Count = 0;
        var compute2Count = 0;

        signals
          ..compute<int>(signal1, (_, _) {
            compute1Count++;
            return compute1Count * 10;
          })
          ..compute<int>(signal2, (_, _) {
            compute2Count++;
            return compute2Count * 100;
          });

        expect(
          signals.read(signal1),
          equals(10),
          reason: "First signal should have initial computed value",
        );
        expect(
          signals.read(signal2),
          equals(100),
          reason: "Second signal should have initial computed value",
        );

        signals.tick();

        expect(
          signals.read(signal1),
          equals(20),
          reason: "First signal should update after tick",
        );
        expect(
          signals.read(signal2),
          equals(200),
          reason: "Second signal should update after tick",
        );
        expect(
          compute1Count,
          equals(2),
          reason: "First compute function should be called twice",
        );
        expect(
          compute2Count,
          equals(2),
          reason: "Second compute function should be called twice",
        );
      });

      test("should work with different data types", () {
        final stringSignal = Signal<String>(() => "");
        final doubleSignal = Signal<double>(() => 0.0);
        final boolSignal = Signal<bool>(() => false);

        var tickCount = 0;

        signals
          ..compute<String>(stringSignal, (_, _) {
            tickCount++;
            return "tick_$tickCount";
          })
          ..compute<double>(doubleSignal, (_, _) {
            return tickCount * 1.5;
          })
          ..compute<bool>(boolSignal, (_, _) {
            return tickCount.isEven;
          });

        expect(
          signals.read(stringSignal),
          equals("tick_1"),
          reason: "String signal should have initial computed value",
        );
        expect(
          signals.read(doubleSignal),
          equals(1.5),
          reason: "Double signal should have initial computed value",
        );
        expect(
          signals.read(boolSignal),
          equals(false),
          reason: "Bool signal should have initial computed value",
        );

        signals.tick();

        expect(
          signals.read(stringSignal),
          equals("tick_2"),
          reason: "String signal should update after tick",
        );
        expect(
          signals.read(doubleSignal),
          equals(3.0),
          reason: "Double signal should update after tick",
        );
        expect(
          signals.read(boolSignal),
          equals(true),
          reason: "Bool signal should update after tick",
        );
      });
    });

    group("Old Value Handling", () {
      test("should provide old value to compute callback", () {
        final signal = Signal<int>(() => 0);
        final oldValues = <int?>[];

        signals.compute<int>(signal, (_, oldValue) {
          oldValues.add(oldValue);
          return oldValues.length;
        });

        expect(
          signals.read(signal),
          equals(1),
          reason: "Signal should have initial value from compute function",
        );
        expect(
          oldValues,
          equals([0]),
          reason: "Initial computation should have default value as old value",
        );

        signals.tick();
        expect(
          signals.read(signal),
          equals(2),
          reason: "Signal should update to second computed value after tick",
        );
        expect(
          oldValues,
          equals([0, 1]),
          reason: "Tick should provide previous value as old value",
        );

        signals.tick();
        expect(
          signals.read(signal),
          equals(3),
          reason: "Signal should update to third computed value after tick",
        );
        expect(
          oldValues,
          equals([0, 1, 2]),
          reason: "Subsequent ticks should continue providing previous values",
        );
      });

      test("should handle old value in dependency-based computations", () {
        final baseSignal = Signal<int>(() => 1);
        final computedSignal = Signal<String>(() => "");
        final computationLog = <String>[];

        signals
          ..set(baseSignal, 5)
          ..compute<String>(computedSignal, (derivedSignals, oldValue) {
            final base = derivedSignals.read(baseSignal);
            final result = "base:$base,old:$oldValue";
            computationLog.add(result);
            return result;
          });

        expect(
          signals.read(computedSignal),
          equals("base:5,old:"),
          reason:
              "Computed signal should have initial value with empty old value",
        );
        expect(
          computationLog,
          equals(["base:5,old:"]),
          reason: "Computation log should record initial computation",
        );

        signals.set(baseSignal, 7);
        expect(
          signals.read(computedSignal),
          equals("base:7,old:base:5,old:"),
          reason:
              "Changing base signal should provide previous computed value as old value",
        );
        expect(
          computationLog,
          equals(["base:5,old:", "base:7,old:base:5,old:"]),
          reason:
              "Computation log should track all computations with their old values",
        );
      });
    });

    group("Debouncing", () {
      test("should debounce computations when debounceTime is provided", () {
        final signal = Signal<int>(() => 0);
        var computeCount = 0;

        signals.compute<int>(
          signal,
          (_, _) => ++computeCount,
          debounceTime: 100.milliseconds,
        );

        expect(
          signals.read(signal),
          equals(1),
          reason: "Signal should have initial computed value with debouncing",
        );

        signals.tick();
        expect(
          signals.read(signal),
          equals(1),
          reason: "Tick immediately should not recompute due to debouncing",
        );
        expect(
          computeCount,
          equals(1),
          reason: "Compute function should be called once initially",
        );

        signals
          ..tick()
          ..tick();
        expect(
          signals.read(signal),
          equals(1),
          reason: "Multiple ticks in quick succession should not recompute",
        );
        expect(
          computeCount,
          equals(1),
          reason:
              "Compute function should not be called during debounce period",
        );
      });

      test("should recompute after debounce time has elapsed", () {
        final signal = Signal<int>(() => 0);
        var computeCount = 0;

        signals.compute<int>(
          signal,
          (_, _) => ++computeCount,
          debounceTime: 50.milliseconds,
        );

        expect(
          signals.read(signal),
          equals(1),
          reason: "Signal should have initial computed value",
        );

        signals.tick(60.milliseconds);
        expect(
          signals.read(signal),
          equals(2),
          reason: "After debounce time has elapsed, tick should recompute",
        );
        expect(
          computeCount,
          equals(2),
          reason: "Compute function should be called again after debounce time",
        );
      });

      test("should not debounce when debounceTime is not provided", () {
        final signal = Signal<int>(() => 0);
        var computeCount = 0;

        signals.compute<int>(signal, (_, _) => ++computeCount);

        expect(
          signals.read(signal),
          equals(1),
          reason: "Signal should have initial computed value",
        );

        signals.tick();
        expect(
          signals.read(signal),
          equals(2),
          reason:
              "Tick should cause immediate recomputation when debouncing is not enabled",
        );

        signals.tick();
        expect(
          signals.read(signal),
          equals(3),
          reason: "Signal should continue updating without debounce",
        );
      });

      test("should handle dependencies with debouncing", () {
        final baseSignal = Signal<int>(() => 1);
        final computedSignal = Signal<int>(() => 0);
        var computeCount = 0;

        signals
          ..set(baseSignal, 5)
          ..compute<int>(computedSignal, (derivedSignals, _) {
            computeCount++;
            final base = derivedSignals.read(baseSignal);
            return base * 2;
          }, debounceTime: 50.milliseconds);

        expect(
          signals.read(computedSignal),
          equals(10),
          reason: "Computed signal should have initial derived value",
        );
        expect(
          computeCount,
          equals(1),
          reason: "Compute function should be called once initially",
        );

        signals.set(baseSignal, 7);
        expect(
          signals.read(computedSignal),
          equals(14),
          reason:
              "Changing dependency should trigger recomputation immediately",
        );
        expect(
          computeCount,
          equals(2),
          reason:
              "Compute function should be called again after dependency change",
        );

        signals.tick();
        expect(
          signals.read(computedSignal),
          equals(14),
          reason: "Subsequent ticks should be debounced",
        );
        expect(
          computeCount,
          equals(2),
          reason:
              "Compute function should not be called during debounce period",
        );

        signals.tick(60.milliseconds);
        expect(
          signals.read(computedSignal),
          equals(14),
          reason: "After debounce time, tick should recompute",
        );
        expect(
          computeCount,
          equals(3),
          reason:
              "Compute function should be called after debounce time elapses",
        );
      });
    });
  });
}
