import "package:flutter/foundation.dart";
import "package:presentor/src/platform/files.dart";

/// A small text the apps of Presentor remember on this computer, in a file
/// called [name] in the settings folder of the user.
///
/// Reading and writing never fail: a missing or broken file reads as null,
/// and nothing is kept on the web or under `flutter test`.
class UserSetting {
  /// The setting called [name].
  const UserSetting(this.name);

  /// The name of its file.
  final String name;

  /// What was remembered, or null.
  String? read() => switch (_path) {
    null => null,
    final path => readTextSync(path)?.trim(),
  };

  /// Remembers [text], replacing what was remembered before.
  void write(String text) {
    final path = _path;
    if (path != null) writeTextSync(path, text);
  }

  String? get _path {
    if (kIsWeb) return null;
    final environment = hostEnvironment;
    if (environment.containsKey("FLUTTER_TEST")) return null;
    final folder = _folder(environment);
    return folder == null ? null : "$folder/$name";
  }

  /// The folder where apps keep the settings of the user on this system.
  static String? _folder(Map<String, String> environment) {
    final home = environment["HOME"];
    if (hostOperatingSystem == "macos" && home != null) {
      return "$home/Library/Application Support/Presentor";
    }
    if (hostOperatingSystem == "windows") {
      final appData = environment["APPDATA"];
      return appData == null ? null : "$appData\\Presentor";
    }
    final config =
        environment["XDG_CONFIG_HOME"] ??
        (home == null ? null : "$home/.config");
    return config == null ? null : "$config/presentor";
  }
}
