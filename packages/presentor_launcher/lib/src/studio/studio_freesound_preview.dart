import "dart:async";
import "dart:typed_data";

import "package:presentor_launcher/src/studio/studio_freesound.dart";

/// The preview of [hit] while it comes in: it can be heard from the first
/// bytes on ([from]) and kept once it is [whole]. Freesound sends a preview
/// only a few times faster than it plays, so waiting for all of a long one
/// takes a minute.
class FreesoundPreview {
  /// Starts to fetch the preview of [hit] over [transport].
  FreesoundPreview(this.transport, this.hit) {
    _whole.future.ignore();
    unawaited(_fetch());
  }

  /// What fetches it.
  final FreesoundTransport transport;

  /// The result it is the preview of.
  final FreesoundHit hit;

  final _chunks = <Uint8List>[];
  final _whole = Completer<Uint8List>();
  Completer<void> _news = Completer();
  StreamSubscription<Uint8List>? _source;
  int _arrived = 0;
  int? _size;
  FreesoundFailure? _failure;

  /// All of it, once it is in.
  ///
  /// Throws a [FreesoundFailure] when it does not come in whole.
  Future<Uint8List> get whole => _whole.future;

  /// Whether all of it is in.
  bool get arrived => _whole.isCompleted && _failure == null;

  /// Whether it will never be [whole].
  bool get failed => _failure != null;

  Future<void> _fetch() async {
    try {
      final (:size, :bytes) = await transport.open(
        hit.preview,
        maxBytes: Freesound.previewBytes,
      );
      _size = size;
      final source = _source = bytes.listen(
        _take,
        onError: _fail,
        onDone: _finish,
        cancelOnError: true,
      );
      if (failed) await source.cancel();
    } on Object catch (error) {
      _fail(error);
    }
  }

  void _take(Uint8List chunk) {
    if (failed) return;
    _chunks.add(chunk);
    _arrived += chunk.length;
    _tell();
  }

  void _finish() {
    if (_whole.isCompleted) return;
    final all = BytesBuilder(copy: false);
    _chunks.forEach(all.add);
    _whole.complete(all.takeBytes());
    _tell();
  }

  void _fail(Object error) {
    if (_whole.isCompleted) return;
    final failure = _failure = FreesoundFailure.of(error);
    _whole.completeError(failure);
    _tell();
  }

  void _tell() {
    _news.complete();
    _news = Completer();
  }

  /// Stops fetching what is not in yet.
  void cancel() {
    if (_whole.isCompleted) return;
    _fail(const FreesoundFailure("The preview was stopped"));
    unawaited(_source?.cancel());
  }

  /// Its bytes from [part] of it on, from 0 to 1, as they come in. A part
  /// that is not in yet is fetched by itself, so it is heard as soon as the
  /// start is.
  Stream<Uint8List> from(double part) async* {
    while (_arrived == 0 && !_whole.isCompleted) {
      await _news.future;
    }
    final start = ((_size ?? 0) * part).floor();
    if (start > _arrived) {
      final (size: _, :bytes) = await transport.open(
        hit.preview,
        from: start,
        maxBytes: Freesound.previewBytes,
      );
      yield* bytes;
      return;
    }
    var skip = start;
    for (var next = 0; ; next++) {
      while (next == _chunks.length && !_whole.isCompleted) {
        await _news.future;
      }
      if (next == _chunks.length) break;
      final chunk = _chunks[next];
      if (skip < chunk.length) yield Uint8List.sublistView(chunk, skip);
      skip = skip < chunk.length ? 0 : skip - chunk.length;
    }
    if (_failure case final failure?) throw failure;
  }
}
