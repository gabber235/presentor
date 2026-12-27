import "package:meta/meta.dart";
import "package:presentor_timing/src/overrides.dart";
import "package:presentor_timing/src/sound_library.dart";
import "package:presentor_timing/src/studio_clip.dart";
import "package:presentor_timing/src/studio_setting.dart";
import "package:presentor_timing/src/studio_sound.dart";

/// Where a value a deck plays with comes from: its code, a setting of the
/// studio, or the voice clip that holds its stage.
enum StudioSource {
  /// The code, with the deck's own overrides.
  code,

  /// A setting of the studio file.
  studio,

  /// The voice clip of its stage, which holds the stage until it ends.
  voice,
}

/// What a talk's studio file gives a deck: its [settings], its [clips], the
/// holds the clips give ([voiceHolds]), and the [overrides] a deck plays
/// with, both together. Each value says where it comes from ([sourceOf]).
@immutable
class StudioLayer {
  /// The layer of [settings] and [clips], whose kinds play picks of
  /// [library]: a stage with a clip on a track that holds its stage
  /// ([ClipTrack.holdsStage]) and no hold set here holds until its clip
  /// ends ([StudioClip.end]), and never less than nothing. A hold set for
  /// the stage wins over its clip.
  StudioLayer(this.settings, this.clips, {this.library = SoundLibrary.none})
    : voiceHolds = _holds(settings, clips);

  /// The layer [toJson] wrote: what a build carries into an app or a web
  /// page, which have no studio file to read.
  ///
  /// Throws a [FormatException] for a row that is no sound or clip.
  factory StudioLayer.fromJson(Map<String, Object?> json) {
    List<Map<String, Object?>> rows(String name) => [
      for (final row in json[name] as List? ?? const [])
        (row as Map).cast<String, Object?>(),
    ];
    final sounds = {
      for (final row in rows("sounds"))
        if (StudioSound.ofRow(row) case final sound) sound.hash: sound,
    };
    return StudioLayer(
      Overrides.fromJson(
        (json["settings"] as Map? ?? const {}).cast<String, Object?>(),
      ),
      [for (final row in rows("clips")) StudioClip.ofRow(row, sounds)],
    );
  }

  /// The layer of a talk without a studio file.
  static final none = StudioLayer(Overrides.none, const []);

  /// The settings of the studio file.
  final Overrides settings;

  /// The clips of the studio file.
  final List<StudioClip> clips;

  /// The folder's sound library, whose groups the kinds a play hits pick
  /// their sounds from ([placeClips]). Not part of [toJson]: a build plays
  /// no sound.
  final SoundLibrary library;

  /// This layer with its kinds picking from [library].
  StudioLayer withLibrary(SoundLibrary library) =>
      StudioLayer(settings, clips, library: library);

  /// The holds the clips give the stages without a hold of their own.
  final Overrides voiceHolds;

  /// What a deck plays with over its own overrides: [settings] and
  /// [voiceHolds].
  late final Overrides overrides = settings.merge(voiceHolds);

  /// Whether the layer changes nothing a deck plays or a film mixes.
  bool get isEmpty => settings.isEmpty && clips.isEmpty;

  /// The talk's sounds its clips play, by hash: a pick's sound is the
  /// library's, so it is none of them.
  Map<String, StudioSound> get sounds => {
    for (final clip in clips)
      if (clip.sound case TalkSound(:final sound)) sound.hash: sound,
  };

  /// The layer as JSON: its settings ([Overrides.toJson]) and the rows of
  /// its sounds and clips, by column, as the studio file stores them.
  Map<String, Object?> toJson() => {
    "settings": settings.toJson(),
    "sounds": [for (final sound in sounds.values) sound.toRow()],
    "clips": [for (final clip in clips) clip.toRow()],
  };

  /// Where the value of [setting] for [key] comes from.
  StudioSource sourceOf(StudioSetting setting, String key) {
    if (settings.valueOf<Object>(setting, key) != null) {
      return StudioSource.studio;
    }
    if (voiceHolds.valueOf<Object>(setting, key) != null) {
      return StudioSource.voice;
    }
    return StudioSource.code;
  }

  static Overrides _holds(Overrides settings, List<StudioClip> clips) =>
      Overrides({
        for (final clip in clips)
          if (clip.sound case TalkSound(:final sound)
              when clip.track.holdsStage &&
                  settings.valueOf<Duration>(StudioSetting.hold, clip.key) ==
                      null)
            StudioSetting.hold.on(clip.key): clip.endIn(sound).isNegative
                ? Duration.zero
                : clip.endIn(sound),
      });

  @override
  bool operator ==(Object other) =>
      other is StudioLayer &&
      other.settings == settings &&
      other.library == library &&
      _sameClips(other.clips, clips);

  @override
  int get hashCode => Object.hash(settings, library, Object.hashAll(clips));

  static bool _sameClips(List<StudioClip> a, List<StudioClip> b) {
    if (a.length != b.length) return false;
    for (var index = 0; index < a.length; index++) {
      if (a[index] != b[index]) return false;
    }
    return true;
  }
}
