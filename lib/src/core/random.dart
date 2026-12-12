import "dart:async";
import "dart:math";

final _shared = Random();
const _zoneKey = #presentor.random;

/// The random number generator for slides.
///
/// Use it instead of creating a [Random], so tests can fix every random
/// choice of a slide with [withRandom].
Random get random => Zone.current[_zoneKey] as Random? ?? _shared;

/// Runs [body] with [random] returning the values of [generator], such as
/// `Random(1)` for the same choices on every run.
R withRandom<R>(Random generator, R Function() body) =>
    runZoned(body, zoneValues: {_zoneKey: generator});
