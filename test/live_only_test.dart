import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

void main() {
  testWidgets("shows live content unless live mode is off", (tester) async {
    const content = LiveOnly(label: "Rive cat", child: Text("meow"));

    await tester.pumpWidget(const MaterialApp(home: content));
    expect(
      find.text("meow"),
      findsOneWidget,
      reason: "Live content should show by default",
    );

    await tester.pumpWidget(
      const MaterialApp(home: LiveMode(enabled: false, child: content)),
    );
    expect(
      find.text("meow"),
      findsNothing,
      reason: "Live content should not be built while live mode is off",
    );
    expect(
      find.text("Rive cat"),
      findsOneWidget,
      reason: "The placeholder should name what it stands in for",
    );
  });
}
