import "package:presentor/presentor.dart";

/// The three lanes shared by timeline monitoring and film export.
enum StudioAudioLane {
  /// Voice and narration clips (`voice`).
  voice("voice", "Voice", LiveSoundPart.voice),

  /// Sound effects and library picks (`sounds`).
  sounds("sounds", "Sounds", LiveSoundPart.effects),

  /// Background music clips (`music`).
  music("music", "Music", LiveSoundPart.music);

  const StudioAudioLane(this.cliValue, this.label, this.part);

  /// The lane name passed to `presentor deck film --audio`.
  final String cliValue;

  /// The label shown in the Studio export dialog.
  final String label;

  /// The part of a talk's live sound this lane is.
  final LiveSoundPart part;

  /// Both kinds of narration share Voice, and automatic picks share Sounds.
  static StudioAudioLane of(ClipTrack track) => switch (track) {
    ClipTrack.voice || ClipTrack.narration => voice,
    ClipTrack.pick || ClipTrack.sound => sounds,
    ClipTrack.music => music,
  };

  /// All available audio lanes.
  static const all = {voice, sounds, music};
}
