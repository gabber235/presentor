import "dart:async";

import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";

/// The sounds of a talk, loaded once each by the file a placed clip plays
/// ([AudioFolders.pathOf]): the talk's audio, or for a pick the library's
/// ([AudioFolders.sourceOf]), or a pick's pitch shift, which [prepare]
/// renders first. A sound whose file is not
/// there ([exists]) or does not load is left out and loaded again the next
/// time it is asked for, so a missing or unpulled file mutes only its own
/// clips until it is there.
class SoundLoads<T extends Object> {
  /// Loads the sounds in [folders] with [load], once each, from the path
  /// [prepare] makes ready.
  SoundLoads(
    this.folders, {
    required this.prepare,
    required this.load,
    required this.exists,
  });

  /// The folders of the talk and of the sound library.
  final AudioFolders folders;

  /// Makes the file a placed clip plays ready and gives its path, such as
  /// by rendering a pick's pitch shift.
  final Future<String> Function(PlacedClip placed) prepare;

  /// Loads the audio file at a path.
  final Future<T> Function(String path) load;

  /// Whether a file is at a path.
  final bool Function(String path) exists;

  final _loaded = <String, T>{};
  final _loading = <String, Future<T?>>{};

  /// Every sound loaded so far.
  Iterable<T> get loaded => _loaded.values;

  /// The audio [placed] plays when it is loaded already, or null.
  T? loadedOf(PlacedClip placed) => _loaded[folders.pathOf(placed)];

  /// The audio [placed] plays, loaded, or null when its sound's file is
  /// not there or does not load.
  Future<T?> of(PlacedClip placed) async {
    final path = folders.pathOf(placed);
    if (_loaded[path] case final source?) return source;
    if (!exists(folders.sourceOf(placed))) return null;
    return _loading[path] ??= _loadOnce(path, placed);
  }

  Future<T?> _loadOnce(String path, PlacedClip placed) async {
    try {
      return _loaded[path] = await load(await prepare(placed));
    } on Object catch (error) {
      debugPrint("studio: cannot load $path: $error");
      return null;
    } finally {
      unawaited(_loading.remove(path));
    }
  }

  /// Waits for outstanding loads so a closing session can release them.
  Future<void> drain() async {
    await Future.wait(_loading.values.toList());
  }

  /// Forgets every loaded sound.
  void clear() {
    _loaded.clear();
    _loading.clear();
  }
}

/// A short queue of upcoming starts. A delayed voice counts against the
/// native voice limit even while it is silent. Schedule the next start
/// across a gap so that the engine clock continues to run.
class StudioPlaybackQueue {
  /// Orders the mix once without changing the caller's timeline.
  StudioPlaybackQueue(Iterable<ClipMix> mix)
    : _mix = mix.toList()..sort((a, b) => a.delay.compareTo(b.delay));

  static final _ahead = 1500.ms;
  final List<ClipMix> _mix;
  int _next = 0;

  /// Number of voices needed for overlapping clips and pending starts.
  int get capacity {
    final ends = [for (final play in _mix) play.delay + play.plays]..sort();
    var finished = 0;
    var peak = 0;
    for (final (index, play) in _mix.indexed) {
      final time = play.delay - _ahead;
      while (finished < index && ends[finished] < time) {
        finished++;
      }
      final active = index + 1 - finished;
      if (active > peak) peak = active;
    }
    return peak + 2;
  }

  /// Takes the starts due in the current scheduling window, once each.
  Iterable<ClipMix> take(Duration elapsed) sync* {
    if (_next > 0 && _mix[_next - 1].delay > elapsed + _ahead) return;
    while (_next < _mix.length) {
      final play = _mix[_next++];
      if (play.delay + play.plays <= elapsed) continue;
      yield play;
      if (play.delay > elapsed + _ahead) break;
    }
  }

  /// When to fill the queue again, or null once the last clip was queued.
  Duration? refillAfter(Duration elapsed) {
    if (_next == _mix.length) return null;
    final last = _mix[_next == 0 ? 0 : _next - 1];
    final wait = last.delay - elapsed - _ahead;
    return wait < 250.ms ? 250.ms : wait;
  }
}
