/// Saving the folder style where the launcher can write files, and none on
/// the web.
library;

export "style_file_io.dart" if (dart.library.js_interop) "style_file_none.dart";
