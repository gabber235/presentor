import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/freesound_finder.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_freesound.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio/studio_sound_ideas.dart";

/// The search of Freesound in a studio: a result is heard at the level it
/// would play at once placed, with the slide when the studio tries sounds
/// ([StudioAuditioning.triesSounds]), and an added one goes to the sound library
/// of the folder.
class StudioFreesound extends FreesoundFinder {
  StudioFreesound._(
    super.freesound,
    this._ear, {
    required super.onAdd,
    super.player,
    super.ideas,
  }) {
    _ear.studio.addListener(_follow);
  }

  /// The search of [studio] over [transport], or null where there is none,
  /// as on the web, or where the studio reads no audio.
  static StudioFreesound? of(
    StudioController studio, {
    FreesoundTransport? transport = platformFreesound,
    SoundIdeas ideas = systemSoundIdeas,
  }) {
    final session = studio.session;
    final read = session.readAudio;
    if (transport == null || read == null) return null;
    final ear = _Ear(studio);
    return StudioFreesound._(
      Freesound(transport, read),
      ear,
      ideas: ideas,
      onAdd: (sound, path) =>
          session.file.addToLibrary(sound, path, group: Freesound.group),
      player: switch ((session.previewFile, session.previewStream)) {
        (final file?, final stream?) => (
          play: (path, from, length, sound) => ear.hear(
            sound,
            length,
            (gain, talk) => file(path, from, length, gain, talk),
          ),
          stream: (bytes, length, sound) => ear.hear(
            sound,
            length,
            (gain, talk) => stream(bytes, length, gain, talk),
          ),
          stop: ear.stop,
          peaks: session.filePeaks ?? (_, _) async => null,
        ),
        _ => null,
      },
    );
  }

  final _Ear _ear;

  void _follow() {
    if (_ear.silenced) playedOver();
  }

  @override
  void dispose() {
    _ear.studio.removeListener(_follow);
    super.dispose();
  }
}

/// How a studio plays the results of a search.
class _Ear {
  _Ear(this.studio);

  final StudioController studio;

  /// Whether a result is heard with the slide.
  bool _tried = false;

  /// Lets [start] play a result at the level [sound] would play at once
  /// placed, with the slide when the studio tries sounds and else alone.
  /// Gives how long the talk plays before and after it.
  Future<TalkAround> hear(
    StudioSound? sound,
    Duration length,
    Future<void> Function(double gain, StudioBackdrop? talk) start,
  ) async {
    if (studio.recording) {
      throw const FreesoundFailure("Stop recording to listen");
    }
    if (studio.playing) studio.togglePlay();
    studio.stopPreview();
    final gain = sound == null ? 0.0 : studio.previewLevel(sound);
    if (studio.triesSounds) {
      return studio.tryWith(length, (talk) {
        _tried = true;
        return start(gain, talk);
      });
    }
    await start(gain, null);
    return (lead: Duration.zero, tail: Duration.zero);
  }

  Future<void> stop() async {
    _tried = false;
    if (studio.trying) return studio.endTry();
    await studio.session.audio.stop();
  }

  /// Whether the studio plays something else over the result by now.
  bool get silenced {
    final ended = _tried && !studio.trying;
    if (ended) _tried = false;
    final plays = !_tried && !studio.trying && studio.playing;
    return ended || plays || studio.listening;
  }
}
