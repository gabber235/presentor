import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_timing/presentor_timing.dart";

/// The sounds talks name outside their studio file: those their code plays,
/// such as the music of a lane or the effect of a script, and those their
/// pubspec lists ([Talk.listedSounds]).
class NamedSounds {
  const NamedSounds._(this._names);

  /// Those of [talks], whose code plays what [report] says, the report of
  /// `presentor deck timeline`: of one talk, or of every talk when it ran
  /// without one.
  ///
  /// Throws a [TalksFolderException] when a talk of it does not say, such as one
  /// played by an older Presentor, since a prune would then remove a sound
  /// the talk plays.
  factory NamedSounds.of(
    Iterable<Talk> talks, {
    required Map<String, Object?> report,
  }) {
    final timelines = switch (report["talks"]) {
      final Map talks => {
        for (final MapEntry(:key, :value) in talks.entries)
          "$key": value as Map,
      },
      _ => {"the talk": report},
    };
    return NamedSounds._({
      for (final talk in talks) ...talk.listedSounds,
      for (final MapEntry(key: talk, value: timeline) in timelines.entries)
        ...switch (timeline["namedSounds"]) {
          final List names => names.cast<String>(),
          _ => throw TalksFolderException(
            "$talk does not say which sounds its code plays; run flutter pub "
            "get, so it uses this Presentor",
          ),
        },
    });
  }

  /// Those of talks that name none.
  static const none = NamedSounds._({});

  final Set<String> _names;

  /// Whether a talk names [sound], by its name or hash.
  bool has(StudioSound sound) =>
      _names.contains(sound.name) || _names.contains(sound.hash);

  /// Of [pruning], which removes sounds of [sounds] no clip or note plays,
  /// what no talk names either.
  StudioChange leaveOut(
    StudioChange pruning, {
    required Map<String, StudioSound> sounds,
  }) => StudioChange([
    for (final edit in pruning.edits)
      if (sounds[edit.key.first] case final sound
          when sound == null || !has(sound))
        edit,
  ]);
}

/// What is left of a prune that was worked out some time ago.
extension PlannedPrune on StudioChange {
  /// The sounds this prune removes that [now], what a prune would remove at
  /// this moment, removes as well: none that a clip or a note names since.
  StudioChange within(StudioChange now) => StudioChange([
    for (final edit in edits)
      if (now.edits.any((other) => other.key.first == edit.key.first)) edit,
  ]);
}

/// What a prune prints of the sounds in [pruning] before it removes them,
/// with the [command] that does.
String describePrune(
  StudioChange pruning, {
  required Map<String, StudioSound> sounds,
  required String command,
}) => [
  "No clip, note or code plays these sounds:",
  for (final edit in pruning.edits)
    switch (sounds[edit.key.first]) {
      final sound? => "  ${sound.name}: ${sound.file}",
      null => "  ${edit.key.first}, which does not read",
    },
  "Nothing is removed yet. List a sound only a live input starts under "
      "presentor: sounds: in the pubspec of its talk to keep it. Remove these "
      "and their audio with $command",
].join("\n");
