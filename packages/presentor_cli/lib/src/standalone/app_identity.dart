import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/talks_folder.dart";

/// How the system knows an app made of the launcher for one talk: the name
/// it shows and the id it keeps the app's settings under.
///
/// Both follow from the talk alone, so an app built again is the same app,
/// and the apps of two talks are not each other.
class AppIdentity {
  /// The app called [product] with the id [id], whose executable is
  /// [executable] on Linux and Windows.
  AppIdentity({
    required this.product,
    required this.id,
    required this.executable,
  });

  /// The identity of the app of [talk] made of the launcher in [launcher]:
  /// below the launcher's own id, or below `presentor.talks` when that is
  /// still the example `flutter create` writes.
  factory AppIdentity.of(String talk, String launcher) {
    final own = _idOf(launcher);
    final base = own == null || own.startsWith("com.example")
        ? "presentor.talks"
        : own;
    return AppIdentity(
      product: talk.inWords,
      id: "$base.${talk.replaceAll("_", "-")}",
      executable: talk,
    );
  }

  /// The name people see, such as `My Talk`.
  final String product;

  /// The id, such as `presentor.talks.my-talk`.
  final String id;

  /// The name of the executable, without its extension.
  final String executable;

  static final _macosId = RegExp(
    r"^PRODUCT_BUNDLE_IDENTIFIER = (.*)$",
    multiLine: true,
  );
  static final _linuxId = RegExp(r'set\(APPLICATION_ID "([^"]*)"\)');

  static final _macos = p.join(
    "macos",
    "Runner",
    "Configs",
    "AppInfo.xcconfig",
  );
  static final _linux = p.join("linux", "CMakeLists.txt");
  static final _linuxWindow = p.join("linux", "runner", "my_application.cc");
  static final _windows = p.join("windows", "runner", "Runner.rc");

  static String? _idOf(String launcher) {
    for (final (path, id) in [(_macos, _macosId), (_linux, _linuxId)]) {
      final file = File(p.join(launcher, path));
      if (!file.existsSync()) continue;
      final match = id.firstMatch(file.readAsStringSync());
      if (match != null) return match[1]!.trim();
    }
    return null;
  }

  /// The runner file [bytes] at [path] of the launcher with this identity in
  /// place of the launcher's, or [bytes] itself for a file without one.
  List<int> applied(String path, List<int> bytes) {
    final edit = _edits[path];
    return edit == null ? bytes : utf8.encode(edit(utf8.decode(bytes)));
  }

  late final _edits = <String, String Function(String text)>{
    _macos: (text) => text
        .replaceAllMapped(
          RegExp(r"^(PRODUCT_NAME = ).*$", multiLine: true),
          (match) => "${match[1]}$product",
        )
        .replaceAllMapped(_macosId, (_) => "PRODUCT_BUNDLE_IDENTIFIER = $id")
        .replaceAllMapped(
          RegExp(r"^(PRODUCT_COPYRIGHT = ).*com\.example.*$", multiLine: true),
          (match) => "${match[1]}",
        ),
    _linux: (text) =>
        text.replaceAllMapped(_linuxId, (_) => 'set(APPLICATION_ID "$id")'),
    _linuxWindow: (text) => text.replaceAllMapped(
      RegExp(r'(gtk_(?:window|header_bar)_set_title\([^,]*, )"[^"]*"'),
      (match) => '${match[1]}"$product"',
    ),
    _windows: (text) {
      var edited = text;
      for (final MapEntry(:key, :value) in {
        "FileDescription": product,
        "ProductName": product,
        "InternalName": executable,
        "OriginalFilename": "$executable.exe",
      }.entries) {
        edited = edited.replaceAllMapped(
          RegExp('(VALUE "$key", )"[^"]*"'),
          (match) => '${match[1]}"$value"',
        );
      }
      return edited.replaceAllMapped(
        RegExp(
          r'(VALUE "(?:CompanyName|LegalCopyright)", )"[^"]*com\.example[^"]*"',
        ),
        (match) => '${match[1]}""',
      );
    },
  };
}
