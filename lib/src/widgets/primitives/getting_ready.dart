import "package:flutter/rendering.dart";

/// A render object that needs some frames before it shows what it should,
/// such as a picture that a graphics card works out bit by bit.
///
/// Whatever takes a still of a slide, such as an export, a thumbnail or a
/// test, waits until everything on it [isReady].
///
/// Such an object keeps asking for frames until it is ready. One that cannot
/// get ready says so on the slide and counts as ready, so nothing waits for
/// ever.
abstract interface class GettingReady {
  /// Whether it shows now what it should.
  bool get isReady;
}

/// Looks for what still has to get ready.
extension ReadyTree on RenderObject {
  /// Whether this and everything in it shows what it should
  /// ([GettingReady.isReady]).
  bool get isAllReady {
    if (this case GettingReady(isReady: false)) return false;
    var ready = true;
    visitChildren((child) => ready = ready && child.isAllReady);
    return ready;
  }
}
