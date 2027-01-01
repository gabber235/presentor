import "package:presentor/src/platform/files.dart";
import "package:presentor/src/platform/settings_folder.dart";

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
    final folder = userSettingsFolder;
    return folder == null ? null : "$folder/$name";
  }
}
