import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:network_switch/network_switch.dart";
import "package:presentor_3d/src/render/pace.dart";
import "package:presentor_test/presentor_test.dart";

/// Keeps pictures of the moments in LOOK, such as `0:1:1600,1:0:2000` for
/// slide, stage and milliseconds.
void main() {
  setUpAll(loadAppFonts);
  Pace.shared.dots = double.parse(Platform.environment["DOTS"] ?? ".35");
  final moments = Platform.environment["LOOK"] ?? "0:0:0";
  testWidgets("looks", (tester) async {
    for (final moment in moments.split(",")) {
      final [slide, stage, time] = moment.split(":").map(int.parse).toList();
      final watch = Stopwatch()..start();
      final take = await tester.take(networkSwitchDeck, slide);
      await take.seek(
        stage: stage,
        time: Duration(milliseconds: time),
      );
      File("/src/out/look_${slide}_${stage}_$time.png")
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(await take.png());
      debugPrint(
        "LOOK $moment in ${watch.elapsedMilliseconds} ms "
        "${tester.takeException()}",
      );
    }
  });
}
