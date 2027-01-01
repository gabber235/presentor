import "dart:async";

/// These tests run in a browser, which cannot load what the other tests
/// compare pictures with.
Future<void> testExecutable(FutureOr<void> Function() testMain) async =>
    testMain();
