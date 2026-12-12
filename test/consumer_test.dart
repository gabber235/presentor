import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

void main() {
  group("ConsumerStatefulElement subscriptions", () {
    late Signals signals;
    late Signal<int> counter;

    setUp(() {
      signals = Signals();
      counter = Signal.constant(0, debugLabel: "counter");
    });

    testWidgets("cancels its subscriptions when unmounted", (tester) async {
      await tester.pumpWidget(
        presentationHarness(
          signals,
          ConsumerBuilder(
            builder: (context, ref) => Text("${ref.watch(counter)}"),
          ),
        ),
      );
      expect(
        signals.subscriptionCount,
        equals(1),
        reason:
            "A mounted consumer should hold one subscription per watched signal",
      );

      await tester.pumpWidget(presentationHarness(signals, const SizedBox()));

      expect(
        signals.subscriptionCount,
        equals(0),
        reason:
            "Unmounting a consumer must cancel its subscriptions instead of leaking them",
      );
    });

    testWidgets("keeps one subscription when a signal is watched twice", (
      tester,
    ) async {
      await tester.pumpWidget(
        presentationHarness(
          signals,
          ConsumerBuilder(
            builder: (context, ref) =>
                Text("${ref.watch(counter)} ${ref.watch(counter)}"),
          ),
        ),
      );

      expect(
        signals.subscriptionCount,
        equals(1),
        reason:
            "Watching the same signal twice must not leave an orphaned subscription",
      );
    });

    testWidgets("does not accumulate subscriptions across rebuilds", (
      tester,
    ) async {
      await tester.pumpWidget(
        presentationHarness(
          signals,
          ConsumerBuilder(
            builder: (context, ref) => Text("${ref.watch(counter)}"),
          ),
        ),
      );

      for (var value = 1; value <= 5; value++) {
        signals.set(counter, value);
        await tester.pump();
      }

      expect(
        find.text("5"),
        findsOneWidget,
        reason: "The consumer should rebuild with the latest value",
      );
      expect(
        signals.subscriptionCount,
        equals(1),
        reason:
            "Rebuilding should reuse or replace subscriptions, not add more",
      );
    });

    testWidgets("drops subscriptions for signals it no longer watches", (
      tester,
    ) async {
      final useCounter = Signal.constant(true, debugLabel: "use_counter");
      final other = Signal.constant(10, debugLabel: "other");

      await tester.pumpWidget(
        presentationHarness(
          signals,
          ConsumerBuilder(
            builder: (context, ref) {
              final value = ref.watch(useCounter)
                  ? ref.watch(counter)
                  : ref.watch(other);
              return Text("$value");
            },
          ),
        ),
      );
      expect(
        signals.subscriptionCount,
        equals(2),
        reason: "The consumer watches the flag and the counter",
      );

      signals.set(useCounter, false);
      await tester.pump();

      expect(
        signals.subscriptionCount,
        equals(2),
        reason: "The counter subscription should be replaced by the other one",
      );

      signals.set(counter, 99);
      await tester.pump();
      expect(
        find.text("10"),
        findsOneWidget,
        reason: "Changes to a signal that is no longer watched must not matter",
      );
    });
  });

  group("WidgetRef", () {
    late Signals signals;
    late Signal<int> counter;

    setUp(() {
      signals = Signals();
      counter = Signal.constant(0, debugLabel: "counter");
    });

    testWidgets("read does not rebuild on changes", (tester) async {
      var builds = 0;
      await tester.pumpWidget(
        presentationHarness(
          signals,
          ConsumerBuilder(
            builder: (context, ref) {
              builds++;
              return Text("${ref.read(counter)}");
            },
          ),
        ),
      );

      signals.set(counter, 1);
      await tester.pump();

      expect(
        builds,
        equals(1),
        reason: "ref.read should not subscribe the widget to the signal",
      );
      expect(
        signals.subscriptionCount,
        equals(0),
        reason: "ref.read should not create subscriptions",
      );
    });

    testWidgets("set and updateSignal change the value for watchers", (
      tester,
    ) async {
      late WidgetRef widgetRef;
      await tester.pumpWidget(
        presentationHarness(
          signals,
          ConsumerBuilder(
            builder: (context, ref) {
              widgetRef = ref;
              return Text("value ${ref.watch(counter)}");
            },
          ),
        ),
      );

      widgetRef.set(counter, 5);
      await tester.pump();
      expect(
        find.text("value 5"),
        findsOneWidget,
        reason: "ref.set should update watchers",
      );

      widgetRef.updateSignal(counter, (value) => value * 2);
      await tester.pump();
      expect(
        find.text("value 10"),
        findsOneWidget,
        reason: "ref.updateSignal should apply the update to the current value",
      );
    });

    testWidgets("compute recomputes on every tick by default", (tester) async {
      late WidgetRef widgetRef;
      await tester.pumpWidget(
        presentationHarness(
          signals,
          ConsumerBuilder(
            builder: (context, ref) {
              widgetRef = ref;
              return const SizedBox();
            },
          ),
        ),
      );

      final ticks = Signal.constant(0, debugLabel: "ticks");
      widgetRef.compute<int>(ticks, (_, old) => old + 1);
      final initial = signals.read(ticks);
      signals
        ..tick(16.ms)
        ..tick(16.ms);

      expect(
        signals.read(ticks),
        equals(initial + 2),
        reason:
            "Through the WidgetRef interface compute should not be debounced by default",
      );
    });

    testWidgets("throws when used after the widget was disposed", (
      tester,
    ) async {
      late WidgetRef widgetRef;
      await tester.pumpWidget(
        presentationHarness(
          signals,
          ConsumerBuilder(
            builder: (context, ref) {
              widgetRef = ref;
              return const SizedBox();
            },
          ),
        ),
      );
      await tester.pumpWidget(presentationHarness(signals, const SizedBox()));

      expect(
        () => widgetRef.read(counter),
        throwsStateError,
        reason: "Using ref after dispose is a programming error",
      );
    });

    testWidgets("ConsumerState exposes ref to stateful widgets", (
      tester,
    ) async {
      await tester.pumpWidget(
        presentationHarness(signals, _StatefulCounter(signal: counter)),
      );
      signals.set(counter, 3);
      await tester.pump();

      expect(
        find.text("stateful 3"),
        findsOneWidget,
        reason: "A ConsumerState should rebuild when a watched signal changes",
      );
    });
  });
}

class _StatefulCounter extends ConsumerStatefulWidget {
  const _StatefulCounter({required this.signal});

  final Signal<int> signal;

  @override
  ConsumerState<_StatefulCounter> createState() => _StatefulCounterState();
}

class _StatefulCounterState extends ConsumerState<_StatefulCounter> {
  @override
  Widget build(BuildContext context) =>
      Text("stateful ${ref.watch(widget.signal)}");
}
