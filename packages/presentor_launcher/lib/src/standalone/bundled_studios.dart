/// The studio sound a built app or a built web page carries.
library;

export "bundled_studios_io.dart"
    if (dart.library.js_interop) "bundled_studios_web.dart"
    show bundledStudios;
