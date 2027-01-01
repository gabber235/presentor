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
  return userFolderIn(
    environment,
    hostOperatingSystem,
    linux: (name: "XDG_CONFIG_HOME", home: ".config"),
  );
}

/// The folder where Presentor keeps what a user makes with it on this
/// computer and may be large, such as recorded performances, or `null` where
/// there is no [userSettingsFolder].
///
/// It is the settings folder on macOS and Windows, and elsewhere
/// `$XDG_DATA_HOME/presentor` or `~/.local/share/presentor`, as the config
/// folder of a Linux desktop is for small files people copy between
/// computers.
String? get userDataFolder => userSettingsFolder == null
    ? null
    : userFolderIn(
        hostEnvironment,
        hostOperatingSystem,
        linux: (name: "XDG_DATA_HOME", home: ".local/share"),
      );

/// Presentor's folder for a user with [environment] on [system]. On a Linux
/// desktop it is in the folder of the variable `linux.name`, or in
/// `linux.home` below the home folder.
@visibleForTesting
String? userFolderIn(
  Map<String, String> environment,
  String? system, {
  required ({String name, String home}) linux,
}) {
  final home = environment["HOME"];
  if (system == "macos" && home != null) {
    return "$home/Library/Application Support/Presentor";
  }
  if (system == "windows") {
    final appData = environment["APPDATA"];
    return appData == null ? null : "$appData\\Presentor";
  }
  final folder =
      environment[linux.name] ?? (home == null ? null : "$home/${linux.home}");
  return folder == null ? null : "$folder/presentor";
}
