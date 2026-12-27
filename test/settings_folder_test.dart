import "package:flutter_test/flutter_test.dart";
import "package:presentor/src/platform/settings_folder.dart";

void main() {
  const data = (name: "XDG_DATA_HOME", home: ".local/share");

  test("a Linux desktop keeps large files out of its config folder", () {
    expect(
      [
        userFolderIn({"HOME": "/home/me"}, "linux", linux: data),
        userFolderIn(
          {"HOME": "/home/me", "XDG_DATA_HOME": "/data"},
          "linux",
          linux: data,
        ),
      ],
      ["/home/me/.local/share/presentor", "/data/presentor"],
      reason: "recordings belong with the user's data, where the system says",
    );
  });

  test("a Mac and Windows have one folder for everything", () {
    expect(
      [
        userFolderIn({"HOME": "/Users/me"}, "macos", linux: data),
        userFolderIn(
          {"APPDATA": r"C:\Users\me\AppData\Roaming"},
          "windows",
          linux: data,
        ),
      ],
      [
        "/Users/me/Library/Application Support/Presentor",
        r"C:\Users\me\AppData\Roaming\Presentor",
      ],
      reason: "the Linux variables should say nothing there",
    );
  });
}
