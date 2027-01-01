import "package:flutter/foundation.dart";

/// Reporting an error that does not stop the talk.
extension ReportedError on Object {
  /// Hands this error to Flutter as one of Presentor's, met [doing]
  /// something, such as "while playing a script".
  void reportFromPresentor(String doing, [StackTrace? stack]) =>
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: this,
          stack: stack,
          library: "presentor",
          context: ErrorDescription(doing),
        ),
      );
}
