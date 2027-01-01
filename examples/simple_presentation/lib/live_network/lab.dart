import "dart:async";

import "package:flutter/animation.dart";
import "package:presentor/live_input.dart";
import "package:presentor/presentor.dart";
import "package:simple_presentation/live_network/transfer.dart";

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
      ..set(linkHistory, newLink());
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

  /// Moves the talk on to its transfer step, which starts a transfer, or
  /// starts a new one when the talk is there already.
  void begin() {
    if (_presentor.position.value.stage == 0) return _presentor.nextStage();
    start();
  }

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
      refuse: (value, _) => value < slowestLink || value > fastestLink
          ? "Outside $slowestLink to $fastestLink"
          : whenStopped(),
      script: (value) => _change(BandwidthSet(value)).keyed(_control),
    );
    _visitors = LiveInput<LinkChange>(
      player: _presentor.scripts,
      scope: attempt,
      refuse: (_, read) =>
          videosNow(read) >= mostVideos ? "The sofa is full" : whenStopped(),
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
    if (_presentor.currentSlide?.id != "Download") _stop();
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
