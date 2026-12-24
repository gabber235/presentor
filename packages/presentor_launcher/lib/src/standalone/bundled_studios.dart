/// The studio sound a built app carries where it can play it, and none on
/// the web.
library;

export "bundled_studios_io.dart"
    if (dart.library.js_interop) "bundled_studios_none.dart"
    show bundledStudios;
