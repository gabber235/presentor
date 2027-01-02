import "dart:async";
import "dart:math";

import "package:presentor/src/core/signal.dart";

final _shared = Random();
const _zoneKey = #presentor.random;

/// The random number generator for slides.
///
/// Use it instead of creating a [Random], so tests can fix every random
/// choice of a slide with [withRandom].
Random get random {
  debugOnRandom?.call();
  return Zone.current[_zoneKey] as Random? ?? _shared;
}

/// Called whenever [random] is asked for, for a tool that tells what a slide
/// depends on, as [Signals.debugOnRead] is.
void Function()? debugOnRandom;

/// Runs [body] with [random] returning the values of [generator], such as
/// `Random(1)` for the same choices on every run.
R withRandom<R>(Random generator, R Function() body) =>
    runZoned(body, zoneValues: {_zoneKey: generator});
