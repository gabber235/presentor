import "dart:math" as math;

import "package:flutter/foundation.dart";
import "package:presentor/live_input.dart";
import "package:presentor/presentor.dart";

/// The size of the file, in megabytes.
const fileSize = 50;

/// How long a transfer is watched.
final transferLength = 20.seconds;

/// The slowest link the slider can set, in megabits per second.
const slowestLink = 2.0;

/// The fastest link the slider can set, in megabits per second.
const fastestLink = 100.0;

/// How many videos can share the link.
const mostVideos = 4;

const _planned = 40.0;
const _videoRate = 5.0;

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

/// A link on which nothing happened yet.
LinkHistory newLink() => LiveSimulation(
  initial: const Transfer(),
  advance: (state, elapsed) => state.after(elapsed),
  apply: (state, change) => state.changed(change),
);

/// Reads how far a saved transfer was.
Duration transferTime(Object? value) {
  if (value is int && value >= 0 && value <= transferLength.inMicroseconds) {
    return Duration(microseconds: value);
  }
  throw const FormatException("Invalid transfer time");
}

/// Writes [change] for a saved transfer.
Map<String, Object> encodeChange(SimulationInput<LinkChange> change) => {
  "at": change.at.inMicroseconds,
  "input": switch (change.input) {
    BandwidthSet(:final bandwidth) => bandwidth,
    VideoStarted() => "start",
    VideoStopped() => "stop",
  },
};

/// Reads the changes that [encodeChange] wrote, as the link they make.
LinkHistory? restoreLink(Object? json) {
  if (json == null) return null;
  if (json is! List<Object?>) throw const FormatException("Invalid transfer");
  var link = newLink();
  for (final entry in json) {
    if (entry case {"at": final int micros, "input": final Object input}) {
      final at = transferTime(micros);
      if (link.inputs.isNotEmpty && at < link.inputs.last.at) {
        throw const FormatException("Transfer inputs are out of order");
      }
      final change = switch (input) {
        final num rate when rate >= slowestLink && rate <= fastestLink =>
          BandwidthSet(rate.toDouble()),
        "start" when link.stateAt(at).videos < mostVideos =>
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
  newLink(),
  (link, change) => link.record(change.at, change.input),
);
