import "package:flutter/foundation.dart";
import "package:presentor/src/platform/files.dart";

/// The folder where Presentor keeps what it remembers of the user on this
/// computer, in debug and release builds alike, or `null` where it keeps
/// nothing: on the web and under `flutter test`.
///
/// On macOS it is `~/Library/Application Support/Presentor`, inside the
/// app's container when it is sandboxed; on Windows `%APPDATA%\Presentor`;
/// elsewhere `$XDG_CONFIG_HOME/presentor` or `~/.config/presentor`.
String? get userSettingsFolder {
  if (kIsWeb) return null;
  final environment = hostEnvironment;
  if (environment.containsKey("FLUTTER_TEST")) return null;
  final home = environment["HOME"];
  if (hostOperatingSystem == "macos" && home != null) {
    return "$home/Library/Application Support/Presentor";
  }
  if (hostOperatingSystem == "windows") {
    final appData = environment["APPDATA"];
    return appData == null ? null : "$appData\\Presentor";
  }
  final config =
      environment["XDG_CONFIG_HOME"] ?? (home == null ? null : "$home/.config");
  return config == null ? null : "$config/presentor";
}
