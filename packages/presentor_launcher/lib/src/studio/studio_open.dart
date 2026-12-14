/// Opening a talk's studio session where the launcher can write files,
/// and none on the web.
library;

export "studio_session_io.dart"
    if (dart.library.js_interop) "studio_session_none.dart"
    show openStudioSession;
