import "package:flutter/foundation.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/src/platform/files.dart";

/// Whether slides are light, dark or follow the system, as the presenter
/// picked it, remembered between runs by [memory].
///
/// An app that shows decks owns one setting, passes its [value] to
/// [MaterialApp.themeMode] and provides it with a [ThemeModeScope], so the
/// presentation can offer to change it.
class ThemeModeSetting extends ValueNotifier<ThemeMode> {
  /// Starts with what [memory] remembers, or with [ThemeMode.system].
  ThemeModeSetting({this.memory = const ThemeModeMemory.userFile()})
    : super(memory.read() ?? ThemeMode.system);

  /// Where the picked mode is kept between runs.
  final ThemeModeMemory memory;

  @override
  set value(ThemeMode mode) {
    if (mode == value) return;
    super.value = mode;
    memory.write(mode);
  }

  /// Moves on to the next mode: light, dark, system, and light again.
  void cycle() => value = value.next;
}

/// Steps through the theme modes in the order the presenter switches them.
extension ThemeModeCycle on ThemeMode {
  /// The mode after this one when the presenter switches: light, dark,
  /// system, and light again.
  ThemeMode get next => switch (this) {
    ThemeMode.light => ThemeMode.dark,
    ThemeMode.dark => ThemeMode.system,
    ThemeMode.system => ThemeMode.light,
  };
}

/// Provides a [ThemeModeSetting] to the presentation below it, which offers
/// a key and a dock button to change it.
class ThemeModeScope extends InheritedNotifier<ThemeModeSetting> {
  /// Provides [setting] to [child].
  const ThemeModeScope({
    required ThemeModeSetting setting,
    required super.child,
    super.key,
  }) : super(notifier: setting);

  /// The setting around [context], or `null` when the app has none.
  ///
  /// With [listen], the caller rebuilds when the mode changes. Pass `false`
  /// from callbacks, which only act on the setting.
  static ThemeModeSetting? maybeOf(BuildContext context, {bool listen = true}) {
    if (listen) {
      return context
          .dependOnInheritedWidgetOfExactType<ThemeModeScope>()
          ?.notifier;
    }
    return context.getInheritedWidgetOfExactType<ThemeModeScope>()?.notifier;
  }
}

/// Remembers the [ThemeMode] the presenter picked.
abstract class ThemeModeMemory {
  /// Creates a theme mode memory.
  const ThemeModeMemory();

  /// Remembers the mode in a file named after [name] in the settings folder
  /// of the user, so it is kept per computer.
  ///
  /// Reading and writing never fail: a missing or broken file reads as no
  /// mode, and the memory is not used on the web or under `flutter test`.
  const factory ThemeModeMemory.userFile([String name]) =
      _UserFileThemeModeMemory;

  /// Does not remember anything.
  static const ThemeModeMemory none = _NoThemeModeMemory();

  /// The remembered mode, or `null` when there is none.
  ThemeMode? read();

  /// Remembers [mode], replacing what was remembered before.
  void write(ThemeMode mode);
}

class _NoThemeModeMemory extends ThemeModeMemory {
  const _NoThemeModeMemory();

  @override
  ThemeMode? read() => null;

  @override
  void write(ThemeMode mode) {}
}

class _UserFileThemeModeMemory extends ThemeModeMemory {
  const _UserFileThemeModeMemory([this.name = "theme_mode"]);

  final String name;

  String? get _path {
    if (kIsWeb) return null;
    final environment = hostEnvironment;
    if (environment.containsKey("FLUTTER_TEST")) return null;
    final folder = _settingsFolder(environment);
    return folder == null ? null : "$folder/$name";
  }

  /// The folder where apps keep the settings of the user on this system.
  static String? _settingsFolder(Map<String, String> environment) {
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

  @override
  ThemeMode? read() {
    final path = _path;
    if (path == null) return null;
    final saved = readTextSync(path)?.trim();
    return ThemeMode.values.where((mode) => mode.name == saved).firstOrNull;
  }

  @override
  void write(ThemeMode mode) {
    final path = _path;
    if (path == null) return;
    writeTextSync(path, mode.name);
  }
}
