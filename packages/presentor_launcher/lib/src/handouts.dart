/// Handout export where the launcher can save files, and none on the web.
library;

export "handout_export.dart"
    if (dart.library.js_interop) "handout_export_none.dart";
