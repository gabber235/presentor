import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/playback_meter.dart";

void main() {
  testWidgets("warns about a stalled output, not quiet audio", (tester) async {
    var clock = Duration.zero;
    var active = true;
    final output = PlaybackOutput();
    addTearDown(output.dispose);
    await tester.pumpWidget(MaterialApp(home: PlaybackMeter(output: output)));
    output.connect(
      read: () => (clock: clock, active: active, peak: 0.0),
      visualize: (_) {},
    );
    for (var i = 0; i < 12; i++) {
      clock += 100.ms;
      await tester.pump(100.ms);
    }
    expect(
      find.text("Check audio output"),
      findsNothing,
      reason: "A quiet passage still advances the audio clock",
    );
    await tester.pump(1200.ms);
    expect(
      find.text("Check audio output"),
      findsOneWidget,
      reason: "Active playback needs a device receiving samples",
    );
    clock += 100.ms;
    await tester.pump(100.ms);
    expect(
      find.text("Check audio output"),
      findsNothing,
      reason: "A recovered audio clock clears the warning",
    );
    active = false;
    await tester.pump(1200.ms);
    expect(
      find.text("Check audio output"),
      findsNothing,
      reason: "An idle engine may sleep",
    );
    await tester.pumpWidget(const SizedBox());
  });
}
