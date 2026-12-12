/// The environment variables of the app's process: none on the web.
Map<String, String> get hostEnvironment => const {};

/// The operating system the app runs on: `"web"` in a browser.
String get hostOperatingSystem => "web";

/// The folder for temporary files: none on the web.
String? get temporaryFolder => null;

/// Reads nothing: there are no files on the web.
String? readTextSync(String path) => null;

/// Writes nothing: there are no files on the web.
void writeTextSync(String path, String text) {}

/// Reads nothing: there are no files on the web.
Future<String?> readText(String path) async => null;

/// Fails: there are no files on the web.
Future<void> writeText(String path, String text) =>
    Future.error(UnsupportedError("There are no files to write on the web"));
