import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/run_tool.dart";
import "package:presentor_cli/src/studio/studio_change.dart";
import "package:presentor_cli/src/studio/studio_clips.dart";
import "package:presentor_cli/src/studio/studio_files.dart";
import "package:presentor_cli/src/studio/studio_folder.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";

/// The commands of a talk's clips, and of the picks of its sounds.
extension StudioClipCommands on StudioFolder {
  String _describe(StudioClip clip) => switch (clip.sound) {
    AutoSound() =>
      "${clip.track.name} clip ${clip.id} on ${clip.key}: the library's "
          "pick, ${clip.offset.inMilliseconds}ms after its key, "
          "${clip.show(ClipField.gain)}${_fades(clip)}${clip.muted ? ", muted" : ""}",
    PinnedSound(:final hash) =>
      "${clip.track.name} clip ${clip.id} on ${clip.key}: the library's "
          "sound $hash, ${clip.offset.inMilliseconds}ms after its key, "
          "${clip.show(ClipField.gain)}${_fades(clip)}${clip.muted ? ", muted" : ""}",
    TalkSound(:final sound) =>
      "${clip.track.name} clip ${clip.id} on ${clip.key}: ${sound.name} "
          "from ${clip.fromIn(sound).inMilliseconds}ms to "
          "${clip.toIn(sound).inMilliseconds}ms, "
          "${clip.offset.inMilliseconds}ms after its key, "
          "${clip.show(ClipField.gain)}${_fades(clip)}${clip.muted ? ", muted" : ""}",
  };

  String _fades(StudioClip clip) => [
    if (clip.fadeIn > Duration.zero)
      ", fades in over ${clip.fadeIn.inMilliseconds}ms",
    if (clip.fadeOut > Duration.zero)
      ", fades out over ${clip.fadeOut.inMilliseconds}ms",
    for (final field in [
      ClipField.fit,
      ClipField.length,
      ClipField.loop,
      ClipField.until,
      ClipField.handover,
    ])
      if (clip.values[field] != field.fallback)
        ", ${field.word} ${clip.show(field)}",
  ].join();

  /// Copies the audio [words] name into the talk and places it on a key.
  Future<void> clipAdd(String id, List<String> words) async {
    final talk = this.talk(id);
    final addition = parseClipAdd(words);
    final source = File(addition.file);
    if (!source.existsSync()) {
      throw FormatException("No audio file at ${addition.file}");
    }
    talk.upgradeStudio();
    final keys = await this.keys(id);
    final measured = source.measured(
      name: p.basenameWithoutExtension(source.path),
    );
    final hash = measured.hash;
    late StudioClip clip;
    StudioClip? replaced;
    update(
      talk,
      folder: talk.package.path,
      (held) {
        final clips = {for (final clip in held.layer.clips) clip.id: clip};
        final sound = held.sounds[hash] ?? measured;
        final clipId = addition.track.onePerKey
            ? addition.id
            : addition.id ??
                  clipIdFor(
                    p.basenameWithoutExtension(source.path),
                    clips.keys,
                  );
        if (!addition.track.onePerKey && clips.containsKey(clipId)) {
          throw FormatException(
            'The talk has a clip "$clipId" already; give this one its own id=',
          );
        }
        clip = clipOf(addition, sound: sound, id: clipId)
          ..checkAttachment(clips);
        checkClipKey(keys, clip);
        replaced = clips[clip.id];
        return StudioChange(
          [RowEdit.clip(clip.id, clip)],
          audio: {sound.hash: source.path},
        );
      },
      said: (applied) => [
        if (applied.wroteClip(clip.id))
          "${replaced == null ? "Added" : "Replaced"} the ${_describe(clip)}"
              "${switch (replaced?.sound) {
                TalkSound(:final sound) => " (it played ${sound.name})",
                _ => "",
              }}, "
              "audio ${measured.file}.",
      ],
    );
  }

  /// Pins the pick of the sound a beat hits at [key] to the library's sound
  /// [named], one of its kind's group before any other, or unpins it where
  /// [named] is null
  /// ([StudioLayerPins.pinning]). The pin names the library's sound; no
  /// audio is copied into the talk.
  Future<void> pin(String id, String key, String? named) async {
    final talk = this.talk(id);
    final library = this.library;
    final out = await timeline([id]);
    final kind = _kindOf(out.json, key);
    if (kind == null) {
      throw FormatException(
        "No sound of a beat plays at $key; presentor studio show $id "
        "lists the beats with the sounds they hit",
      );
    }
    final group = library.groupOf(kind);
    List<StudioSound> called(Iterable<StudioSound> sounds) => [
      for (final sound in sounds)
        if (sound.name == named || sound.hash == named) sound,
    ];
    final found = switch (called(group)) {
      [] => called(library.sounds.values),
      final grouped => [grouped.first],
    };
    if (named != null && found.length != 1) {
      throw FormatException(
        found.isEmpty
            ? "The library has no sound $named; the $kind group has "
                  "${group.isEmpty ? "none" : group.map((sound) => sound.name).join(", ")}"
            : '${found.length} sounds are called "$named"; name one by its '
                  "hash: ${found.map((sound) => sound.hash).join(", ")}",
      );
    }
    final sound = named == null ? null : found.single;
    talk.upgradeStudio();
    update(
      talk,
      folder: talk.package.path,
      (held) {
        final change = held.layer.withLibrary(library).pinning(key, sound);
        final row = held.layer.clips.pickRowOf(key);
        if (!change.isEmpty || row?.id != key) return change;
        return StudioChange([
          RowEdit.clipFields(row!, {ClipField.sound}),
        ]);
      },
      said: (applied) => [
        if (applied.count == 0)
          "$key plays ${sound == null ? "the library's pick" : sound.name} "
              "already; nothing changed."
        else if (sound == null)
          "$key plays the library's pick of $kind again."
        else
          "Pinned $key to ${sound.name} of the library, for its $kind.",
      ],
    );
  }

  /// The name of the sound kind a beat hits at [key] in the timeline
  /// [json] ([StudioTimeline.kinds], by the key of its cue): at the cue of
  /// [key] itself, or for a key without its rounds at a round's; or null.
  static String? _kindOf(Map<String, Object?> json, String key) {
    final kinds = (json["kinds"] as Map? ?? const {}).cast<String, Map>();
    final cue = kinds.containsKey(key)
        ? key
        : kinds.keys.where((cue) => ScriptKey.covers(key, cue)).firstOrNull;
    return cue == null ? null : kinds[cue]!["name"] as String?;
  }

  /// Changes the fields [words] name of the talk's clips, all or none.
  Future<void> clipSet(String id, List<String> words) async {
    final talk = this.talk(id);
    final changes = parseClipSet(words);
    talk.upgradeStudio();
    final open = talk.readStudio((store) => store.conflicts);
    bool isVersion(String clipId, ClipField field, String text) => open.any(
      (conflict) =>
          conflict.table == StudioTable.clips.name &&
          conflict.key.first == clipId &&
          conflict.column == field.columnName &&
          conflict.versions.contains(text),
    );
    final moved = {
      for (final (clipId, values) in changes)
        for (final field in [ClipField.key, ClipField.track, ClipField.until])
          if (values[field] case final text?
              when !isVersion(clipId, field, text))
            clipId,
    };
    final unmoved = {
      for (final (clipId, _) in changes)
        if (!moved.contains(clipId)) clipId,
    };
    final keys = moved.isEmpty ? null : await this.keys(id);
    final library = this.library;
    final changed = <String, StudioClip>{};
    final fields = <String, Set<ClipField>>{};
    update(
      talk,
      (held) {
        changed.clear();
        fields.clear();
        final clips = {for (final clip in held.layer.clips) clip.id: clip};
        final removing = <String>{};
        final renamed = <String, String>{};
        final taken = {...clips.keys};
        for (final (clipId, values) in changes) {
          final before = changed[clipId] ?? clips[clipId];
          if (before == null) {
            throw FormatException(
              'The talk has no clip "$clipId"; its clips are '
              "${clips.isEmpty ? "none" : clips.keys.join(", ")}",
            );
          }
          var clip = before;
          for (final MapEntry(key: field, value: text) in values.entries) {
            clip = clip.withText(field, text, sounds: held.sounds);
          }
          if (clip.id != before.id) {
            removing.add(before.id);
            changed.remove(before.id);
            taken.remove(before.id);
            if (clip.track.onePerKey && taken.contains(clip.id)) {
              throw FormatException(
                "${clip.key} has a voice already, which this would replace; "
                "move or remove it first, such as with "
                "${shellCommand(["presentor", "studio", "clip", "rm", id, clip.id])}",
              );
            }
            if (!clip.track.onePerKey) {
              clip = clip.copyWith(id: clipIdFor(clip.id, taken));
            }
            taken.add(clip.id);
            renamed[before.id] = clip.id;
          }
          changed[clip.id] = clip;
          fields[clip.id] = {...?fields[before.id], ...values.keys};
        }
        final result = {...clips}
          ..removeWhere((id, _) => removing.contains(id))
          ..addAll(changed);
        for (final child in result.values.toList()) {
          if (fields[child.id]?.contains(ClipField.key) ?? false) continue;
          final id = renamed[child.parentId];
          if (id == null) continue;
          final moved = child.copyWith(key: StudioClip.attachedTo(id));
          result[child.id] = moved;
          changed[child.id] = moved;
          (fields[child.id] ??= {}).add(ClipField.key);
        }
        for (final clip in changed.values) {
          clip.checkAttachment(result);
          if (keys != null && !unmoved.contains(clip.id)) {
            checkClipKey(keys, clip);
          }
          held.layer.withLibrary(library).checkPickCut(clip);
        }
        return StudioChange([
          for (final id in removing) RowEdit.clip(id, null),
          for (final clip in changed.values)
            if (clips.containsKey(clip.id) && !removing.contains(clip.id))
              RowEdit.clipFields(clip, fields[clip.id]!)
            else
              RowEdit.clip(clip.id, clip),
        ]);
      },
      said: (applied) {
        final wrote = [
          for (final clip in changed.values)
            if (applied.wroteClip(clip.id)) clip,
        ];
        return [
          for (final clip in wrote)
            "Set ${[for (final field in fields[clip.id]!) "${field.word}=${clip.show(field)}"].join(" ")} "
                "of the ${_describe(clip)}.",
          "Wrote ${wrote.length} clips to ${p.relative(talk.studioFile)}.",
        ];
      },
    );
  }

  /// Writes the whole clip [clipId] in place of the one there.
  void clipPut(String id, String clipId, List<String> words) {
    final talk = this.talk(id)..upgradeStudio();
    final library = this.library;
    late StudioClip clip;
    update(
      talk,
      (held) {
        clip = parseClipPut(clipId, words, held.sounds, clips: held.layer.clips)
          ..checkAttachment({for (final row in held.layer.clips) row.id: row});
        held.layer.withLibrary(library).checkPickCut(clip);
        return StudioChange([RowEdit.clip(clip.id, clip)]);
      },
      said: (applied) => [
        if (applied.wroteClip(clip.id)) "Wrote the ${_describe(clip)}.",
      ],
    );
  }

  /// Removes the clips [ids] and the conflicts a merge left on them.
  void clipRm(String id, List<String> ids) {
    final talk = this.talk(id);
    final (clips, conflicted, broken) = talk.readStudio(
      (store) => (
        {for (final clip in store.clips) clip.id},
        {
          for (final conflict in store.conflicts)
            if (conflict.table == StudioTable.clips.name)
              "${conflict.key.first}",
        },
        {
          for (final row in store.broken)
            if (row.table == StudioTable.clips.name) "${row.key.first}",
        },
      ),
    );
    final unknown = [
      for (final clipId in ids)
        if (!clips.contains(clipId) &&
            !conflicted.contains(clipId) &&
            !broken.contains(clipId))
          clipId,
    ];
    if (unknown.isNotEmpty) {
      throw FormatException(
        "The talk has no clip ${unknown.join(", ")}; its clips are "
        "${clips.isEmpty ? "none" : clips.join(", ")}",
      );
    }
    final store = writable(talk);
    try {
      store
          .update(
            (held) => StudioChange.removeClips(
              held.layer.clips,
              ids.toSet(),
            ).settlingIn(held.rows),
          )
          .saySettled();
    } finally {
      store.close();
    }
    for (final clipId in ids) {
      stdout.writeln(switch (clipId) {
        _ when clips.contains(clipId) => "Removed the clip $clipId.",
        _ when broken.contains(clipId) =>
          "Removed the clip $clipId, which did not read.",
        _ => "The clip $clipId was gone already; cleared the conflicts on it.",
      });
    }
  }
}
