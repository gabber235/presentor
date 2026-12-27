import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/media_index.dart";
import "package:presentor_launcher/src/studio/media_store_none.dart"
    if (dart.library.io) "package:presentor_launcher/src/studio/media_store_io.dart"
    as store;
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_freesound.dart";
import "package:presentor_launcher/src/studio/studio_time.dart";

/// How Studio names a track.
extension TrackName on ClipTrack {
  /// The track's name in lists of sounds.
  String get label => switch (this) {
    ClipTrack.narration => "Narration",
    ClipTrack.voice => "Voice",
    ClipTrack.sound => "Sounds",
    ClipTrack.pick => "Picks",
    ClipTrack.music => "Music",
  };
}

/// Sounds in the order lists show them.
extension SoundOrder on Iterable<StudioSound> {
  /// These sounds by name.
  List<StudioSound> get byName => [...this]
    ..sort((a, b) {
      final names = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      return names != 0 ? names : a.hash.compareTo(b.hash);
    });
}

/// The search over the sounds of a studio, the same wherever Studio lists
/// sounds: the talk's and the library's, by their names, tags, collections,
/// groups, tracks and how they sound.
///
/// It tells its listeners when it learns more of a sound.
class SoundSearch extends ChangeNotifier {
  /// The search of [studio].
  SoundSearch(this.studio);

  /// The studio whose sounds it finds.
  final StudioController studio;

  final _labels = <String, MediaLabels>{};
  final _profiles = <String, MediaProfile>{};
  final _unread = <String>{};
  final _unheard = <String>{};
  bool _disposed = false;

  String get _root => studio.session.file.folders.library;

  /// Every sound of the talk and the library, by hash.
  Map<String, StudioSound> get sounds => {
    ...studio.layer.library.sounds,
    for (final sound in studio.assets) sound.hash: sound,
  };

  /// What the presenter said of each sound, as far as it was read.
  Map<String, MediaLabels> get labels => _labels;

  /// How each sound sounds, as far as it was measured.
  Map<String, MediaProfile> get profiles => _profiles;

  /// Whether what the presenter said of the sound of [hash] does not read.
  bool isUnread(String hash) => _unread.contains(hash);

  /// Whether the sound of [hash] could not be measured.
  bool isUnheard(String hash) => _unheard.contains(hash);

  /// Reads what the presenter said of every sound, again for one that was
  /// read before, as another Studio may have changed it.
  Future<void> readLabels() async {
    for (final hash in sounds.keys) {
      await readLabelsOf(hash);
      if (_disposed) return;
    }
    notifyListeners();
  }

  /// Reads what the presenter said of the sound of [hash].
  Future<void> readLabelsOf(String hash) async {
    try {
      _labels[hash] = await store.readLabels(_root, hash);
      _unread.remove(hash);
    } on Object {
      _unread.add(hash);
    }
  }

  /// Changes what is said of the sound of [hash], over what the disk holds
  /// of it now.
  Future<void> label(
    String hash,
    MediaLabels Function(MediaLabels kept) change,
  ) async {
    _labels[hash] = await store.changeLabels(_root, hash, change);
    _unread.remove(hash);
    if (!_disposed) notifyListeners();
  }

  /// Measures how [sound] sounds, unless it is too long for that.
  Future<void> measure(StudioSound sound) async {
    if (sound.length > 60.seconds) return;
    final folders = studio.session.file.folders;
    final folder = studio.assets.contains(sound) ? folders.talk : _root;
    try {
      _profiles[sound.hash] = await store.indexAudio(
        _root,
        sound.hash,
        "$folder/${sound.file}",
      );
      _unheard.remove(sound.hash);
    } on Object {
      _unheard.add(sound.hash);
    }
  }

  /// The tags of the sound of [hash]: those the presenter gave it, or else
  /// those its name suggests.
  Set<String> tagsOf(String hash) => tagsIn(hash, _labels[hash]);

  /// The tags of the sound of [hash] where [labels] is what is said of it.
  Set<String> tagsIn(String hash, MediaLabels? labels) =>
      labels?.tags ?? mediaWords(sounds[hash]?.name ?? "");

  /// The groups of the library the sound of [hash] is in.
  Set<String> groupsOf(String hash) => {
    for (final MapEntry(:key, :value) in studio.layer.library.groups.entries)
      if (value.any((sound) => sound.hash == hash)) key,
  };

  /// The tracks that play the sound of [hash].
  Set<ClipTrack> tracksOf(String hash) => {
    for (final placed in studio.timeline.clips)
      if (placed.sound.hash == hash) placed.clip.track,
  };

  /// Those of [among] that every word of [typed] fits, or all of them when
  /// nothing is typed.
  List<StudioSound> find(String typed, Iterable<StudioSound> among) {
    final words = typed.trim().toLowerCase().split(RegExp(r"\s+"));
    if (words.first.isEmpty) return [...among];
    return [
      for (final sound in among)
        if (_textOf(sound) case final text when words.every(text.contains))
          sound,
    ];
  }

  String _textOf(StudioSound sound) => [
    sound.name,
    audioTitle(sound.name),
    ...tagsOf(sound.hash),
    ...?_labels[sound.hash]?.collections,
    ...?_profiles[sound.hash]?.descriptors,
    ...groupsOf(sound.hash),
    for (final track in tracksOf(sound.hash)) track.label,
  ].join(" ").toLowerCase();

  /// The sound of the library that [hit] became, or null while it is not
  /// saved.
  StudioSound? savedFrom(FreesoundHit hit) => studio.layer.library.sounds.values
      .where((sound) => sound.source == hit.source)
      .firstOrNull;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
