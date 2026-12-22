import "dart:async";
import "dart:io";

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_video/src/video_clip.dart";
import "package:video_player/video_player.dart";

/// Shows [clip], filling its box the way [fit] says, and plays it as the
/// clip's signals say ([VideoClip.playing]).
///
/// Live it opens the video, shows its first frame and plays it, with sound,
/// whenever the script plays the clip; it sets [VideoClip.ended] when the
/// clip played to its end or cannot play. It needs a [Presentation] around
/// it. The clip's poster stays under the video, so nothing blank shows until
/// its first frame is there. Wherever live content is off ([LiveMode]), such as in a thumbnail,
/// the presenter view, a golden test or `presentor deck shoot`, it shows
/// the clip's poster or a plain stand-in and opens no video.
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
    final video = LiveMode.of(context)
        ? _LiveVideo(
            clip: clip,
            fit: fit,
            muted: secret && SecretMode.hiddenOf(context),
          )
        : _Still(clip: clip, fit: fit);
    if (!secret) return video;
    return Secret.blurred(child: video);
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
  _Phase _phase = _Phase.waiting;
  bool _following = false;

  VideoClip get _clip => widget.clip;

  double get _volume => widget.muted ? 0 : _clip.volume;

  @override
  void initState() {
    super.initState();
    _open();
  }

  void _open() {
    _ready = false;
    _failed = false;
    _phase = _Phase.waiting;
    _controller = switch (_clip.source) {
      VideoFile(:final path) => VideoPlayerController.file(File(path)),
      VideoAsset(:final name, :final package) => VideoPlayerController.asset(
        name,
        package: package,
      ),
    }..addListener(_onVideo);
    unawaited(_start(_controller));
  }

  Future<void> _start(VideoPlayerController controller) async {
    try {
      await controller.initialize();
      await controller.setLooping(_clip.loop);
      await controller.setVolume(_volume);
    } on Exception {
      _fail(controller);
      return;
    } on UnimplementedError {
      _fail(controller);
      return;
    }
    if (!mounted || controller != _controller) return;
    if (controller.value.volume != _volume) {
      unawaited(controller.setVolume(_volume));
    }
    setState(() => _ready = true);
    _follow();
  }

  void _fail(VideoPlayerController controller) {
    if (!mounted || controller != _controller) return;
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
      if (oldWidget.muted != widget.muted && _ready) {
        unawaited(_controller.setVolume(_volume));
      }
      return;
    }
    _controller
      ..removeListener(_onVideo)
      ..dispose();
    final signals = _signals;
    _signals = null;
    _cancelSubscriptions();
    _open();
    if (signals != null) didChangeDependencies();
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
      unawaited(_rewind());
      return;
    }
    if (signals.read(_clip.ended)) return;
    if (_phase case _Phase.starting || _Phase.playing) return;
    _phase = _Phase.starting;
    unawaited(_playFromStart());
  }

  Future<void> _rewind() async {
    await _controller.pause();
    await _controller.seekTo(Duration.zero);
  }

  Future<void> _playFromStart() async {
    await _controller.seekTo(Duration.zero);
    if (_phase != _Phase.starting) return;
    await _controller.play();
  }

  void _onVideo() {
    final value = _controller.value;
    if (value.hasError && !_failed) {
      setState(() => _failed = true);
      _report();
      return;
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
    _controller
      ..removeListener(_onVideo)
      ..dispose();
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
