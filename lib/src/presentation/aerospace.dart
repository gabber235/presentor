import "dart:convert";
import "dart:io";

import "package:flutter/foundation.dart";

/// A window and the AeroSpace monitor it should be on.
typedef AeroSpacePlacement = ({int window, int monitor});

/// The AeroSpace tiling window manager, reached through its command line.
///
/// AeroSpace owns where windows go: it moves back any window that an app
/// moves to another monitor or stretches over a screen itself. So while it
/// runs, presenting asks AeroSpace to move each window and fill its monitor.
/// Window ids are macOS window numbers (`NSWindow.windowNumber`), and each
/// monitor knows its place in AppKit's list of screens (`NSScreen.screens`).
class AeroSpace {
  /// AeroSpace reached through [run], which runs its command line with the
  /// given arguments and returns what it printed, or throws when the command
  /// fails. Commands that change nothing, such as moving a window to the
  /// monitor it is on, succeed.
  const AeroSpace(this.run);

  /// Finds the running manager on PATH or in the standard installation
  /// folders that Finder and the Dock omit from an app's PATH.
  static Future<AeroSpace?> find({
    Future<ProcessResult> Function(String, List<String>) execute = Process.run,
  }) async {
    for (final executable in const [
      "aerospace",
      "/run/current-system/sw/bin/aerospace",
      "/opt/homebrew/bin/aerospace",
      "/usr/local/bin/aerospace",
    ]) {
      final manager = AeroSpace((arguments) async {
        final result = await execute(executable, arguments);
        if (result.exitCode != 0) {
          throw ProcessException(
            executable,
            arguments,
            "${result.stderr}".trim(),
            result.exitCode,
          );
        }
        return "${result.stdout}";
      });
      try {
        if ((await manager.monitors()).isNotEmpty) return manager;
      } on ProcessException {
        continue;
      } on FormatException {
        continue;
      }
    }
    return null;
  }

  /// Runs the AeroSpace command line with the given arguments and returns what it printed.
  final Future<String> Function(List<String> arguments) run;

  /// The id of each monitor by the place of its screen in AppKit's list of
  /// screens, counting from 0.
  Future<Map<int, int>> monitors() async => parseMonitors(
    await run([
      "list-monitors",
      "--json",
      "--format",
      "%{monitor-id} %{monitor-appkit-nsscreen-screens-id}",
    ]),
  );

  /// Runs [commands] in order.
  Future<void> runAll(List<List<String>> commands) async {
    for (final command in commands) {
      await run(command);
    }
  }

  /// Reads the monitor ids by the place of their screen from
  /// `aerospace list-monitors --json`, which counts screens from 1.
  @visibleForTesting
  static Map<int, int> parseMonitors(String json) => {
    for (final monitor in (jsonDecode(json) as List).cast<Map>())
      (monitor["monitor-appkit-nsscreen-screens-id"] as int) - 1:
          monitor["monitor-id"] as int,
  };

  /// The commands that show [slides] and [presenter] each filling its
  /// monitor, with the presenter focused so the pointer stays off the slides.
  ///
  /// Monitors go by id: AeroSpace reads a monitor name as a regular
  /// expression, and names such as "Sidecar Display (AirPlay)" hold
  /// parentheses.
  static List<List<String>> presentCommands({
    required AeroSpacePlacement slides,
    AeroSpacePlacement? presenter,
  }) => [
    for (final (:window, :monitor) in [slides, ?presenter]) ...[
      ["move-node-to-monitor", "--window-id", "$window", "$monitor"],
      // Patch: when the slides and the presenter swap monitors, AeroSpace
      // (0.21.3) keeps the old size of the second window it moves and puts
      // it back after every resize, so that window overflows its new
      // monitor. Floating and tiling it again makes AeroSpace lay it out
      // anew. TODO: remove once a swap (X) fills both monitors without these
      // two commands.
      ["layout", "floating", "--window-id", "$window"],
      ["layout", "tiling", "--window-id", "$window"],
      ["fullscreen", "on", "--window-id", "$window", "--no-outer-gaps"],
    ],
    ["focus", "--window-id", "${(presenter ?? slides).window}"],
  ];

  /// The commands that tile [slides] and [presenter] again on the [home]
  /// monitor, where the slides were when presenting started.
  static List<List<String>> stopCommands({
    required int slides,
    required int home,
    int? presenter,
  }) => [
    for (final window in [slides, ?presenter]) ...[
      ["fullscreen", "off", "--window-id", "$window"],
      ["move-node-to-monitor", "--window-id", "$window", "$home"],
    ],
    ["focus", "--window-id", "$slides"],
  ];
}
