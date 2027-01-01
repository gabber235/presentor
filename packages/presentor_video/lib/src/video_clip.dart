import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Where a [VideoClip] is read from.
sealed class VideoSource {
  const VideoSource();
}

/// A video file on the computer that presents, at [path]. A talk that is
/// also built for the web needs a [VideoAsset], which goes with it.
final class VideoFile extends VideoSource {
  /// The file at [path].
  const VideoFile(this.path);

  /// The path of the file, such as `/Users/presenter/Movies/party.mov`.
  final String path;
}

/// A video bundled with the app as the asset [name], of [package] when it
/// comes from another package.
final class VideoAsset extends VideoSource {
  /// The asset [name], of [package] when given.
  const VideoAsset(this.name, {this.package});

  /// The asset key, such as `assets/party.mp4`.
  final String name;

  /// The package the asset belongs to, or `null` for the app's own.
  final String? package;
}

/// A video a slide shows with a [VideoView], and the signals its script
/// plays it with.
///
/// The clip waits frozen on its first frame until the script sets
/// [playing], such as with `yield clip.play()`, and plays with sound
/// from its start. Set [playing] back to `false` ([stop]) to freeze it on
/// its first frame again. A clip that does not [loop] sets [ended] once it
/// played to its end, which the script can wait for with [untilEnded].
///
/// Like a signal, a clip is declared once, outside the slide, so the slide
/// and its script share it:
///
/// ```dart
/// final party = VideoClip.asset(
///   "assets/party.mp4",
///   name: "party",
///   length: 3.4.seconds,
/// );
///
/// // In build: VideoView(party)
/// // In the script:
/// yield ref.stage("play", (ref) sync* {
///   yield party.play();
///   yield party.untilEnded(ref);
/// });
/// ```
///
/// Give the clip its [length], and it keeps its own time from [play] on. The
/// film of a recorded show then finds the right frame, coming back to the
/// slide goes on where the clip would be, and [untilEnded] knows how long to
/// wait.
///
/// Only the live presentation plays it. A still of the slide, such as a
/// thumbnail, the presenter view, a golden test or `presentor deck shoot`,
/// shows [poster], or a plain stand-in without one. There, and in the play
/// through of the deck that jumps land on, the clip never ends by itself,
/// so a wait for its end lasts as long as it may.
class VideoClip {
  /// The clip of [source], whose signals are labelled after [name].
  VideoClip(
    this.source, {
    required this.name,
    this.loop = false,
    this.volume = 1,
    this.length,
    this.syncTo,
    this.poster,
  }) : assert(volume >= 0 && volume <= 1, "volume runs from 0 to 1"),
       playing = Signal.constant(false, debugLabel: "${name}_playing"),
       position = Signal.constant(
         Duration.zero,
         debugLabel: "${name}_position",
       ),
       ended = Signal.constant(false, debugLabel: "${name}_ended"),
       _played = Signal.constant(Duration.zero, debugLabel: "${name}_played");

  /// The clip of the video file at [path], such as a `.mov` or `.mp4`; on
  /// macOS also HEVC, as in the clip of an iPhone Live Photo.
  VideoClip.file(
    String path, {
    required String name,
    bool loop = false,
    double volume = 1,
    Duration? length,
    Duration Function(Signals)? syncTo,
    ImageProvider? poster,
  }) : this(
         VideoFile(path),
         name: name,
         loop: loop,
         volume: volume,
         length: length,
         syncTo: syncTo,
         poster: poster,
       );

  /// The clip of the asset [asset], of [package] when given.
  VideoClip.asset(
    String asset, {
    required String name,
    String? package,
    bool loop = false,
    double volume = 1,
    Duration? length,
    Duration Function(Signals)? syncTo,
    ImageProvider? poster,
  }) : this(
         VideoAsset(asset, package: package),
         name: name,
         loop: loop,
         volume: volume,
         length: length,
         syncTo: syncTo,
         poster: poster,
       );

  /// Where the video is read from.
  final VideoSource source;

  /// The name the clip's signals are labelled with, for inspecting them.
  final String name;

  /// Whether the clip starts over at its end, and so never [ended].
  final bool loop;

  /// How loud the clip plays, from 0 (silent) to 1 (its own level).
  final double volume;

  /// How long the clip plays, or null when that is not known.
  final Duration? length;

  /// The current time of accompanying animation, such as highlighted words.
  /// A live player samples this when it starts and before a reveal restores
  /// sound. Without it the clip keeps its own time when it has a [length],
  /// and follows its playback position otherwise.
  final Duration Function(Signals)? syncTo;

  /// What a still of the slide shows in place of the video, such as the
  /// photo of a Live Photo, or `null` for a plain stand-in.
  final ImageProvider? poster;

  /// Whether the clip plays: `false` freezes it on its first frame, and
  /// setting it to `true` plays it from there.
  final Signal<bool> playing;

  /// The last position reported by the live player. A review parks this
  /// value with the slide, so a new player can seek to it on return.
  final Signal<Duration> position;

  /// Whether the clip, while [playing], played to its end, or failed to
  /// play. The live player and [untilEnded] set it; [play] sets it back.
  final Signal<bool> ended;

  final Signal<Duration> _played;

  /// How long the clip has played by now in [signals], as [syncTo] or its own
  /// time says; `null` for a clip without either.
  Duration? timeIn(Signals signals) =>
      syncTo?.call(signals) ?? (length == null ? null : signals.read(_played));

  /// Plays the clip from its first frame, also again after it ended.
  Script play() => [
    position.set(Duration.zero),
    ended.set(false),
    playing.set(true),
    if (length case final length?) fork(_time(length).keyed(this)),
  ].all();

  Script _time(Duration length) {
    final once = _played(
      length,
      length,
      from: Duration.zero,
      curve: Curves.linear,
    );
    return loop ? once.loop() : once;
  }

  /// Freezes the clip on its first frame.
  Script stop() => [
    playing.set(false),
    ended.set(false),
    position.set(Duration.zero),
    if (length != null) _played.set(Duration.zero).keyed(this),
  ].all();

  /// Whether the clip has played to its end, as the script of [ref] sees
  /// it.
  bool hasEnded(AnimationRef ref) => ref.read(ended);

  /// Waits until the clip has played to its end, or [atMost], whichever
  /// comes first.
  ///
  /// The clip only ends live, so a still of the slide, a jump and the deck's
  /// play through wait [atMost], and a clip that cannot play ends at once.
  /// That is the [length] with a little room for the player to start; give
  /// it for a clip without a [length].
  ///
  /// The clip counts as [ended] from then on, so coming back to this slide
  /// later does not play it, and its sound, again.
  Script untilEnded(AnimationRef ref, {Duration? atMost}) {
    final length = this.length;
    if (atMost == null && length == null) {
      throw ArgumentError.notNull("atMost, for a clip without a length");
    }
    return [
      waitUntil((_) => hasEnded(ref), timeout: atMost ?? length! + _room),
      ended.set(true),
    ].sequence();
  }

  static final _room = 500.ms;

  @override
  String toString() => "VideoClip($name)";
}
