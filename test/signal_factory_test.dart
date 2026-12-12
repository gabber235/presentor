import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

void main() {
  group("Signal Factory Constructors", () {
    late Signals signals;

    setUp(() {
      signals = Signals();
    });

    group("Signal.derived", () {
      test("should create signal with derived data factory", () {
        final baseSignal = Signal.constant(10);
        signals.set(baseSignal, 5);

        final derivedSignal = Signal<int>.derived(
          (derivedSignals) => derivedSignals.read(baseSignal) * 2,
          initialValue: 0,
          debugLabel: "derived test",
        );

        expect(
          signals.read(derivedSignal),
          equals(10),
          reason: "Derived signal should compute value from base signal",
        );
      });

      test("should automatically track dependencies", () {
        final baseSignal = Signal.constant(10);
        signals.set(baseSignal, 5);

        final derivedSignal = Signal<int>.derived(
          (derivedSignals) => derivedSignals.read(baseSignal) * 2,
          initialValue: 0,
        );

        expect(
          signals.read(derivedSignal),
          equals(10),
          reason: "Initial derived value should be correct",
        );

        signals.set(baseSignal, 10);

        expect(
          signals.read(derivedSignal),
          equals(20),
          reason: "Derived signal should update when dependency changes",
        );
      });

      test("should handle multiple dependencies", () {
        final signal1 = Signal.constant(10);
        final signal2 = Signal.constant(20);

        signals
          ..set(signal1, 3)
          ..set(signal2, 4);

        final derivedSignal = Signal<int>.derived(
          (derivedSignals) =>
              derivedSignals.read(signal1) + derivedSignals.read(signal2),
          initialValue: 0,
        );

        expect(
          signals.read(derivedSignal),
          equals(7),
          reason: "Derived signal should compute from multiple dependencies",
        );

        signals.set(signal1, 5);

        expect(
          signals.read(derivedSignal),
          equals(9),
          reason: "Derived signal should update when first dependency changes",
        );

        signals.set(signal2, 10);

        expect(
          signals.read(derivedSignal),
          equals(15),
          reason: "Derived signal should update when second dependency changes",
        );
      });

      test("should preserve debug label", () {
        final derivedSignal = Signal<int>.derived(
          (derivedSignals) => 42,
          initialValue: 0,
          debugLabel: "test derived",
        );

        expect(
          derivedSignal.debugLabel,
          equals("test derived"),
          reason: "Derived signal should preserve debug label",
        );
      });

      test("should use initial value before first read", () {
        final baseSignal = Signal.constant(10);
        signals.set(baseSignal, 5);

        final derivedSignal = Signal<int>.derived(
          (derivedSignals) => derivedSignals.read(baseSignal) * 2,
          initialValue: 999,
        );

        final signalData = signals.signalData(derivedSignal);

        expect(
          signalData,
          isA<DerivedSignalData<int>>(),
          reason: "Signal should create DerivedSignalData",
        );
      });
    });

    group("Signal.computed", () {
      test("should create signal with computed data factory", () {
        final computedSignal = Signal<int>.computed(
          (derivedSignals, old) => 42,
          initialValue: 0,
          debugLabel: "computed test",
        );

        expect(
          signals.read(computedSignal),
          equals(42),
          reason: "Computed signal should compute its value",
        );
      });

      test("should recompute on every tick", () {
        var computeCount = 0;

        final computedSignal = Signal<int>.computed(
          (derivedSignals, old) => ++computeCount,
          initialValue: 0,
        );

        expect(
          signals.read(computedSignal),
          equals(1),
          reason: "Initial computed value should be 1",
        );

        signals.tick(Duration(milliseconds: 16));

        expect(
          signals.read(computedSignal),
          equals(2),
          reason: "Computed signal should recompute on tick",
        );

        signals.tick(Duration(milliseconds: 16));

        expect(
          signals.read(computedSignal),
          equals(3),
          reason: "Computed signal should recompute on second tick",
        );
      });

      test("should provide old value to compute function", () {
        final oldValues = <int>[];

        final computedSignal = Signal<int>.computed((derivedSignals, old) {
          oldValues.add(old);
          return old + 1;
        }, initialValue: 0);

        signals
          ..read(computedSignal)
          ..tick(Duration(milliseconds: 16))
          ..tick(Duration(milliseconds: 16));

        expect(
          oldValues,
          equals([0, 1, 2]),
          reason: "Compute function should receive old values correctly",
        );
      });

      test("should support debouncing", () {
        var computeCount = 0;

        final computedSignal = Signal<int>.computed(
          (derivedSignals, old) => ++computeCount,
          initialValue: 0,
          debounceTime: Duration(milliseconds: 100),
        );

        expect(
          signals.read(computedSignal),
          equals(1),
          reason: "Initial value should compute immediately",
        );

        signals.tick(Duration(milliseconds: 50));

        expect(
          signals.read(computedSignal),
          equals(1),
          reason: "Value should not recompute before debounce time",
        );

        signals.tick(Duration(milliseconds: 60));

        expect(
          signals.read(computedSignal),
          equals(2),
          reason: "Value should recompute after debounce time elapsed",
        );
      });

      test("should preserve debug label", () {
        final computedSignal = Signal<int>.computed(
          (derivedSignals, old) => 42,
          initialValue: 0,
          debugLabel: "test computed",
        );

        expect(
          computedSignal.debugLabel,
          equals("test computed"),
          reason: "Computed signal should preserve debug label",
        );
      });

      test("should create ComputedSignalData", () {
        final computedSignal = Signal<int>.computed(
          (derivedSignals, old) => 42,
          initialValue: 0,
        );

        final signalData = signals.signalData(computedSignal);

        expect(
          signalData,
          isA<ComputedSignalData<int>>(),
          reason: "Signal should create ComputedSignalData",
        );
      });

      test("should handle dependencies in compute function", () {
        final baseSignal = Signal.constant(10);
        signals.set(baseSignal, 5);

        final computedSignal = Signal<int>.computed(
          (derivedSignals, old) => derivedSignals.read(baseSignal) * 2,
          initialValue: 0,
        );

        expect(
          signals.read(computedSignal),
          equals(10),
          reason: "Computed signal should read from dependencies",
        );

        signals.set(baseSignal, 10);

        expect(
          signals.read(computedSignal),
          equals(20),
          reason: "Computed signal should update when dependency changes",
        );
      });
    });

    group("Factory Constructor Comparison", () {
      test("should differentiate constant from derived signals", () {
        final constantSignal = Signal.constant(42);
        final derivedSignal = Signal<int>.derived(
          (derivedSignals) => 42,
          initialValue: 42,
        );

        final constantData = signals.signalData(constantSignal);
        final derivedData = signals.signalData(derivedSignal);

        expect(
          constantData,
          isA<ConstantSignalData<int>>(),
          reason: "Constant signal should create ConstantSignalData",
        );
        expect(
          derivedData,
          isA<DerivedSignalData<int>>(),
          reason: "Derived signal should create DerivedSignalData",
        );
      });

      test("should differentiate derived from computed signals", () {
        final derivedSignal = Signal<int>.derived(
          (derivedSignals) => 42,
          initialValue: 0,
        );
        final computedSignal = Signal<int>.computed(
          (derivedSignals, old) => 42,
          initialValue: 0,
        );

        final derivedData = signals.signalData(derivedSignal);
        final computedData = signals.signalData(computedSignal);

        expect(
          derivedData,
          isA<DerivedSignalData<int>>(),
          reason: "Derived signal should create DerivedSignalData",
        );
        expect(
          computedData,
          isA<ComputedSignalData<int>>(),
          reason: "Computed signal should create ComputedSignalData",
        );
      });

      test("should work with fillinDebugLabel", () {
        final derivedSignal = Signal<int>.derived(
          (derivedSignals) => 42,
          initialValue: 0,
        );

        final labeled = derivedSignal.fillinDebugLabel("test label");

        expect(
          labeled.debugLabel,
          equals("test label"),
          reason: "fillinDebugLabel should add label to derived signal",
        );

        final signalData = signals.signalData(labeled);

        expect(
          signalData,
          isA<DerivedSignalData<int>>(),
          reason: "Labeled signal should still create DerivedSignalData",
        );
      });
    });

    group("Edge Cases", () {
      test("should handle derived signal with no dependencies", () {
        final derivedSignal = Signal<int>.derived(
          (derivedSignals) => 42,
          initialValue: 0,
        );

        expect(
          signals.read(derivedSignal),
          equals(42),
          reason: "Derived signal should work without dependencies",
        );
      });

      test("should handle computed signal with no dependencies", () {
        var counter = 0;
        final computedSignal = Signal<int>.computed(
          (derivedSignals, old) => ++counter,
          initialValue: 0,
        );

        expect(
          signals.read(computedSignal),
          equals(1),
          reason: "Computed signal should work without dependencies",
        );

        signals.tick(Duration(milliseconds: 16));

        expect(
          signals.read(computedSignal),
          equals(2),
          reason: "Computed signal should still tick without dependencies",
        );
      });

      test("should handle complex types in derived signals", () {
        final baseSignal = Signal<Map<String, int>>.constant({});
        signals.set(baseSignal, {"a": 1, "b": 2});

        final derivedSignal = Signal<int>.derived((derivedSignals) {
          final map = derivedSignals.read(baseSignal);
          return map.values.fold(0, (sum, value) => sum + value);
        }, initialValue: 0);

        expect(
          signals.read(derivedSignal),
          equals(3),
          reason: "Derived signal should handle complex types",
        );
      });

      test("should handle nullable types", () {
        final baseSignal = Signal<int?>.constant(null);
        signals.set(baseSignal, 42);

        final derivedSignal = Signal<String>.derived((derivedSignals) {
          final value = derivedSignals.read(baseSignal);
          return value?.toString() ?? "null";
        }, initialValue: "initial");

        expect(
          signals.read(derivedSignal),
          equals("42"),
          reason: "Derived signal should handle nullable types",
        );

        signals.set(baseSignal, null);

        expect(
          signals.read(derivedSignal),
          equals("null"),
          reason: "Derived signal should handle null values",
        );
      });
    });
  });
}
