import "dart:io";

import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor/takes.dart";
import "package:presentor_cli/presentor_cli.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_test/src/video_frames.dart";

/// A local performance sampled on the edited output clock, as in Studio.
class TakeFilm {
  TakeFilm._(
    this.deck,
    this.resolved,
    this.revision,
    this._play,
    StudioTimeline timeline,
  ) : _kinds = timeline.kinds,
      _places = {
        for (final stage in timeline.stages)
          stage.key: PresentationPosition(stage.slide, stage.index),
      } {
    if (resolved.segments.any((part) => !_places.containsKey(part.visit.key))) {
      throw const FormatException("The talk no longer has a recorded stage");
    }
  }

  /// Opens a complete recording and checks its saved edits before drawing.
  factory TakeFilm.open(Deck deck, DeckRequest request) {
    final folder = request.take!;
    final log = File("$folder/take.jsonl");
    if (!log.existsSync()) {
      throw const FormatException("Choose a take folder containing take.jsonl");
    }
    final (:take, :problems) = readTakeLog(log.readAsBytesSync());
    if (take == null || !take.isClosed || problems.any((p) => p.isDamage)) {
      throw const FormatException("The recording is incomplete or damaged");
    }
    if (take.manifest.talk != request.deck) {
      throw const FormatException("The recording belongs to another talk");
    }
    final edits = File("$folder/edits.json");
    final branch = edits.existsSync()
        ? TakeBranch.decode(edits.readAsStringSync(), take)
        : TakeBranch.of(take);
    if (request.takeRevision != null &&
        request.takeRevision != branch.revision) {
      throw const FormatException(
        "The edits changed. Reopen the take in Studio",
      );
    }
    final resolved = ResolvedTake(take, branch.edits);
    if (resolved.conflicts.isNotEmpty || resolved.length <= Duration.zero) {
      throw const FormatException("Resolve the take's edits before exporting");
    }
    final play = Playthrough(deck.slides, overrides: take.manifest.played);
    final recorded = deck
        .withStudio(
          take.manifest.studio.withLibrary(
            deck.studio?.library ?? SoundLibrary.none,
          ),
        )
        .copyWith(secrets: !request.reveal);
    return TakeFilm._(
      recorded,
      resolved,
      branch.revision,
      play,
      StudioTimeline.of(play, studio: recorded.studio!),
    );
  }

  /// The talk with recorded settings and the visibility chosen for this film.
  final Deck deck;

  /// The edits applied to the performance on the film clock.
  final ResolvedTake resolved;

  /// The revision every worker must render.
  final int revision;

  final Playthrough _play;
  final _video = VideoFrames();
  final Map<String, SoundKind> _kinds;
  final Map<String, PresentationPosition> _places;

  /// The first frame and exclusive end on the edited clock.
  ({int skip, int stop}) frames(DeckRequest request) {
    double frame(Duration time) =>
        time.inMicroseconds * request.fps / Duration.microsecondsPerSecond;
    final last = frame(resolved.length).ceil();
    final range = request.range;
    if (range == null) return (skip: 0, stop: last);
    if (range.start.isNegative ||
        range.start >= resolved.length ||
        range.end <= range.start) {
      throw const FormatException("Choose a range inside the edited take");
    }
    final skip = frame(range.start).round().clamp(0, last - 1);
    return (
      skip: skip,
      stop: range.end >= resolved.length
          ? last
          : frame(range.end).round().clamp(skip + 1, last),
    );
  }

  /// The stage shown at [at] in the current deck.
  PresentationPosition positionAt(Duration at) =>
      _places[resolved.segmentAt(at)!.visit.key]!;

  /// What is said in each part that plays, at the moments of the edited
  /// clock at which the performance reached it.
  List<CaptionedStretch> get spoken => [
    for (final part in resolved.segments)
      (start: part.start, end: part.end, notes: _notesOf(part)),
  ];

  List<ScriptNote> _notesOf(TakeSegment part) {
    final position = _places[part.visit.key]!;
    return [
      for (final note in _play.steps(position.slide)[position.stage].notes)
        if (resolved.take.momentOf(part.visit, note.at) case final at?)
          note.movedTo(part.outputAt(at) - part.start),
    ];
  }

  /// The same audience view Studio shows at [at].
  Widget pictureAt(Duration at) {
    final shown = resolved.shownAt(at)!;
    final position = _places[shown.visit.key]!;
    return TakeVideoFrames(
      at: at,
      includeSecrets: !deck.secrets,
      frame: _video.frame,
      child: TakeSlide(
        deck: deck,
        slide: position.slide,
        stage: position.stage,
        time: shown.within.onFrame,
        playthrough: _play,
        resolved: resolved,
        at: at,
      ),
    );
  }

  /// Looks up the pinned media and verifies each source once before filming.
  AudioFolders audioFolders(
    DeckRequest request,
    List<ClipMix> mix,
    AudioFolders original,
  ) {
    final media = Directory("${request.take}/media");
    final folders = resolved.hasRecordedSound || media.existsSync()
        ? AudioFolders(
            talk: "${media.path}/talk",
            library: "${media.path}/library",
          )
        : original;
    final checked = <String>{};
    for (final item in mix) {
      final source = File(folders.sourceOf(item.placed));
      if (!checked.add(source.path)) continue;
      if (!source.existsSync() || source.sha256Hex != item.placed.sound.hash) {
        throw const FormatException(
          "A sound in this take is missing or changed",
        );
      }
    }
    return folders;
  }

  /// The recorded mix for this excerpt. Older takes pin clips and cues only.
  List<ClipMix> mix(DeckRequest request, Duration from, Duration stop) {
    if (request.audio.isEmpty) return const [];
    final until = stop < resolved.length ? stop : resolved.length;
    bool included(ClipMix mix) =>
        request.audio.contains(switch (mix.placed.clip.track) {
          ClipTrack.voice || ClipTrack.narration => "voice",
          ClipTrack.sound || ClipTrack.pick => "sounds",
          ClipTrack.music => "music",
        });
    if (!resolved.hasRecordedSound) {
      return resolved
          .placeSound(kinds: _kinds, library: deck.studio!.library)
          .mixFrom(from, until: until)
          .where(included)
          .toList();
    }
    return [
      for (final mix in resolved.recordedMix(
        includeSecrets: request.reveal,
        parts: {
          for (final audio in request.audio)
            if (audio == "sounds") "effects" else audio,
        },
      ))
        if (mix.delay < until && mix.delay + mix.plays > from)
          _excerpt(mix, from, until),
    ];
  }

  ClipMix _excerpt(ClipMix mix, Duration from, Duration until) {
    final start = mix.delay < from ? from : mix.delay;
    final part = start == mix.delay ? mix : mix.resumeAfter(start - mix.delay);
    final room = until - start;
    if (from == Duration.zero && part.plays <= room) return part;
    return ClipMix.levelled(
      part.placed,
      delay: start - from,
      seek: part.seek,
      plays: part.plays < room ? part.plays : room,
      startsAt: part.startsAt,
      fades: part.fades,
    );
  }
}
