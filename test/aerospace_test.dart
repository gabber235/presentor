import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:presentor/src/presentation/aerospace.dart";

void main() {
  group("AeroSpace", () {
    test("a Finder launch finds the running manager outside PATH", () async {
      for (final installed in [
        "aerospace",
        "/run/current-system/sw/bin/aerospace",
        "/opt/homebrew/bin/aerospace",
        "/usr/local/bin/aerospace",
      ]) {
        final manager = await AeroSpace.find(
          execute: (path, args) async {
            if (path != installed) throw ProcessException(path, args);
            if (args.first != "list-monitors") {
              return ProcessResult(1, 1, "", "");
            }
            return ProcessResult(
              1,
              0,
              """[{"monitor-id":7,"monitor-appkit-nsscreen-screens-id":1}]""",
              "",
            );
          },
        );
        expect(
          await manager?.monitors(),
          {0: 7},
          reason:
              "A running installation at $installed must supply the monitors",
        );
      }
    });

    test("a stopped manager leaves placement to AppKit", () async {
      final manager = await AeroSpace.find(
        execute: (_, _) async => ProcessResult(1, 1, "", "server is stopped"),
      );
      expect(
        manager,
        isNull,
        reason: "An installed CLI alone cannot place the windows",
      );
    });

    test("reads monitor ids by the place of their screen", () {
      const json = """
[
  {"monitor-appkit-nsscreen-screens-id": 2, "monitor-id": 1},
  {"monitor-appkit-nsscreen-screens-id": 1, "monitor-id": 2}
]
""";

      expect(
        AeroSpace.parseMonitors(json),
        equals({1: 1, 0: 2}),
        reason:
            "AeroSpace counts AppKit's screens from 1; the app counts them "
            "from 0",
      );
    });

    test("presenting moves each window to its monitor and fills it", () {
      final commands = AeroSpace.presentCommands(
        slides: (window: 8257, monitor: 1),
        presenter: (window: 8264, monitor: 2),
      );

      expect(
        commands,
        equals([
          ["move-node-to-monitor", "--window-id", "8257", "1"],
          ["layout", "floating", "--window-id", "8257"],
          ["layout", "tiling", "--window-id", "8257"],
          ["fullscreen", "on", "--window-id", "8257", "--no-outer-gaps"],
          ["move-node-to-monitor", "--window-id", "8264", "2"],
          ["layout", "floating", "--window-id", "8264"],
          ["layout", "tiling", "--window-id", "8264"],
          ["fullscreen", "on", "--window-id", "8264", "--no-outer-gaps"],
          ["focus", "--window-id", "8264"],
        ]),
        reason:
            "Monitors go by id, since names such as 'Sidecar Display "
            "(AirPlay)' are regular expressions to AeroSpace. Floating and "
            "tiling again makes AeroSpace forget a stale size. The presenter "
            "ends focused, so the pointer stays off the slides",
      );
    });

    test("presenting on one screen only fills it with the slides", () {
      expect(
        AeroSpace.presentCommands(slides: (window: 8257, monitor: 2)),
        equals([
          ["move-node-to-monitor", "--window-id", "8257", "2"],
          ["layout", "floating", "--window-id", "8257"],
          ["layout", "tiling", "--window-id", "8257"],
          ["fullscreen", "on", "--window-id", "8257", "--no-outer-gaps"],
          ["focus", "--window-id", "8257"],
        ]),
      );
    });

    test("stopping leaves fullscreen and brings both windows home", () {
      expect(
        AeroSpace.stopCommands(slides: 8257, presenter: 8264, home: 2),
        equals([
          ["fullscreen", "off", "--window-id", "8257"],
          ["move-node-to-monitor", "--window-id", "8257", "2"],
          ["fullscreen", "off", "--window-id", "8264"],
          ["move-node-to-monitor", "--window-id", "8264", "2"],
          ["focus", "--window-id", "8257"],
        ]),
        reason:
            "Both windows go back to the monitor the slides were on when the "
            "talk started, also after a swap",
      );
    });
  });
}
