import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

void main() {
  group("Signal", () {
    group("Creation", () {
      test("should create signal with constant value", () {
        final signal = Signal.constant(42);
        final signals = Signals();

        expect(
          signals.read(signal),
          equals(42),
          reason: "Signal should return constant value",
        );
      });

      test("should create signal with dynamic value", () {
        var callCount = 0;
        final signal = Signal<int>(() {
          callCount++;
          return 42;
        });
        final signals = Signals();

        expect(
          signals.read(signal),
          equals(42),
          reason: "Signal should evaluate dynamic value on first read",
        );
        expect(
          callCount,
          equals(1),
          reason: "Dynamic value function should be called once",
        );
      });

      test("should handle different data types", () {
        final signals = Signals();
        final intSignal = Signal.constant(42);
        final stringSignal = Signal.constant("hello");
        final doubleSignal = Signal.constant(3.14);
        final boolSignal = Signal.constant(true);

        expect(
          signals.read(intSignal),
          equals(42),
          reason: "Int signal should return correct integer value",
        );
        expect(
          signals.read(stringSignal),
          equals("hello"),
          reason: "String signal should return correct string value",
        );
        expect(
          signals.read(doubleSignal),
          equals(3.14),
          reason: "Double signal should return correct double value",
        );
        expect(
          signals.read(boolSignal),
          equals(true),
          reason: "Bool signal should return correct boolean value",
        );
      });
    });

    group("Identity", () {
      test("should have unique identity even with same default value", () {
        final signal1 = Signal.constant(42);
        final signal2 = Signal.constant(42);

        expect(
          signal1,
          isNot(equals(signal2)),
          reason: "Signals with same default value should have unique identity",
        );
        expect(
          signal1.hashCode,
          isNot(equals(signal2.hashCode)),
          reason:
              "Signals should have different hash codes for unique identity",
        );
      });

      test("should work as map keys", () {
        final signal1 = Signal.constant(10);
        final signal2 = Signal.constant(20);
        final map = <Signal<int>, String>{};

        expect(
          map.containsKey(signal1),
          isFalse,
          reason: "Map should not contain signal1 before adding it",
        );
        expect(
          map.containsKey(signal2),
          isFalse,
          reason: "Map should not contain signal2 before adding it",
        );

        map[signal1] = "first";
        map[signal2] = "second";

        expect(
          map[signal1],
          equals("first"),
          reason: "Map should return correct value for first signal",
        );
        expect(
          map[signal2],
          equals("second"),
          reason: "Map should return correct value for second signal",
        );
        expect(
          map.length,
          equals(2),
          reason: "Map should contain both signals as separate keys",
        );
      });

      test("should maintain identity across function calls", () {
        final signal = Signal.constant(42);
        final map = <Signal<int>, int>{};

        map[signal] = 1;
        expect(
          map[signal],
          equals(1),
          reason: "Map should return initial value for signal",
        );

        map[signal] = 2;
        expect(
          map[signal],
          equals(2),
          reason: "Map should return updated value for same signal",
        );
        expect(
          map.length,
          equals(1),
          reason: "Map should still contain only one entry for same signal",
        );
      });
    });

    group("Edge Cases", () {
      test("should handle null values", () {
        final signals = Signals();
        final signal = Signal<String?>.constant(null);

        expect(
          signals.read(signal),
          isNull,
          reason: "Signal should handle null values correctly",
        );
      });

      test("should handle complex objects", () {
        final signals = Signals();
        final complexObject = {"key": "value", "number": 42};
        final signal = Signal.constant(complexObject);

        expect(
          signals.read(signal),
          equals(complexObject),
          reason: "Signal should return equal complex object",
        );
        expect(
          signals.read(signal),
          same(complexObject),
          reason: "Signal should return same complex object reference",
        );
      });

      test("should handle empty collections", () {
        final signals = Signals();
        final listSignal = Signal<List<int>>.constant([]);
        final mapSignal = Signal<Map<String, int>>.constant({});

        expect(
          signals.read(listSignal),
          isEmpty,
          reason: "List signal should handle empty list correctly",
        );
        expect(
          signals.read(mapSignal),
          isEmpty,
          reason: "Map signal should handle empty map correctly",
        );
      });

      test("should handle very long debug labels", () {
        final longLabel = "x" * 1000;
        final signal = Signal.constant(42, debugLabel: longLabel);

        expect(
          signal.debugLabel,
          equals(longLabel),
          reason: "Signal should handle very long debug labels",
        );
      });
    });

    group("Type Safety", () {
      test("should maintain type safety with generics", () {
        final signals = Signals();
        final intSignal = Signal<int>.constant(42);
        final stringSignal = Signal<String>.constant("hello");

        expect(
          signals.read(intSignal),
          isA<int>(),
          reason: "Int signal should maintain int type safety",
        );
        expect(
          signals.read(stringSignal),
          isA<String>(),
          reason: "String signal should maintain string type safety",
        );
      });

      test("should work with custom classes", () {
        final signals = Signals();
        final customObject = CustomTestClass("test", 123);
        final signal = Signal<CustomTestClass>.constant(customObject);

        expect(
          signals.read(signal),
          equals(customObject),
          reason: "Signal should work with custom class objects",
        );
        expect(
          signals.read(signal).name,
          equals("test"),
          reason: "Custom object should retain name property",
        );
        expect(
          signals.read(signal).value,
          equals(123),
          reason: "Custom object should retain value property",
        );
      });
    });
  });

  group("SignalData", () {
    group("ConstantSignalData", () {
      test("should store and return constant value", () {
        const data = ConstantSignalData(42);

        expect(
          data.value,
          equals(42),
          reason: "ConstantSignalData should store and return constant value",
        );
      });

      test("should include debug label in toString", () {
        const data = ConstantSignalData(42, debugLabel: "test");

        expect(
          data.toString(),
          contains("test"),
          reason: "toString should include debug label",
        );
        expect(
          data.toString(),
          contains("42"),
          reason: "toString should include value",
        );
      });

      test("should handle toString without debug label", () {
        const data = ConstantSignalData(42);

        expect(
          data.toString(),
          contains("42"),
          reason: "toString should include value when no debug label",
        );
        expect(
          data.toString(),
          isNot(contains('""')),
          reason:
              "toString should not include empty quotes without debug label",
        );
      });

      test("should handle different data types", () {
        const intData = ConstantSignalData(42);
        const stringData = ConstantSignalData("hello");
        const boolData = ConstantSignalData(true);

        expect(
          intData.value,
          equals(42),
          reason: "ConstantSignalData should handle int values",
        );
        expect(
          stringData.value,
          equals("hello"),
          reason: "ConstantSignalData should handle string values",
        );
        expect(
          boolData.value,
          equals(true),
          reason: "ConstantSignalData should handle bool values",
        );
      });
    });

    group("DerivedSignalData", () {
      test("should compute initial value", () {
        final data = DerivedSignalData<int>((derivedSignals) => 42, 0);

        expect(
          data.value,
          equals(0),
          reason: "DerivedSignalData should store initial value",
        );
      });

      test("should compute and return new value with dependencies", () {
        final signals = Signals();
        final baseSignal = Signal.constant(10);
        signals.set(baseSignal, 5);

        final data = DerivedSignalData<int>(
          (derivedSignals) => derivedSignals.read(baseSignal) * 2,
          0,
        );

        final result = data.recompute(signals);

        expect(
          result.value,
          equals(10),
          reason: "Recompute result should have computed value",
        );
        expect(
          data.value,
          equals(10),
          reason: "DerivedSignalData should update to computed value",
        );
        expect(
          result.dependencies,
          contains(baseSignal),
          reason: "Recompute result should track dependencies",
        );
      });
      test("should track dependency changes", () {
        final signals = Signals();
        final baseSignal1 = Signal.constant(10);
        final baseSignal2 = Signal.constant(20);

        signals
          ..set(baseSignal1, 5)
          ..set(baseSignal2, 3);

        final data = DerivedSignalData<int>(
          (derivedSignals) => derivedSignals.read(baseSignal1),
          0,
        );

        var result = data.recompute(signals);
        expect(
          result.dependencies,
          equals({baseSignal1}),
          reason: "Result should track current dependencies",
        );
        expect(
          result.additionalDependencies,
          equals({baseSignal1}),
          reason: "Result should track newly added dependencies",
        );
        expect(
          result.removedDependencies,
          isEmpty,
          reason: "Result should have no removed dependencies initially",
        );

        final newData = DerivedSignalData<int>(
          (derivedSignals) => derivedSignals.read(baseSignal2),
          0,
        );
        result = newData.recompute(signals);
        expect(
          result.dependencies,
          equals({baseSignal2}),
          reason: "New data should track different dependencies",
        );
        expect(
          result.additionalDependencies,
          equals({baseSignal2}),
          reason: "New data should track its added dependencies",
        );
        expect(
          result.removedDependencies,
          isEmpty,
          reason: "New data should have no removed dependencies",
        );
      });

      test("should handle multiple dependencies", () {
        final signals = Signals();
        final signal1 = Signal.constant(10);
        final signal2 = Signal.constant(20);

        signals
          ..set(signal1, 3)
          ..set(signal2, 4);

        final data = DerivedSignalData<int>(
          (derivedSignals) =>
              derivedSignals.read(signal1) + derivedSignals.read(signal2),
          0,
        );

        final result = data.recompute(signals);

        expect(
          result.value,
          equals(7),
          reason: "Result should compute sum of multiple dependencies",
        );
        expect(
          result.dependencies,
          containsAll([signal1, signal2]),
          reason: "Result should track all used dependencies",
        );
      });

      test("should handle dependency changes correctly", () {
        final signals = Signals();
        final baseSignal1 = Signal.constant(10);
        final baseSignal2 = Signal.constant(20);

        var callCount = 0;

        signals
          ..set(baseSignal1, 5)
          ..set(baseSignal2, 3);

        final data = DerivedSignalData<int>((derivedSignals) {
          if ((++callCount).isEven) {
            return derivedSignals.read(baseSignal2);
          } else {
            return derivedSignals.read(baseSignal1);
          }
        }, 0);

        var result = data.recompute(signals);
        expect(
          result.value,
          equals(5),
          reason: "First recompute should use first signal",
        );
        expect(
          result.dependencies,
          containsAll([baseSignal1]),
          reason: "First recompute should depend on first signal",
        );
        expect(
          result.additionalDependencies,
          containsAll([baseSignal1]),
          reason: "First recompute should add first signal as dependency",
        );
        expect(
          result.removedDependencies,
          isEmpty,
          reason: "First recompute should not remove any dependencies",
        );

        result = data.recompute(signals);
        expect(
          result.value,
          equals(3),
          reason: "Second recompute should use second signal",
        );
        expect(
          result.dependencies,
          equals({baseSignal2}),
          reason: "Second recompute should depend on second signal only",
        );
        expect(
          result.additionalDependencies,
          equals({baseSignal2}),
          reason: "Second recompute should add second signal as dependency",
        );
        expect(
          result.removedDependencies,
          equals({baseSignal1}),
          reason: "Second recompute should remove first signal dependency",
        );
      });

      test("should include debug label in toString", () {
        final data = DerivedSignalData<int>(
          (derivedSignals) => 42,
          42,
          debugLabel: "derived test",
        );

        expect(
          data.toString(),
          contains("derived test"),
          reason: "DerivedSignalData toString should include debug label",
        );
        expect(
          data.toString(),
          contains("42"),
          reason: "DerivedSignalData toString should include value",
        );
      });
    });
  });
}

class CustomTestClass {
  const CustomTestClass(this.name, this.value);

  final String name;
  final int value;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CustomTestClass &&
          runtimeType == other.runtimeType &&
          name == other.name &&
          value == other.value;

  @override
  int get hashCode => name.hashCode ^ value.hashCode;
}
