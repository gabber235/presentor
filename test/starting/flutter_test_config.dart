import "dart:async";

/// Leaves Flutter as it is before an app starts.
Future<void> testExecutable(FutureOr<void> Function() testMain) async =>
    testMain();
