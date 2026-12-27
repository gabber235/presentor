import "dart:async";
import "dart:io";

import "package:flutter/services.dart";
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:video_player_platform_interface/video_player_platform_interface.dart";

const _channel = MethodChannel("presentor/video");

/// Local video playback through the Windows Media Foundation frame server.
class WindowsVideo extends VideoPlayerPlatform {
  /// Registers the Windows player without needing a window at startup.
  static void registerWith() => VideoPlayerPlatform.instance = WindowsVideo();

  final _players = <int, _Movie>{};
  var _next = 0;

  @override
  Future<void> init() async {
    for (final player in _players.values) {
      player.stop();
    }
    _players.clear();
    await _channel.invokeMethod<void>("init");
  }

  @override
  Future<int> createWithOptions(VideoCreationOptions options) async {
    final id = _next++;
    _players[id] = _Movie(options.dataSource);
    return id;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) =>
      _players[playerId]?.events.stream ?? const Stream.empty();

  @override
  Widget buildViewWithOptions(VideoViewOptions options) {
    final id = _players[options.playerId]?.texture;
    return id == null ? const SizedBox.shrink() : Texture(textureId: id);
  }

  @override
  Future<void> play(int playerId) async => _players[playerId]?.command("play");

  @override
  Future<void> pause(int playerId) async =>
      _players[playerId]?.command("pause");

  @override
  Future<void> setLooping(int playerId, bool looping) async =>
      _players[playerId]?.command("loop", looping);

  @override
  Future<void> setVolume(int playerId, double volume) async =>
      _players[playerId]?.command("volume", volume);

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async =>
      _players[playerId]?.command("speed", speed);

  @override
  Future<void> seekTo(int playerId, Duration position) async =>
      _players[playerId]?.command("seek", position.inMicroseconds / 1000000);

  @override
  Future<Duration> getPosition(int playerId) async =>
      _players[playerId]?.position ?? Duration.zero;

  @override
  Future<void> dispose(int playerId) async =>
      _players.remove(playerId)?.close();
}

class _Movie {
  _Movie(this._source) {
    events.onListen = _open;
  }

  final DataSource _source;
  final events = StreamController<VideoEvent>();
  int? texture;
  Duration position = Duration.zero;
  Timer? _timer;
  bool _polling = false;
  bool _initialized = false;
  bool _playing = false;
  bool _failed = false;

  String get _uri {
    if (_source.uri case final String uri) return uri;
    final package = _source.package;
    final prefix = package == null ? "" : "packages/$package/";
    final assets = File(
      Platform.resolvedExecutable,
    ).parent.uri.resolve("data/flutter_assets/");
    return assets.resolveUri(Uri(path: "$prefix${_source.asset}")).toString();
  }

  Future<void> _open() async {
    try {
      final views = WidgetsBinding.instance.platformDispatcher.views;
      final id = await _channel.invokeMethod<int>("open", [
        [for (final view in views) view.viewId],
        _uri,
      ]);
      if (id == null) throw StateError("No Windows video texture.");
      if (events.isClosed) {
        await _channel.invokeMethod<void>("dispose", [id, null]);
        return;
      }
      texture = id;
      _timer = Timer.periodic(16.ms, (_) => unawaited(_poll()));
    } on Object catch (error) {
      _fail(error);
    }
  }

  Future<void> _poll() async {
    if (_polling || events.isClosed || _failed) return;
    _polling = true;
    try {
      final frame = await _channel.invokeListMethod<Object>("frame", [
        texture,
        null,
      ]);
      if (frame == null || events.isClosed || _failed) return;
      position = ((frame[0] as double) * 1000).round().ms;
      if (!_initialized) {
        _initialized = true;
        events.add(
          VideoEvent(
            eventType: VideoEventType.initialized,
            size: Size(
              (frame[2] as int).toDouble(),
              (frame[3] as int).toDouble(),
            ),
            duration: ((frame[4] as double) * 1000).round().ms,
          ),
        );
      }
      if (_playing && (frame[1] as bool)) {
        _playing = false;
        events.add(VideoEvent(eventType: VideoEventType.completed));
      }
    } on Object catch (error) {
      _fail(error);
    } finally {
      _polling = false;
    }
  }

  Future<void> command(String method, [Object? value]) async {
    if (_failed || events.isClosed || texture == null) return;
    try {
      await _channel.invokeMethod<void>(method, [texture, value]);
      if (method == "play" || method == "pause") _playing = method == "play";
    } on Object catch (error) {
      _fail(error);
    }
  }

  void _fail(Object error) {
    if (_failed || events.isClosed) return;
    _failed = true;
    _timer?.cancel();
    events.addError(
      error is PlatformException && error.message != null
          ? error
          : PlatformException(code: "cannot_play", message: "$error"),
    );
  }

  void stop() {
    _timer?.cancel();
    unawaited(events.close());
  }

  Future<void> close() async {
    stop();
    if (texture case final id?) {
      await _channel.invokeMethod<void>("dispose", [id, null]);
    }
  }
}
