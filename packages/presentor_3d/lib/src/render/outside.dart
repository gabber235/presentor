import "dart:async";

/// Runs [work] outside the zone of who asks for it, and gives them what comes
/// of it, also an error.
///
/// Work that many wait for must not run in the zone of the first: a widget test
/// leaves its zone with the clock standing still, and the next one would wait
/// for ever. An error does not go from one zone to another by itself. It would
/// end the program, and who asked would wait for ever.
Future<T> outside<T>(Future<T> Function() work) async {
  final give = await Zone.root.run(() async {
    try {
      final value = await work();
      return () => value;
    } on Object catch (error, stack) {
      return () => Error.throwWithStackTrace(error, stack);
    }
  });
  return give();
}
