import "package:presentor/presentor.dart";
import "package:presentor_cli/presentor_cli.dart";

/// The audio a film asks for, as the parts of a talk's sound.
extension RequestedSound on DeckRequest {
  /// Whether the film asks for what is heard on [part].
  bool plays(LiveSoundPart part) => audio.contains(switch (part) {
    LiveSoundPart.effects => "sounds",
    LiveSoundPart.music => "music",
    LiveSoundPart.voice => "voice",
  });
}

/// Where the clips of a track are heard.
extension HeardOn on ClipTrack {
  /// The part of the sound a clip of this track belongs to.
  LiveSoundPart get heardOn => switch (this) {
    ClipTrack.voice || ClipTrack.narration => LiveSoundPart.voice,
    ClipTrack.sound || ClipTrack.pick => LiveSoundPart.effects,
    ClipTrack.music => LiveSoundPart.music,
  };
}
