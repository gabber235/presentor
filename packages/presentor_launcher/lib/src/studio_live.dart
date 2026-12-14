/// Following the studio files of the talks where the launcher can read
/// files, and none on the web.
library;

export "studio_live_io.dart"
    if (dart.library.js_interop) "studio_live_none.dart"
    show followStudios;
