/// A small lesson on bandwidth that the presenter can take over: a download
/// follows a planned slowdown until someone moves the slider. All of it is
/// made up; nothing here uses the network.
///
/// Run it with `flutter run -t lib/live_network.dart`.
library;

import "dart:async";
import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/live_input.dart";
import "package:presentor/presentor.dart";
import "package:presentor/recovery.dart";
import "package:presentor/takes.dart";

void main() => liveNetworkDeck().run();

/// The lesson: the download, then what became of it.
Deck liveNetworkDeck() => Deck(
  title: "Live network",
  background: SlideBackground.sky,
  designSize: const Size(1920, 1080),
  builder: (context, child) => TakeSignals(
    saved: [
      SavedSignal(
        "transfer.clock",
        transferClock,
        codec: SavedCodec(
          encode: (time) => time.inMicroseconds,
          decode: (json, _) => _transferTime(json),
        ),
      ),
      SavedSignal(
        "transfer.history",
        linkHistory,
        codec: SavedCodec(
          encode: (link) => link?.inputs.map(_encodeChange).toList(),
          decode: (json, _) => _restoreLink(json),
        ),
      ),
    ],
    child: child,
  ),
  slides: const [DownloadSlide(), ResultSlide()],
);

/// The size of the file, in megabytes.
const fileSize = 50;

/// How long a transfer is watched.
final transferLength = 20.seconds;

const _slowest = 2.0;
const _fastest = 100.0;
const _planned = 40.0;
const _videoRate = 5.0;
const _mostVideos = 4;

/// The link at one moment. Speeds are in megabits per second.
@immutable
class Transfer {
  /// Creates the state of a link.
  const Transfer({
    this.bandwidth = _planned,
    this.speed = _planned,
    this.megabits = 0,
    this.videos = 0,
  });

  /// What the link can carry.
  final double bandwidth;

  /// What the download gets of it now.
  final double speed;

  /// What the download delivered.
  final double megabits;

  /// How many videos share the link.
  final int videos;

  /// What the download delivered, in megabytes.
  double get megabytes => megabits / 8;

  /// Whether the whole file is there.
  bool get isComplete => megabytes >= fileSize;

  /// What the videos use together: what they need, or a fair share of a
  /// link that is too slow for that.
  double get videoSpeed =>
      videos * math.min(_videoRate, bandwidth / (videos + 1));

  double get _room => bandwidth - videoSpeed;

  /// This link [elapsed] later. A download speeds up gradually when it gets
  /// more room, and uses nothing once the file is there.
  Transfer after(Duration elapsed) {
    if (isComplete) {
      return Transfer(
        bandwidth: bandwidth,
        speed: 0,
        megabits: megabits,
        videos: videos,
      );
    }
    const settling = 0.5;
    final seconds = elapsed.inMicroseconds / Duration.microsecondsPerSecond;
    final left = math.exp(-seconds / settling);
    final missing = _room - speed;
    return Transfer(
      bandwidth: bandwidth,
      speed: _room - missing * left,
      megabits: math.min(
        megabits + _room * seconds - missing * settling * (1 - left),
        fileSize * 8,
      ),
      videos: videos,
    );
  }

  /// This link with [change] made. The download slows down at once when it
  /// loses room.
  Transfer changed(LinkChange change) {
    final next = Transfer(
      bandwidth: switch (change) {
        BandwidthSet(:final bandwidth) => bandwidth,
        VideoStarted() || VideoStopped() => bandwidth,
      },
      speed: speed,
      megabits: megabits,
      videos: switch (change) {
        VideoStarted() => videos + 1,
        VideoStopped() => videos - 1,
        BandwidthSet() => videos,
      },
    );
    return Transfer(
      bandwidth: next.bandwidth,
      speed: math.min(speed, next._room),
      megabits: megabits,
      videos: next.videos,
    );
  }
}

/// What can happen to the link.
@immutable
sealed class LinkChange {
  const LinkChange();
}

/// The link carries [bandwidth] megabits per second from now on.
final class BandwidthSet extends LinkChange {
  /// Creates a change to [bandwidth].
  const BandwidthSet(this.bandwidth);

  /// What the link can carry.
  final double bandwidth;

  @override
  bool operator ==(Object other) =>
      other is BandwidthSet && other.bandwidth == bandwidth;

  @override
  int get hashCode => bandwidth.hashCode;
}

/// Someone starts to watch a video.
final class VideoStarted extends LinkChange {
  /// Creates the start of a video.
  const VideoStarted();
}

/// Someone stops watching.
final class VideoStopped extends LinkChange {
  /// Creates the end of a video.
  const VideoStopped();
}

/// A transfer with every change made to its link.
typedef LinkHistory = LiveSimulation<Transfer, LinkChange>;

LinkHistory _newLink() => LiveSimulation(
  initial: const Transfer(),
  advance: (state, elapsed) => state.after(elapsed),
  apply: (state, change) => state.changed(change),
);

Duration _transferTime(Object? value) {
  if (value is int && value >= 0 && value <= transferLength.inMicroseconds) {
    return Duration(microseconds: value);
  }
  throw const FormatException("Invalid transfer time");
}

Map<String, Object> _encodeChange(SimulationInput<LinkChange> change) => {
  "at": change.at.inMicroseconds,
  "input": switch (change.input) {
    BandwidthSet(:final bandwidth) => bandwidth,
    VideoStarted() => "start",
    VideoStopped() => "stop",
  },
};

LinkHistory? _restoreLink(Object? json) {
  if (json == null) return null;
  if (json is! List<Object?>) throw const FormatException("Invalid transfer");
  var link = _newLink();
  for (final entry in json) {
    if (entry case {"at": final int micros, "input": final Object input}) {
      final at = _transferTime(micros);
      if (link.inputs.isNotEmpty && at < link.inputs.last.at) {
        throw const FormatException("Transfer inputs are out of order");
      }
      final change = switch (input) {
        final num rate when rate >= _slowest && rate <= _fastest =>
          BandwidthSet(rate.toDouble()),
        "start" when link.stateAt(at).videos < _mostVideos =>
          const VideoStarted(),
        "stop" when link.stateAt(at).videos > 0 => const VideoStopped(),
        _ => throw const FormatException("Invalid link change"),
      };
      link = link.record(at, change);
    } else {
      throw const FormatException("Invalid transfer input");
    }
  }
  return link;
}

/// The slowdown the lesson plays when nobody steps in.
final List<SimulationInput<LinkChange>> plannedChanges = [
  for (var step = 1; step <= 20; step++)
    SimulationInput(
      5.seconds + 100.ms * step,
      BandwidthSet(_planned - (_planned - 6) * step / 20),
    ),
];

/// The transfer as it goes when nobody steps in.
final LinkHistory plannedLink = plannedChanges.fold(
  _newLink(),
  (link, change) => link.record(change.at, change.input),
);

/// How far the transfer is. It moves with the scripts, so it stands still
/// while the presenter looks back at something earlier.
final transferClock = Signal.constant(
  Duration.zero,
  debugLabel: "transfer_clock",
);

/// The transfer of this performance, or null before the first one.
final linkHistory = Signal<LinkHistory?>.constant(
  null,
  debugLabel: "link_history",
);

Script _change(LinkChange change) => act((tx) {
  final at = tx.read(transferClock);
  final link = tx.read(linkHistory);
  if (link == null || at >= transferLength) return nothing;
  tx.set(linkHistory, link.record(at, change));
  return nothing;
});

/// Whoever plays a script under this key controls the bandwidth.
const _control = "bandwidth";

Script _plan() {
  var before = Duration.zero;
  final steps = <Script>[];
  for (final change in plannedChanges) {
    steps
      ..add(wait(change.at - before))
      ..add(_change(change.input));
    before = change.at;
  }
  return steps.sequence().keyed(_control);
}

Script _transfer() => [
  act((tx) {
    tx
      ..set(transferClock, Duration.zero)
      ..set(linkHistory, _newLink());
    return nothing;
  }),
  [
    transferClock(
      transferLength,
      transferLength,
      curve: Curves.linear,
      builder: (begin, end) => ClosureTween(
        begin: begin,
        end: end,
        closure: (progress) => begin + (end - begin) * progress,
      ),
    ),
    _plan(),
  ].all(),
].sequence();

/// Runs transfers in one presentation and takes the input for them.
///
/// Every copy of the slide, such as the one in the presenter view, shares
/// the lab of its presentation.
class NetworkLab {
  NetworkLab._(this._presentor) {
    _presentor
      ..listen(_startOnCue)
      ..position.addListener(_stopOnLeaving);
  }

  /// The lab of [presentor], which lives as long as it does.
  factory NetworkLab.of(Presentor presentor) =>
      _labs[presentor] ??= NetworkLab._(presentor);

  static final _labs = Expando<NetworkLab>("network lab");

  final Presentor _presentor;
  final _household = StreamController<LiveEvent<LinkChange>>.broadcast(
    sync: true,
  );
  final _videos = <ScriptHandle>[];
  ScriptHandle? _run;
  LiveInput<double>? _bandwidth;
  LiveInput<LinkChange>? _visitors;
  int _attempt = 0;
  int _messages = 0;

  /// Whether a transfer is under way that input can change.
  bool get isRunning =>
      _run?.status == ScriptStatus.running && _presentor.parked.value == null;

  /// Starts a new transfer, in place of the one under way.
  ///
  /// Each transfer has inputs of its own, so a message meant for an earlier
  /// one is refused.
  void start() {
    _stop();
    final attempt = ++_attempt;
    String? whenStopped() => isRunning ? null : "No transfer is under way";
    _bandwidth = LiveInput(
      player: _presentor.scripts,
      refuse: (value, _) => value < _slowest || value > _fastest
          ? "Outside $_slowest to $_fastest"
          : whenStopped(),
      script: (value) => _change(BandwidthSet(value)).keyed(_control),
    );
    _visitors = LiveInput<LinkChange>(
      player: _presentor.scripts,
      scope: attempt,
      refuse: (_, read) =>
          videosNow(read) >= _mostVideos ? "The sofa is full" : whenStopped(),
      script: (change) => [
        _change(change),
        wait(5.seconds),
        _change(const VideoStopped()),
      ].sequence(),
    )..listen(_household.stream, onReceipt: _keep);
    _run = _presentor.scripts.play(_transfer());
  }

  /// How many videos play now.
  static int videosNow(SignalReader read) =>
      read(linkHistory)?.stateAt(read(transferClock)).videos ?? 0;

  /// Sets the bandwidth by hand, which ends the planned slowdown.
  LiveReceipt? setBandwidth(double value) => _bandwidth?.add(value);

  /// Lets someone at home start a video.
  ///
  /// The message comes in twice, as it can from a service that was not sure
  /// it arrived. It has one id, so there is one video.
  void startVideo() {
    final event = LiveEvent<LinkChange>(
      "video ${++_messages}",
      const VideoStarted(),
      scope: _attempt,
    );
    _household
      ..add(event)
      ..add(event);
  }

  void _keep(LiveEvent<LinkChange> event, LiveReceipt receipt) {
    if (receipt case LiveAccepted(:final handle)) _videos.add(handle);
  }

  /// Only playing on tells cues, so thumbnails and jumps start nothing.
  void _startOnCue(PresentationEvent event) {
    if (event case PresentationCue(
      :final cue,
      isReview: false,
    ) when cue.key == "Download/transfer") {
      start();
    }
  }

  /// Looking back at something earlier only holds the transfer.
  void _stopOnLeaving() {
    if (_presentor.parked.value != null) return;
    if (_presentor.currentSlide is! DownloadSlide) _stop();
  }

  void _stop() {
    _bandwidth?.dispose();
    _visitors?.dispose();
    _run?.cancel();
    for (final video in _videos) {
      video.cancel();
    }
    _videos.clear();
  }
}

/// A file on its way over a link that slows down.
class DownloadSlide extends Slide {
  /// Creates the slide.
  const DownloadSlide();

  @override
  String get id => "Download";

  @override
  String get heading => "Can 50 MB arrive in 20 seconds?";

  @override
  Widget build(BuildContext context) => const _DownloadPage();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("ready", (ref) sync* {
      ref.say("The link carries 40 megabits a second. Will the file make it?");
      yield runningHeading.play();
    });
    yield ref.stage("transfer", (ref) sync* {
      ref
        ..say("After five seconds the link slows down.")
        ..say("Drag the slider to step in, or let someone start a video.")
        ..plan(transferLength);
    });
  }
}

/// How the transfer of this performance went, next to the planned one.
class ResultSlide extends Slide {
  /// Creates the slide.
  const ResultSlide();

  @override
  String get id => "Result";

  @override
  String get heading => "Every second of speed counts";

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Widget build(BuildContext context) => const _ResultPage();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("graph", (ref) sync* {
      ref.say("The file remembers every speed the link had, not only the last");
      yield runningHeading.play(_drawn(1, 1800.ms, curve: Curves.easeInOut));
    });
  }
}

final _drawn = Signal.constant(0.0, debugLabel: "result_drawn");

class _DownloadPage extends ConsumerWidget {
  const _DownloadPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lab = TakeReplayScope.maybeOf(context) == null
        ? NetworkLab.of(Presentation.maybePresentorOf(context)!)
        : null;
    final tokens = context.slide;
    final link = ref.watch(linkHistory);
    final time = ref.watch(transferClock);
    final state = (link ?? plannedLink).stateAt(time);
    return SlideFrame.titled(
      gap: 20,
      child: Column(
        children: [
          Expanded(
            child: CustomPaint(
              size: Size.infinite,
              painter: _LinkPainter(state, time, tokens),
            ),
          ),
          SizedBox(
            height: 190,
            child: CustomPaint(
              size: Size.infinite,
              painter: _SpeedPainter(link, time, tokens),
            ),
          ),
          const SizedBox(height: 30),
          _Controls(
            lab: lab,
            state: state,
            hasStarted: link != null,
            isRunning:
                lab?.isRunning ?? (link != null && time < transferLength),
          ),
          const SizedBox(height: 34),
        ],
      ),
    );
  }
}

/// The controls keep out of the keyboard's way: arrows and space stay with
/// the presentation, also after a click on one of them.
class _Controls extends StatelessWidget {
  const _Controls({
    required this.lab,
    required this.state,
    required this.hasStarted,
    required this.isRunning,
  });

  final NetworkLab? lab;
  final Transfer state;
  final bool hasStarted;
  final bool isRunning;

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final video = _videoColor(tokens);
    final button = ButtonStyle(
      textStyle: WidgetStatePropertyAll(tokens.label.copyWith(fontSize: 28)),
      iconSize: const WidgetStatePropertyAll(36),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 32, vertical: 26),
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    );
    return ExcludeFocus(
      child: Row(
        children: [
          FilledButton.icon(
            style: button,
            onPressed: () => lab?.start(),
            icon: Icon(
              hasStarted ? Icons.replay_rounded : Icons.play_arrow_rounded,
            ),
            label: Text(hasStarted ? "Again" : "Start"),
          ),
          const SizedBox(width: 40),
          SizedBox(
            width: 290,
            child: Text.rich(
              TextSpan(
                text: "${state.bandwidth.round()}",
                style: tokens.numbers.copyWith(fontSize: 60),
                children: [TextSpan(text: " Mbit/s", style: tokens.body)],
              ),
              textAlign: TextAlign.right,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 18,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 24),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 40),
              ),
              child: Slider(
                min: _slowest,
                max: _fastest,
                value: state.bandwidth,
                semanticFormatterCallback: (value) =>
                    "${value.round()} megabits per second",
                onChanged: isRunning
                    ? (value) => lab?.setBandwidth(value.roundToDouble())
                    : null,
              ),
            ),
          ),
          const SizedBox(width: 24),
          FilledButton.icon(
            style: button.merge(
              FilledButton.styleFrom(
                backgroundColor: video,
                foregroundColor: tokens.textOn(video),
              ),
            ),
            onPressed: isRunning && state.videos < _mostVideos
                ? () => lab?.startVideo()
                : null,
            icon: const Icon(Icons.live_tv_rounded),
            label: const Text("Start a video"),
          ),
        ],
      ),
    );
  }
}

class _ResultPage extends ConsumerWidget {
  const _ResultPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final link = ref.watch(linkHistory);
    final end = link == null ? transferLength : ref.watch(transferClock);
    final drawn = ref.watch(_drawn);
    final tokens = context.slide;
    return SlideFrame.titled(
      gap: 20,
      child: Column(
        children: [
          Expanded(
            child: CustomPaint(
              size: Size.infinite,
              painter: _ResultPainter(link, end, drawn, tokens),
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            height: 190,
            child: CustomPaint(
              size: Size.infinite,
              painter: _SpeedPainter(link ?? plannedLink, end * drawn, tokens),
            ),
          ),
          const SizedBox(height: 34),
        ],
      ),
    );
  }
}

double _across(Duration time) =>
    time.inMicroseconds / transferLength.inMicroseconds;

/// The server, the link and the file as it fills up. Each tile is one
/// megabyte, and the tiles on the link are the ones that arrive next.
class _LinkPainter extends CustomPainter {
  _LinkPainter(this.state, this.time, this.tokens);

  final Transfer state;
  final Duration time;
  final SlideTheme tokens;

  static const _tilesOnLink = 9;
  static const _columns = 10;

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.height * 0.44;
    final screen = Rect.fromLTWH(size.width - 720, middle - 200, 720, 400);
    final link = Rect.fromLTRB(150, middle, screen.left, middle);
    _drawLink(canvas, link);
    _drawServer(canvas, Rect.fromLTWH(0, middle - 150, 170, 300));
    _drawFile(canvas, screen);
  }

  void _drawLink(Canvas canvas, Rect line) {
    final width = 80 + state.bandwidth * 1.8;
    final pipe = Rect.fromCenter(
      center: line.center,
      width: line.width,
      height: width,
    );
    final shared = width * state.videoSpeed / state.bandwidth;
    final lane = Rect.fromLTRB(
      pipe.left,
      pipe.top,
      pipe.right,
      pipe.bottom - shared,
    );
    canvas
      ..inspectAs("link")
      ..drawRect(pipe, Paint()..color = tokens.accent.withValues(alpha: 0.24))
      ..save()
      ..clipRect(pipe);
    final side = math.min(52.0, lane.height - 8);
    final first = state.megabytes.floor();
    final last = math.min(first + _tilesOnLink + 1, fileSize);
    for (var tile = first; tile < last; tile++) {
      final share = 1 - (tile + 1 - state.megabytes) / _tilesOnLink;
      _drawTile(
        canvas,
        Offset(lane.left + share * lane.width, lane.center.dy),
        side,
        tile,
      );
    }
    canvas.restore();
    if (state.videos > 0) _drawVideos(canvas, pipe, shared);
  }

  void _drawVideos(Canvas canvas, Rect pipe, double height) {
    final color = _videoColor(tokens);
    final band = Rect.fromLTRB(
      pipe.left,
      pipe.bottom - height,
      pipe.right,
      pipe.bottom,
    );
    canvas
      ..drawRect(band, Paint()..color = color)
      ..save()
      ..clipRect(band);
    const spacing = 90.0;
    final arrow = math.min(12.0, height * 0.3);
    final shift = time.inMilliseconds * 0.25 % spacing;
    final light = Paint()..color = tokens.textOn(color);
    for (var x = band.left - spacing + shift; x < band.right; x += spacing) {
      canvas.drawPath(_play(Offset(x, band.center.dy), arrow), light);
    }
    canvas.restore();
    for (var video = 0; video < state.videos; video++) {
      final screen = Rect.fromLTWH(
        pipe.right - 130 - video * 124,
        pipe.bottom + 28,
        104,
        68,
      );
      canvas
        ..drawRRect(
          RRect.fromRectAndRadius(screen, const Radius.circular(12)),
          Paint()..color = color,
        )
        ..drawPath(_play(screen.center, 16), light);
    }
  }

  static Path _play(Offset at, double half) => Path()
    ..moveTo(at.dx - half * 0.7, at.dy - half)
    ..lineTo(at.dx + half, at.dy)
    ..lineTo(at.dx - half * 0.7, at.dy + half)
    ..close();

  void _drawServer(Canvas canvas, Rect box) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(box, const Radius.circular(22)),
      Paint()..color = tokens.ink,
    );
    for (var unit = 0; unit < 4; unit++) {
      final slot = Rect.fromLTWH(
        box.left + 18,
        box.top + 20 + unit * 68,
        box.width - 36,
        54,
      );
      canvas
        ..drawRRect(
          RRect.fromRectAndRadius(slot, const Radius.circular(10)),
          Paint()..color = tokens.surface.withValues(alpha: 0.18),
        )
        ..drawCircle(
          slot.centerLeft + const Offset(24, 0),
          8,
          Paint()..color = tokens.shape(unit),
        );
    }
  }

  void _drawFile(Canvas canvas, Rect screen) {
    final frame = RRect.fromRectAndRadius(screen, const Radius.circular(28));
    canvas
      ..drawRRect(frame, Paint()..color = tokens.ink)
      ..drawRRect(frame.deflate(12), Paint()..color = tokens.surface);

    const side = 54.0;
    const step = 64.0;
    final corner =
        screen.center -
        const Offset(
          (_columns - 1) * step / 2,
          (fileSize / _columns) * step / 2 - step / 2,
        );
    for (var tile = 0; tile < fileSize; tile++) {
      final at =
          corner + Offset(tile % _columns * step, (tile ~/ _columns) * step);
      final landed = ((state.megabytes - tile - 1) / 0.4).clamp(0.0, 1.0);
      if (landed < 1) {
        canvas.drawRRect(
          _tile(at, side),
          Paint()..color = tokens.muted.withValues(alpha: 0.13),
        );
      }
      if (state.megabytes < tile + 1) continue;
      final isLast = tile == fileSize - 1;
      _drawTile(canvas, at, side * (isLast ? 1 : 0.6 + 0.4 * landed), tile);
    }
    canvas
      ..drawText(
        "${state.megabytes.floor()}",
        tokens.numbers.copyWith(fontSize: 64),
        Offset(screen.center.dx - 12, screen.bottom + 52),
        anchor: Alignment.centerRight,
      )
      ..drawText(
        "of $fileSize MB",
        tokens.body,
        Offset(screen.center.dx + 6, screen.bottom + 57),
      );
  }

  static RRect _tile(Offset center, double side) => RRect.fromRectAndRadius(
    Rect.fromCenter(center: center, width: side, height: side),
    Radius.circular(side * 0.24),
  );

  void _drawTile(Canvas canvas, Offset center, double side, int tile) =>
      canvas.drawRRect(
        _tile(center, side),
        Paint()..color = tokens.shape(tile * 7 ~/ 3),
      );

  @override
  bool shouldRepaint(_LinkPainter old) =>
      old.state != state || old.time != time || old.tokens != tokens;
}

/// The color of everything about the videos: their button, their share of
/// the link and their screens.
Color _videoColor(SlideTheme tokens) => tokens.shape(1);

const _chartMargin = EdgeInsets.fromLTRB(150, 12, 250, 34);

/// The speed of the download so far, second by second.
class _SpeedPainter extends CustomPainter {
  _SpeedPainter(this.link, this.time, this.tokens);

  final LinkHistory? link;
  final Duration time;
  final SlideTheme tokens;

  @override
  void paint(Canvas canvas, Size size) {
    final plot = Plot(Offset.zero & size, _chartMargin);
    final color = tokens.accent;
    plot.drawAxis(canvas, tokens.muted.withValues(alpha: 0.5));
    for (final second in [0, 5, 10, 15, 20]) {
      canvas.drawText(
        "$second s",
        tokens.small,
        Offset(plot.x(second / 20), plot.area.bottom + 6),
        anchor: Alignment.topCenter,
      );
    }
    canvas.drawText(
      "Speed",
      tokens.small,
      Offset(plot.area.left - 24, plot.area.center.dy),
      anchor: Alignment.centerRight,
    );
    final link = this.link;
    if (link == null || time == Duration.zero) return;
    double up(double across) =>
        link.stateAt(transferLength * across).speed / _fastest;
    final end = _across(time);
    final line = plot.trace(0, end, up);
    canvas.drawPath(
      Path.from(line)
        ..lineTo(plot.x(end), plot.area.bottom)
        ..lineTo(plot.x(0), plot.area.bottom)
        ..close(),
      Paint()..color = color.withValues(alpha: 0.25),
    );
    plot.drawSeries(canvas, line, color, name: "speed");
    canvas.drawCircle(plot.at(end, up(end)), 11, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SpeedPainter old) =>
      old.link != link || old.time != time || old.tokens != tokens;
}

/// What was delivered over time, against what the plan would have.
class _ResultPainter extends CustomPainter {
  _ResultPainter(this.link, this.end, this.drawn, this.tokens);

  final LinkHistory? link;
  final Duration end;
  final double drawn;
  final SlideTheme tokens;

  @override
  void paint(Canvas canvas, Size size) {
    final plot = Plot(Offset.zero & size, _chartMargin, stroke: 9);
    final top = fileSize * 1.08;
    double share(LinkHistory link, double across) =>
        link.stateAt(transferLength * across).megabytes / top;

    final goal = plot.y(fileSize / top);
    canvas
      ..drawPath(
        (Path()
              ..moveTo(plot.area.left, goal)
              ..lineTo(plot.area.right, goal))
            .dashed(dash: 4, gap: 14),
        Paint()
          ..color = tokens.muted
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4,
      )
      ..drawText(
        "$fileSize MB",
        tokens.body,
        Offset(plot.area.left - 24, goal),
        anchor: Alignment.centerRight,
      );
    plot.drawAxis(canvas, tokens.muted.withValues(alpha: 0.5));
    if (drawn == 0) return;

    final run = link ?? plannedLink;
    final until = _across(end) * drawn;
    final accent = tokens.accent;
    final quiet = tokens.muted;
    final names = tokens.label.copyWith(fontSize: 30);
    String amount(LinkHistory link, double across) =>
        "${link.stateAt(transferLength * across).megabytes.floor()} MB";

    final tookOver = link != null && !_followsPlan(run);
    if (tookOver) {
      plot.drawSeries(
        canvas,
        plot.trace(0, drawn, (across) => share(plannedLink, across)),
        quiet,
        name: "planned",
        dashed: (dash: 18, gap: 18),
      );
    }
    plot.drawSeries(
      canvas,
      plot.trace(0, until, (across) => share(run, across)),
      accent,
      name: "delivered",
    );
    final tip = plot.at(until, share(run, until));
    canvas.drawCircle(tip, 14, Paint()..color = accent);
    plot.drawNames(
      canvas,
      [
        PlotName(
          amount(run, until),
          names.copyWith(color: tokens.readable(accent, on: tokens.surface)),
          tip,
        ),
        if (tookOver)
          PlotName(
            "Plan ${amount(plannedLink, drawn)}",
            names.copyWith(color: quiet),
            plot.at(drawn, share(plannedLink, drawn)),
          ),
      ],
      gap: 28,
      spacing: 44,
    );
  }

  bool _followsPlan(LinkHistory run) {
    final planned = plannedChanges.where((change) => change.at <= end).toList();
    if (run.inputs.length != planned.length) return false;
    for (final (index, change) in planned.indexed) {
      if (run.inputs[index] != change) return false;
    }
    return true;
  }

  @override
  bool shouldRepaint(_ResultPainter old) =>
      old.link != link ||
      old.end != end ||
      old.drawn != drawn ||
      old.tokens != tokens;
}
