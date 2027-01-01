import "dart:async";
import "dart:io";

import "package:flutter/foundation.dart" show defaultTargetPlatform, kIsWeb;
import "package:flutter/services.dart" show OptionalMethodChannel;
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/takes.dart" show TakeVideoFrames;
import "package:presentor_video/src/video_clip.dart";
import "package:video_player/video_player.dart";

/// Shows [clip], filling its box the way [fit] says, and plays it as the
/// clip's signals say ([VideoClip.playing]).
///
/// Live it opens the video, shows its first frame and plays it, with sound,
/// whenever the script plays the clip; it sets [VideoClip.ended] when the clip
/// played to its end or cannot play. A video that does not open within 10
/// seconds, or that stands still for 5 while it should play, counts as one that
/// cannot play, so a script never waits for a player that hangs. It lets go of
/// the player then, and when it leaves the slide. A web page never plays a
/// [VideoFile], since a browser opens no file of the computer by its path. It
/// needs a [Presentation] around it. The clip's poster stays under the video,
/// so nothing blank shows until its first frame is there. Wherever live content
/// is off ([LiveMode]), such as in a thumbnail, the presenter view, a golden
/// test or `presentor deck shoot`, it shows the clip's poster or a plain
/// stand-in. A film can supply synchronized asset frames through
/// [TakeVideoFrames] without opening a player.
///
/// A [secret] clip is a [Secret]: while the secrets of a deck with
/// [Deck.secrets] are hidden, it plays on silently behind a heavy blur, so
/// the presenter feels its length without seeing or hearing it.
class VideoView extends StatelessWidget {
  /// Shows [clip], fitted by [fit].
  const VideoView(
    this.clip, {
    this.fit = BoxFit.cover,
    this.secret = false,
    super.key,
  });

  /// Whether the clip is blurred ([Secret.blurred]) and silent while secrets
  /// are hidden.
  final bool secret;

  /// The clip to show.
  final VideoClip clip;

  /// How the video fills its box.
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final show = LiveMode.of(context)
        ? context
              .dependOnInheritedWidgetOfExactType<PresentationData>()
              ?.presentor
        : null;
    final still = _Still(clip: clip, fit: fit);
    final video = show == null
        ? _filmFrame(context) ?? still
        : ValueListenableBuilder(
            valueListenable: show.parked,
            builder: (context, parked, child) => parked == null
                ? _LiveVideo(
                    clip: clip,
                    fit: fit,
                    muted: secret && SecretMode.hiddenOf(context),
                  )
                : still,
          );
    if (!secret) return video;
    return Secret.blurred(child: video);
  }

  Widget? _filmFrame(BuildContext context) {
    final source = clip.source;
    if (source is! VideoAsset) return null;
    final film = context.dependOnInheritedWidgetOfExactType<TakeVideoFrames>();
    if (film == null) return null;
    if (secret && (!film.includeSecrets || SecretMode.hiddenOf(context))) {
      return null;
    }
    final signals = Presentation.signalsOf(context);
    final at = clip.timeIn(signals);
    if (at == null || !signals.read(clip.playing)) return null;
    final key = source.package == null
        ? source.name
        : "packages/${source.package}/${source.name}";
    return SizedBox.expand(
      child: Image(image: film.frame(key, at), fit: fit),
    );
  }
}

/// The poster of a clip, or a plain stand-in saying [label] without one.
class _Still extends StatelessWidget {
  const _Still({required this.clip, required this.fit, this.label = "Video"});

  final VideoClip clip;
  final BoxFit fit;
  final String label;

  @override
  Widget build(BuildContext context) {
    final poster = clip.poster;
    if (poster != null) {
      return SizedBox.expand(
        child: Image(image: poster, fit: fit, gaplessPlayback: true),
      );
    }
    final colors = Theme.of(context).colorScheme;
    return SizedBox.expand(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          border: Border.all(color: colors.outlineVariant, width: 2),
        ),
        child: Center(
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 24),
          ),
        ),
      ),
    );
  }
}

class _LiveVideo extends StatefulWidget {
  const _LiveVideo({
    required this.clip,
    required this.fit,
    required this.muted,
  });

  final VideoClip clip;
  final BoxFit fit;
  final bool muted;

  @override
  State<_LiveVideo> createState() => _LiveVideoState();
}

/// Where a live player is in a play of its clip.
enum _Phase {
  /// Frozen on the first frame.
  waiting,

  /// Asked to play from the first frame; not playing yet.
  starting,

  /// Playing.
  playing,

  /// Played to its end, or failed, and told the script.
  ended,
}

class _LiveVideoState extends State<_LiveVideo> {
  late VideoPlayerController _controller;
  Signals? _signals;
  final _subscriptions = <SignalSubscription>[];
  bool _ready = false;
  bool _failed = false;
  bool _released = false;
  _Phase _phase = _Phase.waiting;
  bool _following = false;

  /// How far the clip was when this player first saw it play.
  Duration? _joined;

  /// Counts what the player was asked, so what an earlier ask still waits
  /// for changes nothing once a later one is made.
  int _asked = 0;
  Timer? _opening;
  Timer? _watch;
  Duration _reached = Duration.zero;
  int _still = 0;

  static final _opensWithin = 10.seconds;

  /// Stalls are counted in looks rather than on a clock, so a computer that
  /// slept is not taken for a video that hangs.
  static final _look = 500.ms;
  static const _mostStill = 10;

  static final _syncTolerance = 50.ms;
  Duration? _mutedStart;
  Duration _preroll = Duration.zero;

  VideoClip get _clip => widget.clip;

  double get _volume => widget.muted ? 0 : _clip.volume;

  bool get _keepsTime => _clip.syncTo != null || _clip.length != null;

  @override
  void initState() {
    super.initState();
    _open();
  }

  void _open() {
    _ready = false;
    _failed = false;
    _released = false;
    _phase = _Phase.waiting;
    _controller = switch (_clip.source) {
      VideoFile() when kIsWeb => VideoPlayerController.networkUrl(Uri()),
      VideoFile(:final path) => VideoPlayerController.file(File(path)),
      VideoAsset(:final name, :final package) => VideoPlayerController.asset(
        name,
        package: package,
      ),
    }..addListener(_onVideo);
    final controller = _controller;
    if (kIsWeb && _clip.source is VideoFile) {
      return _fail(
        controller,
        "a page cannot open a file of the computer; bundle the video with "
        "VideoClip.asset",
      );
    }
    _opening = Timer(_opensWithin, () => _fail(controller, "took too long"));
    unawaited(_prepare(controller));
  }

  /// Lets go of the player and of everything that still waits for it.
  void _release() {
    _asked++;
    _opening?.cancel();
    _stopWatching();
    if (_released) return;
    _released = true;
    _controller.removeListener(_onVideo);
    unawaited(_controller.dispose());
  }

  bool _isCurrent(VideoPlayerController controller) =>
      mounted && !_released && identical(controller, _controller);

  Future<void> _prepare(VideoPlayerController controller) async {
    try {
      if (defaultTargetPlatform == TargetPlatform.linux) {
        const video = OptionalMethodChannel("presentor/video");
        await video.invokeMethod<void>("check");
        if (!_isCurrent(controller)) return;
      }
      await controller.initialize();
      if (!_isCurrent(controller)) return;
      if (controller.value.size.isEmpty) {
        return _fail(controller, "no video track could be decoded");
      }
      await controller.setLooping(_clip.loop);
      await controller.setVolume(_volume);
    } on Exception catch (error) {
      return _fail(controller, error);
    } on UnsupportedError catch (error) {
      return _fail(controller, error);
    }
    if (!_isCurrent(controller)) return;
    _opening?.cancel();
    if (controller.value.volume != _volume) {
      unawaited(controller.setVolume(_volume));
    }
    setState(() => _ready = true);
    _follow();
  }

  /// Gives up on [controller], which the clip then counts as ended for.
  void _fail(VideoPlayerController controller, Object? reason) {
    if (!_isCurrent(controller)) return;
    debugPrint("video: ${_clip.name} could not play: $reason");
    _release();
    setState(() => _failed = true);
    _report();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final signals = Presentation.signalsOf(context);
    if (identical(signals, _signals)) return;
    _cancelSubscriptions();
    _signals = signals;
    for (final signal in [_clip.playing, _clip.ended]) {
      _subscriptions.add(signals.listen(signal, (_, _) => _followSoon()));
    }
    _follow();
  }

  @override
  void didUpdateWidget(_LiveVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.clip, _clip)) {
      if (oldWidget.muted != widget.muted && _ready && !_released) {
        if (widget.muted || !_keepsTime || _phase == _Phase.waiting) {
          unawaited(_controller.setVolume(_volume));
        } else if (_phase == _Phase.playing) {
          unawaited(_reveal());
        }
      }
      return;
    }
    _release();
    final signals = _signals;
    _signals = null;
    _cancelSubscriptions();
    _open();
    if (signals != null) didChangeDependencies();
  }

  Future<void> _reveal() async {
    _mutedStart = null;
    final controller = _controller;
    final asked = ++_asked;
    bool current() =>
        _isCurrent(controller) &&
        asked == _asked &&
        !widget.muted &&
        _phase == _Phase.playing &&
        _signals!.read(_clip.playing) &&
        !_signals!.read(_clip.ended);
    try {
      final position = await controller.position;
      if (!current()) return;
      await _align(controller, current, position: position);
      if (!current()) return;
      await controller.setVolume(_volume);
    } on Exception catch (error) {
      if (current()) _fail(controller, error);
    }
  }

  Future<void> _align(
    VideoPlayerController controller,
    bool Function() current, {
    Duration? position,
  }) async {
    final signals = _signals!;
    final target = _clip.timeIn(signals)!;
    if (position != null && (target - position).abs() <= _syncTolerance) return;
    final lead = position == null ? Duration.zero : _preroll;
    await controller.seekTo(target + lead);
    if (!current()) return;
    final now = _clip.timeIn(signals)!;
    if ((now - target).abs() > _syncTolerance) {
      await controller.seekTo(now + lead);
    }
  }

  /// Follows the clip's signals once they are settled. A jump through the
  /// deck plays whole stages at once, and a clip that started and ended on
  /// the way should not start.
  void _followSoon() {
    if (_following) return;
    _following = true;
    scheduleMicrotask(() {
      _following = false;
      if (mounted) _follow();
    });
  }

  /// Plays, or freezes the video on its first frame, as the clip's signals
  /// say. A play the script asks for again, after the clip ended, starts
  /// from the first frame.
  void _follow() {
    final signals = _signals;
    if (signals == null) return;
    _join(signals);
    if (_failed) {
      if (!signals.read(_clip.playing) || signals.read(_clip.ended)) return;
      _phase = _Phase.starting;
      _report();
      return;
    }
    if (!_ready) return;
    if (!signals.read(_clip.playing)) {
      if (_phase == _Phase.waiting) return;
      _phase = _Phase.waiting;
      _stopWatching();
      unawaited(_ask(play: false));
      return;
    }
    if (signals.read(_clip.ended)) return;
    if (_phase case _Phase.starting || _Phase.playing) return;
    if (_phase == _Phase.waiting && _isOver) {
      _report();
      unawaited(_ask(play: false, from: _joined!));
      return;
    }
    final from = _phase == _Phase.waiting ? _startIn(signals) : Duration.zero;
    _phase = _Phase.starting;
    _startWatching();
    unawaited(_ask(play: true, from: from));
  }

  void _join(Signals signals) {
    if (!signals.read(_clip.playing)) {
      _joined = null;
      return;
    }
    if (_clip.syncTo == null) _joined ??= _clip.timeIn(signals);
  }

  /// Whether the clip had played out before this player came, such as after
  /// a jump back to the slide.
  bool get _isOver {
    final (joined, length) = (_joined, _clip.length);
    return !_clip.loop && joined != null && length != null && joined >= length;
  }

  /// Where a clip that already plays goes on: at the last frame a player
  /// before this one showed, or at the time it keeps itself.
  Duration _startIn(Signals signals) {
    final shown = signals.read(_clip.position);
    return shown > Duration.zero ? shown : _joined ?? Duration.zero;
  }

  Future<void> _ask({required bool play, Duration from = Duration.zero}) async {
    final controller = _controller;
    final asked = ++_asked;
    bool isOver() => asked != _asked || !_isCurrent(controller);
    try {
      if (!play || controller.value.isPlaying) await controller.pause();
      if (isOver()) return;
      if (play && _clip.syncTo != null) {
        await _align(controller, () => !isOver());
      } else {
        await controller.seekTo(from);
      }
      if (isOver() || !play || _signals!.read(_clip.ended)) return;
      if (controller.value.volume != _volume) {
        await controller.setVolume(_volume);
        if (isOver()) return;
      }
      _preroll = Duration.zero;
      _mutedStart = widget.muted && _keepsTime
          ? controller.value.position
          : null;
      await controller.play();
    } on Exception catch (error) {
      if (!isOver()) _fail(controller, error);
    }
  }

  void _startWatching() {
    _stopWatching();
    if (_clip.loop) return;
    _reached = Duration.zero;
    _still = 0;
    _watch = Timer.periodic(_look, (_) => _lookForStall());
  }

  void _stopWatching() {
    _watch?.cancel();
    _watch = null;
  }

  void _lookForStall() {
    final value = _controller.value;
    final paused = _phase == _Phase.playing && !value.isPlaying;
    if (paused || value.position != _reached) {
      _reached = value.position;
      _still = 0;
      return;
    }
    if (++_still >= _mostStill) _fail(_controller, "it stands still");
  }

  void _onVideo() {
    final value = _controller.value;
    if (value.hasError && !_failed) {
      return _fail(_controller, value.errorDescription);
    }
    final signals = _signals;
    if (_phase == _Phase.playing &&
        value.isPlaying &&
        signals != null &&
        signals.read(_clip.playing) &&
        signals.read(_clip.position) != value.position) {
      if (_mutedStart case final start? when value.position > start) {
        _mutedStart = null;
        final now = _clip.timeIn(signals)!;
        final lag = now - value.position;
        if (now - start < _look && lag > Duration.zero && lag < 250.ms) {
          _preroll = lag;
        }
      }
      signals.set(_clip.position, value.position);
    }
    switch (_phase) {
      case _Phase.starting when value.isPlaying:
        _phase = _Phase.playing;
      case _Phase.playing when !value.isPlaying && !_clip.loop:
        if (value.isCompleted || value.position >= value.duration) _report();
      case _:
        break;
    }
  }

  /// Tells the script the clip ended, once per play.
  void _report() {
    final signals = _signals;
    if (_phase == _Phase.ended || signals == null) return;
    _phase = _Phase.ended;
    _stopWatching();
    signals.set(_clip.ended, true);
  }

  void _cancelSubscriptions() {
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _subscriptions.clear();
  }

  @override
  void dispose() {
    _cancelSubscriptions();
    _release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = _controller.value.size;
    if (_failed) {
      return _Still(
        clip: _clip,
        fit: widget.fit,
        label: "${_clip.name} could not play",
      );
    }
    if (!_ready || size.isEmpty) {
      return _clip.poster == null
          ? const SizedBox.expand()
          : _Still(clip: _clip, fit: widget.fit);
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_clip.poster != null) _Still(clip: _clip, fit: widget.fit),
        FittedBox(
          fit: widget.fit,
          clipBehavior: Clip.hardEdge,
          child: SizedBox.fromSize(size: size, child: VideoPlayer(_controller)),
        ),
      ],
    );
  }
}
