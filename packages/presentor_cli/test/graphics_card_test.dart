@TestOn("linux")
library;

import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/deck/graphics_card.dart";
import "package:test/test.dart";

void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync("screens"));
  tearDown(() => folder.deleteSync(recursive: true));

  Future<void> listenAt(String name) async {
    final path = p.join(folder.path, name);
    final address = InternetAddress(path, type: InternetAddressType.unix);
    final server = await ServerSocket.bind(address, 0);
    addTearDown(server.close);
    server.listen((line) => line.destroy());
  }

  Future<Map<String, String>?> desktopOf(Map<String, String> more) =>
      GraphicsCard.desktopOf({"XDG_RUNTIME_DIR": folder.path, ...more});

  test("the desktop that a shell names is the one to draw on", () async {
    await listenAt("wayland-0");
    expect(
      await desktopOf({"WAYLAND_DISPLAY": "wayland-0"}),
      isEmpty,
      reason: "The app gets there by itself",
    );
  });

  test("a shell that names none or a desktop that is gone finds it", () async {
    await listenAt("wayland-1");
    for (final more in [
      const <String, String>{},
      {"WAYLAND_DISPLAY": "wayland-7"},
      {"DISPLAY": ":987"},
    ]) {
      expect(await desktopOf(more), {
        "WAYLAND_DISPLAY": "wayland-1",
      }, reason: "The one that answers counts, also with $more");
    }
  });

  test("a desktop that does not answer or is elsewhere is none", () async {
    File(p.join(folder.path, "wayland-0")).createSync();
    for (final more in [
      const <String, String>{},
      {"WAYLAND_DISPLAY": "wayland-0"},
      {"DISPLAY": "localhost:10.0"},
      {"XDG_RUNTIME_DIR": ""},
    ]) {
      expect(
        await desktopOf(more),
        isNull,
        reason: "A screen has to be made up with $more",
      );
    }
  });
}
