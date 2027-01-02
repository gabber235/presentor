import "package:presentor/presentor.dart";

/// The beds and script effects reached by an ordinary play of a deck.
/// Standalone builds and sound checks use the same traversal.
class LiveSounds {
  LiveSounds._(this.beds, this.effects, this._hits, this._recurring);

  /// Plays every step with the settings used to build [play], one after the
  /// other as next is pressed. Only a step that next does not reach is jumped
  /// to, which takes far longer.
  factory LiveSounds.of(
    Deck deck,
    Playthrough play, {
    required Overrides overrides,
  }) {
    final signals = Signals(overrides: overrides);
    final presentor = Presentor(
      signals: signals,
      slides: deck.slides,
      playthrough: play,
    );
    final beds = <SoundBed>{};
    final effects = {...deck.liveEffects};
    final recurring = <String, String>{};
    final hits = <({String name, Duration at, String where})>[];
    for (final extension in deck.extensions) {
      for (final MapEntry(key: track, value: location)
          in extension.recurringEffects(deck).entries) {
        if (!track.varies && track.level == null) {
          recurring.putIfAbsent(track.name, () => location);
        }
      }
    }
    var frame = 0;
    var where = "";
    PresentationPosition? before;
    presentor.listen((told) {
      if (told is! PresentationScriptEvent) return;
      final PresentationScriptEvent(:player, :event) = told;
      if (event is! ScriptCueReached || event.isReplay) return;
      final track = event.payload;
      if (track is! SoundTrack) return;
      effects.add(track);
      if (track.varies || track.levelIn(player.signals.read) == 0) return;
      hits.add((name: track.name, at: frame.frames, where: where));
    });
    void look() {
      for (final lane in SoundLane.all) {
        if (signals.read(lane) case final bed?) beds.add(bed);
      }
    }

    try {
      look();
      for (final (chapter, slide) in deck.slides.indexed) {
        where = slide.id;
        for (final (stage, step) in play.expectedSteps(chapter).indexed) {
          final here = PresentationPosition(chapter, stage);
          if (presentor.position.value == before) presentor.nextStage();
          if (before == null || presentor.position.value != here) {
            presentor
              ..jumpTo(here, time: Duration.zero)
              ..restartStage();
          }
          before = here;
          presentor.tick((frame++).frames);
          look();
          for (var left = step.endFrame - step.startFrame; left > 0; left--) {
            presentor.tick((frame++).frames);
            look();
          }
        }
      }
      return LiveSounds._(beds, effects, hits, recurring);
    } finally {
      presentor.dispose();
    }
  }

  /// All beds, including those gone before a stage finishes.
  final Set<SoundBed> beds;

  /// Script cues and the sounds supplied by extensions.
  final Set<SoundTrack> effects;

  final List<({String name, Duration at, String where})> _hits;
  final Map<String, String> _recurring;

  /// Repeated effects and the first place to check for each. The report
  /// distinguishes possible live inputs from actual scripted or studio hits.
  Map<String, String> repetitions(Iterable<PlacedClip> clips) {
    final hits = [
      ..._hits,
      for (final clip in clips)
        if (!clip.clip.muted &&
            clip.cents == 0 &&
            (clip.clip.track == ClipTrack.sound ||
                clip.clip.track == ClipTrack.pick))
          (name: clip.sound.name, at: clip.start, where: clip.key),
    ]..sort((a, b) => a.at.compareTo(b.at));
    final recent = <String, List<Duration>>{};
    final found = <String, String>{};
    for (final (:name, :at, :where) in hits) {
      final times = (recent[name] ??= [])..add(at);
      if (times.length > 6) times.removeAt(0);
      if (times.length >= 3 && at - times[times.length - 3] <= 4.seconds) {
        found.putIfAbsent(name, () => "3 times in 4s near $where");
      } else if (times.length == 6 && at - times.first <= 30.seconds) {
        found.putIfAbsent(name, () => "6 times in 30s near $where");
      }
    }
    for (final MapEntry(key: name, value: where) in _recurring.entries) {
      found.putIfAbsent(
        name,
        () => "can repeat on successive inputs at $where",
      );
    }
    return found;
  }
}
