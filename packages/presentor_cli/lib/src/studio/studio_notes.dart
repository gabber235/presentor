import "package:presentor_cli/src/studio/studio_git.dart";
import "package:presentor_timing/presentor_timing.dart";

/// The values [words] give a note, as `<field>=<value>`, by column as the
/// studio file stores them.
///
/// Throws a [FormatException] saying what is wrong.
Map<String, Object?> parseNoteFields(List<String> words) {
  final row = <String, Object?>{};
  for (final word in words) {
    final at = word.indexOf("=");
    final field = at <= 0
        ? null
        : StudioTable.notes.named(word.substring(0, at));
    if (field == null || field.isKey) {
      throw FormatException(
        '"$word" is no value of a note; it takes '
        "${[for (final field in NoteField.values)
          if (!field.isKey) "${field.word}="].join(", ")}",
      );
    }
    final value = StudioTable.notes.parse(field, word.substring(at + 1));
    row[field.columnName] = value == null ? null : field.kind.store(value);
  }
  if (row.isEmpty) throw const FormatException("Name what to set of the note");
  return row;
}

/// The words of `presentor studio note offer` after the note: the sounds,
/// the best first, and what `reply=` says.
///
/// Throws a [FormatException] without a sound.
({List<String> sounds, String? reply}) parseNoteOffer(List<String> words) {
  const reply = "reply=";
  final sounds = [
    for (final word in words)
      if (!word.startsWith(reply)) word,
  ];
  if (sounds.isEmpty) {
    throw const FormatException(
      "Name at least one sound of the library, the best first",
    );
  }
  return (
    sounds: sounds,
    reply: words
        .where((word) => word.startsWith(reply))
        .lastOrNull
        ?.substring(reply.length),
  );
}

/// The sound of this library [text] names by hash or name.
extension NamedLibrarySound on SoundLibrary {
  /// The one sound called [text], or of the hash [text].
  ///
  /// Throws a [FormatException] when there is none, or more than one.
  StudioSound named(String text) {
    if (sounds[text] case final sound?) return sound;
    final called = [
      for (final sound in sounds.values)
        if (sound.name == text) sound,
    ];
    if (called case [final only]) return only;
    throw FormatException(
      called.isEmpty
          ? "The library has no sound $text; add it with presentor sounds add"
          : '${called.length} sounds are called "$text"; name one by its '
                "hash: ${called.map((sound) => sound.hash).join(", ")}",
    );
  }
}

/// The notes of a talk where its video plays them, read from the JSON of its
/// timeline: what `presentor studio notes` prints.
class StudioNotes {
  /// The notes of [rows] in the talk [talk], placed in the timeline [json],
  /// with their offered sounds named from [library].
  StudioNotes(
    this.talk,
    StudioRows rows,
    Map<String, Object?> json,
    SoundLibrary library,
  ) {
    _read(json);
    notes = [for (final note in rows.notes) _placed(note, rows, library)]
      ..sort((a, b) => a.start.compareTo(b.start));
  }

  /// The id of the talk.
  final String talk;

  /// The notes, in the order the talk plays them.
  late final List<PlacedNote> notes;

  final _starts = <String, Duration>{};
  final _kinds = <String, String>{};
  final _clips = <Map<String, Object?>>[];
  final _beats = <({String key, Duration start, Duration end})>[];
  final _stages = <({int slide, int stage, String? key, Duration start})>[];

  static Duration _ms(Object? value) => (value as int? ?? 0).ms;

  static List<Map<String, Object?>> _list(Object? list) => [
    for (final item in list as List? ?? const [])
      (item as Map).cast<String, Object?>(),
  ];

  void _read(Map<String, Object?> json) {
    for (final MapEntry(:key, :value)
        in (json["kinds"] as Map? ?? const {}).entries) {
      _kinds["$key"] = "${(value as Map)["name"]}";
    }
    _clips.addAll(_list(json["fixedClips"]));
    for (final slide in _list(json["slides"])) {
      for (final (index, stage) in _list(slide["stages"]).indexed) {
        final start = _ms(stage["startMs"]);
        final key = stage["key"] as String?;
        _stages.add((
          slide: slide["slide"]! as int,
          stage: stage["stage"] as int? ?? index + 1,
          key: key,
          start: start,
        ));
        if (key != null) _starts[key] = start;
        _clips.addAll(_list(stage["clips"]));
        for (final beat in _list(stage["beats"])) {
          final start = _ms(beat["startMs"]);
          final end = start + _ms(beat["lengthMs"]);
          final key = beat["key"]! as String;
          _starts[key] = start;
          _starts[ScriptKey.end(key)] = end;
          _beats.add((key: key, start: start, end: end));
          _clips.addAll(_list(beat["clips"]));
          for (final mark in _list(beat["marks"])) {
            _starts[mark["key"]! as String] = _ms(mark["atMs"]);
          }
        }
      }
    }
  }

  PlacedNote _placed(StudioNote note, StudioRows rows, SoundLibrary library) {
    final about = [
      for (final clip in _clips)
        if (note.isOn(
          clip: "${clip["id"]}",
          key: "${clip["key"]}",
          pick: clip["track"] == ClipTrack.pick.name,
        ))
          clip,
    ];
    final clip =
        about.where((clip) => clip["key"] == note.key).firstOrNull ??
        about.firstOrNull;
    final start = clip == null || note.length != null
        ? note.startIn(_starts)
        : _ms(clip["startMs"]);
    final end = start + (note.length ?? Duration.zero);
    final stage = _stages.where((stage) => stage.start <= start).lastOrNull;
    return PlacedNote._(
      note: note,
      talk: talk,
      start: start,
      slide: stage?.slide,
      stage: stage?.stage,
      stageKey: stage?.key,
      into: start - (stage?.start ?? Duration.zero),
      beats: [
        for (final beat in _beats)
          if (beat.start <= end && beat.end >= start) beat.key,
      ],
      clip: clip,
      kind: switch (note.clip) {
        final key? =>
          _kinds.entries
              .where((kind) => ScriptKey.covers(key, kind.key))
              .firstOrNull
              ?.value,
        null => null,
      },
      offered: [for (final hash in note.sounds) ?library.sounds[hash]],
      around: [
        for (final clip in _clips)
          if (_ms(clip["startMs"]) <= end &&
              _ms(clip["startMs"]) + _ms(clip["playsMs"]) >= start)
            "${clip["name"]} (${clip["track"]})",
      ],
    );
  }

  /// The notes as JSON, with their times in milliseconds.
  Map<String, Object?> toJson() => {
    "notes": [for (final note in notes) note.toJson()],
  };

  @override
  String toString() {
    if (notes.isEmpty) {
      return "$talk has no notes. The presenter leaves one with M in the "
          "studio.\n";
    }
    final open = notes
        .where((note) => note.note.state == NoteState.open)
        .length;
    return "${["$open open, ${notes.length - open} to check by the presenter", for (final note in notes) note.toString()].join("\n\n")}\n";
  }
}

/// A [note] where the video of its talk plays it.
class PlacedNote {
  PlacedNote._({
    required this.note,
    required this.talk,
    required this.start,
    required this.slide,
    required this.stage,
    required this.stageKey,
    required this.into,
    required this.beats,
    required this.clip,
    required this.kind,
    required this.offered,
    required this.around,
  });

  /// The note.
  final StudioNote note;

  /// The id of its talk.
  final String talk;

  /// When it is on the clock of the talk.
  final Duration start;

  /// The number of its slide, from 1.
  final int? slide;

  /// The number of its stage in the slide, from 1.
  final int? stage;

  /// The key of its stage.
  final String? stageKey;

  /// How long after its stage starts it is.
  final Duration into;

  /// The beats that play during it.
  final List<String> beats;

  /// The clip it is about as the timeline gives it, or null for one that
  /// does not play or a moment without one.
  final Map<String, Object?>? clip;

  /// The sound kind of the pick it is about, or null.
  final String? kind;

  /// The sounds offered for it.
  final List<StudioSound> offered;

  /// The names of everything heard during it.
  final List<String> around;

  /// The command that draws what is on screen there.
  String? get look => switch ((slide, stage)) {
    (final slide?, final stage?) => shellCommand([
      ...["presentor", "deck", "shoot", talk, "--slide", "$slide"],
      ...["--stage", "$stage", "--at", _seconds(into)],
    ]),
    _ => null,
  };

  static String _seconds(Duration time) => "${time.inMilliseconds / 1000}s";

  static String _clock(Duration time) =>
      "${"${time.inMinutes}".padLeft(2, "0")}:"
      "${(time.inMilliseconds % 60000 / 1000).toStringAsFixed(3).padLeft(6, "0")}";

  /// The note as JSON, with its times in milliseconds.
  Map<String, Object?> toJson() => {
    "id": note.id,
    "state": note.state.name,
    "text": note.text,
    "startMs": start.inMilliseconds,
    "lengthMs": note.length?.inMilliseconds,
    "slide": slide,
    "stage": stage,
    "stageKey": stageKey,
    "intoStageMs": into.inMilliseconds,
    "key": note.key,
    "offsetMs": note.offset.inMilliseconds,
    "beats": beats,
    "clip": note.clip,
    "kind": kind,
    "plays": clip == null
        ? null
        : {
            for (final name in ["name", "sound", "track", "startMs", "playsMs"])
              name: clip![name],
          },
    "heard": around,
    "reply": note.reply,
    "offered": [
      for (final sound in offered) {"name": sound.name, "sound": sound.hash},
    ],
    "look": look,
  };

  @override
  String toString() {
    final length = note.length;
    final what = switch ((note.clip, clip)) {
      (null, _) => "a moment without a sound of its own",
      (final id?, null) => "the clip $id, which plays nothing now",
      (final id?, final clip?) =>
        "${clip["name"]}, a ${kind ?? clip["track"]} of "
            "${_seconds((clip["playsMs"] as int? ?? 0).ms)}, clip $id",
    };
    return [
      "${note.id}  ${note.state == NoteState.open ? "open" : "to check"}  "
          "${_clock(start)}"
          "${length == null ? "" : " to ${_clock(start + length)}"}"
          "${slide == null ? "" : "  slide $slide stage $stage  $stageKey"}",
      "   says: ${note.text ?? (note.clip == null ? "a sound is missing here" : "replace this sound")}",
      "   about: $what",
      if (beats.isNotEmpty) "   beats: ${beats.join(", ")}",
      if (around.isNotEmpty) "   heard: ${around.join(", ")}",
      if (note.reply case final reply?) "   answered: $reply",
      if (offered.isNotEmpty)
        "   offered: ${offered.map((sound) => sound.name).join(", ")}",
      if (look case final look?) "   look: $look",
    ].join("\n");
  }
}
