part of "studio_controller.dart";

/// The edits of a clip on the timeline: where it plays, which part of its
/// sound, how fast and what it follows.
extension StudioClipEdits on StudioController {
  /// The shortest an automatic sound is trimmed to.
  static final _shortest = 20.ms;

  static Duration _inSource(PlacedClip p, Duration time) =>
      (time.inMicroseconds * p.speed).round().microseconds;

  /// The clip of [p] with its sound its own, also when the library picked it.
  StudioClip _held(PlacedClip p) => p.clip.sound is AutoSound
      ? p.clip.copyWith(sound: PinnedSound(p.sound.hash))
      : p.clip;

  static Duration _lasting(Duration source, double speed) {
    final length = StudioController._rounded(source * (1 / speed));
    return length < 1.ms ? 1.ms : length;
  }

  StudioChange _withFollowers(RowEdit edit) {
    final row = edit.row;
    if (edit.table != StudioTable.clips ||
        !edit.patch ||
        row == null ||
        row.containsKey(ClipField.track.columnName) ||
        !row.containsKey(ClipField.cutIn.columnName) ||
        !row.containsKey(ClipField.offset.columnName)) {
      return StudioChange([edit]);
    }
    final clips = _before.layer.clips;
    final original = clips
        .where((clip) => clip.id == edit.key.single)
        .firstOrNull;
    if (original == null) return StudioChange([edit]);
    final delta =
        (row[ClipField.offset.columnName]! as int).ms - original.offset;
    return StudioChange([
      edit,
      for (final child in clips)
        if (child.parentId == original.id)
          RowEdit.clipFields(child.copyWith(offset: child.offset - delta), {
            ClipField.offset,
          }),
    ]);
  }

  /// Only the offset changes, including when a pick needs its first row.
  RowEdit movedClip(StudioClip clip, Duration offset) => _fieldEdit(
    clip.copyWith(offset: StudioController._rounded(offset)),
    ClipField.offset,
  );

  /// The edits that move [clips] by [by] and keep the time between them. None
  /// goes before the start of the talk, and one that follows another of them
  /// moves along with that one.
  List<RowEdit> movedTogether(List<PlacedClip> clips, Duration by) {
    if (clips.isEmpty) return const [];
    final moved = {for (final p in clips) p.clip.id: p.clip};
    final rows = {for (final clip in _layer.clips) clip.id: clip};
    bool follows(StudioClip clip) {
      final passed = {clip.id};
      var parent = clip.parentId;
      while (parent != null && passed.add(parent)) {
        if (moved.containsKey(parent)) return true;
        parent = rows[parent]?.parentId;
      }
      return false;
    }

    final first = clips
        .map((p) => p.lands)
        .reduce((first, lands) => lands < first ? lands : first);
    final bounded = (first + by).isNegative ? -first : by;
    return [
      for (final clip in moved.values)
        if (!follows(clip)) movedClip(clip, clip.offset + bounded),
    ];
  }

  /// Mutes the selected clips, or lets them be heard again.
  void mutePlacements({required bool muted}) {
    look(null);
    final edits = [
      for (final clip in {for (final p in placements) p.clip.id: p.clip}.values)
        if (clip.muted != muted)
          _fieldEdit(clip.copyWith(muted: muted), ClipField.muted),
    ];
    if (edits.isEmpty) return;
    unawaited(_edit(StudioChange(edits)));
  }

  /// Only the fade at [edge], [ClipField.fadeIn] or [ClipField.fadeOut],
  /// changes, to [length] or what the other fade leaves of the clip.
  RowEdit fadeEdit(PlacedClip placed, ClipField edge, Duration length) {
    final other = edge == ClipField.fadeIn ? placed.fadeOut : placed.fadeIn;
    final room = placed.played - other;
    final fits = length.isNegative
        ? Duration.zero
        : length > room
        ? room
        : length;
    return _fieldEdit(
      placed.clip.withValues({edge: StudioController._rounded(fits)}),
      edge,
    );
  }

  RowEdit _fieldEdit(StudioClip clip, ClipField field) =>
      _fieldsEdit(clip, {field});

  RowEdit _fieldsEdit(StudioClip clip, Set<ClipField> fields) =>
      _before.holds(StudioTable.clips, [clip.id])
      ? RowEdit.clipFields(clip, fields)
      : RowEdit.clip(clip.id, clip);

  /// Destinations shared by the inspector and drag feedback for one selection.
  List<StudioTarget> targets(StudioClip clip) {
    if (_targetsFor != clip.id) {
      _targetsFor = clip.id;
      _targets = null;
    }
    return _targets ??= List.unmodifiable(_destinations(clip));
  }

  Iterable<StudioTarget> _destinations(StudioClip clip) sync* {
    yield const StudioTarget(StudioClip.fixed, Duration.zero, "Fixed time");
    for (final stage in timeline.stages) {
      if (stage.key.isNotEmpty) {
        yield StudioTarget(
          stage.key,
          stage.start,
          "Stage · ${studioName(stage.key)}",
          stage: true,
          end: stage.end,
        );
      }
      for (final beat in stage.beats) {
        final name = studioName(beat.key);
        yield StudioTarget(beat.key, beat.start, "Beat · $name", end: beat.end);
        for (final mark in beat.marks) {
          yield StudioTarget(
            mark.key,
            beat.start + mark.at,
            "$name · ${mark.key.split("@").last}",
          );
        }
        yield StudioTarget(ScriptKey.end(beat.key), beat.end, "$name · end");
      }
    }
    final rows = {for (final row in layer.clips) row.id: row}..remove(clip.id);
    for (final p in timeline.clips) {
      if (p.kind != null ||
          p.clip.id == clip.id ||
          p.clip.rootIn(rows) == null) {
        continue;
      }
      yield StudioTarget(
        StudioClip.attachedTo(p.clip.id),
        p.start,
        "${p.sound.name} · ${studioTime(p.start)}",
        end: p.end,
        audio: p.clip.track,
        occurrence: p.key,
      );
    }
  }

  /// Changes the timing reference, preserving the audible position.
  void attach(StudioTarget target) {
    look(null);
    final p = placement;
    if (p == null || p.clip.track.onePerKey) return;
    _occurrence = target.occurrence ?? target.key;
    setClip(
      p.clip.copyWith(
        key: target.key,
        offset: StudioController._rounded(p.start - target.at),
      ),
    );
  }

  /// Preserves the audible position when changing the source start. A
  /// timeline at zero has no earlier space for previously trimmed samples.
  StudioClip trimmedStart(PlacedClip placed, StudioClip updated) {
    final clip = placed.clip;
    final from = clip.fromIn(placed.sound);
    final delta = updated.fromIn(placed.sound) - from;
    final earliest = placed.start.isNegative ? Duration.zero : -placed.start;
    if (delta < earliest) {
      final room = (earliest.inMicroseconds ~/ 1000).ms;
      if (room == Duration.zero) return clip;
      final cut = updated.copyWith(cutIn: () => from + room);
      return cut.copyWith(offset: clip.offset + room + _led(placed, cut));
    }
    return updated.copyWith(
      offset: clip.offset + delta + _led(placed, updated),
    );
  }

  /// How much later [updated] has to land than the clip of [placed] to start
  /// where it does: a pick that is cut elsewhere has another lead.
  Duration _led(PlacedClip placed, StudioClip updated) {
    final landing = placed.kind?.landing;
    if (landing == null) return Duration.zero;
    final sound = placed.sound;
    return updated.leadIn(sound, landing) - placed.clip.leadIn(sound, landing);
  }

  /// The edit that brings the side of [p] at [edge], [ClipField.cutIn] or
  /// [ClipField.cutOut], to the moment [to] of the talk, with the other side
  /// where it is. It cuts the sound there, or plays it slower or faster
  /// where the clip is stretched ([ClipFit.stretch]).
  ///
  /// A cut is made in one wave, so a pick left to the library stays with the
  /// sound it plays now. A side dragged by hand no longer follows the beat,
  /// and keeps the short fade it had there.
  RowEdit trimEdit(PlacedClip p, Duration to, ClipField edge) {
    if (p.fit == ClipFit.stretch) return _stretchEdit(p, to, edge);
    if (p.kind == null) {
      return sourceEdit(
        p,
        to - (edge == ClipField.cutIn ? p.start : p.start + p.played),
        edge,
      );
    }
    final clip = _held(p);
    final from = clip.fromIn(p.sound);
    if (edge == ClipField.cutIn) {
      final last = from + _inSource(p, p.played) - _shortest;
      final cut = from + _inSource(p, to - p.start);
      final at = cut.isNegative
          ? Duration.zero
          : cut > last
          ? last
          : cut;
      return _fieldsEdit(
        trimmedStart(
          p,
          clip.copyWith(cutIn: () => StudioController._rounded(at)),
        ),
        {ClipField.cutIn, ClipField.offset, ClipField.sound},
      );
    }
    final cut = from + _inSource(p, to - p.start);
    final at = cut < from + _shortest
        ? from + _shortest
        : cut > p.sound.length
        ? p.sound.length
        : cut;
    final trimmed = clip.copyWith(
      cutOut: () => StudioController._rounded(at),
      fit: () => null,
      fadeOut: StudioController._rounded(p.fadeOut),
    );
    final led = _led(p, trimmed);
    return _fieldsEdit(trimmed.copyWith(offset: clip.offset + led), {
      ClipField.cutOut,
      ClipField.fit,
      ClipField.fadeOut,
      ClipField.sound,
      if (led != Duration.zero) ClipField.offset,
    });
  }

  RowEdit _stretchEdit(PlacedClip p, Duration to, ClipField edge) {
    final clip = _held(p);
    final window = clip.toIn(p.sound) - clip.fromIn(p.sound);
    final lead = _inSource(p, p.lead);
    Duration bounded(Duration length) {
      final (:slowest, :fastest) = PlacedClip.stretches;
      final least = window * (1 / fastest);
      final most = window * (1 / slowest);
      return StudioController._rounded(
        length < least
            ? least
            : length > most
            ? most
            : length,
      );
    }

    if (edge == ClipField.cutOut) {
      final heard = window - lead;
      final length = heard > Duration.zero && to > p.lands
          ? window * ((to - p.lands).inMicroseconds / heard.inMicroseconds)
          : _shortest;
      return _fieldsEdit(clip.copyWith(length: () => bounded(length)), {
        ClipField.length,
        ClipField.sound,
      });
    }
    final end = p.start + p.played;
    final length = bounded(end - to);
    final share = length.inMicroseconds / max(1, window.inMicroseconds);
    return _fieldsEdit(
      clip.copyWith(
        length: () => length,
        offset: StudioController._rounded(end - length + lead * share - p.at),
      ),
      {ClipField.length, ClipField.offset, ClipField.sound},
    );
  }

  /// Fits [p] to the beat it plays with as [fit] says, undoing a cut or a
  /// length made by hand: cut off or stretched to end with it, or whole. It
  /// starts where it did, also where a cut had left out its hit. A
  /// sound that plays with no beat is stretched from the length it has.
  void setFit(PlacedClip p, ClipFit fit) {
    final byItself = p.kind?.ending == SoundEnding.beat
        ? ClipFit.cut
        : ClipFit.whole;
    final stretches = fit == ClipFit.stretch;
    final clip = (stretches ? _held(p) : p.clip).copyWith(
      fit: () => fit == byItself ? null : fit,
      length: () => stretches && p.beatEnd == null
          ? StudioController._rounded(p.played)
          : null,
      cutOut: stretches ? null : () => null,
    );
    setClip(clip.copyWith(offset: clip.offset + _led(p, clip)));
  }

  /// Sets how long [p] plays from its start to [length], by a cut or a
  /// stretch as it is fitted now.
  void setPlayed(PlacedClip p, Duration length) {
    preview(trimEdit(p, p.start + length, ClipField.cutOut));
    commitPreview();
  }

  /// The edit that moves the part of its sound [p] plays by [delta]: its
  /// side at [edge], or both sides together without one.
  ///
  /// A clip placed by hand keeps the samples that remain in sync. An
  /// automatic or stretched sound keeps its moment instead, so the part that
  /// is chosen plays there ([_partEdit]).
  RowEdit sourceEdit(PlacedClip p, Duration delta, ClipField? edge) {
    final clip = p.clip;
    final (start: a, end: b) = p.part;
    final limit = p.sound.length;
    final least = p.kind == null ? 1.ms : _shortest;
    final minLength = b - a < least ? b - a : least;
    Duration bound(Duration low, Duration high) {
      final d = StudioController._rounded(delta);
      return d < low
          ? low
          : d > high
          ? high
          : d;
    }

    final d = switch (edge) {
      ClipField.cutIn => bound(-a, b - a - minLength),
      ClipField.cutOut => bound(a + minLength - b, limit - b),
      _ => bound(-a, limit - b),
    };
    final from = edge == ClipField.cutOut ? a : a + d;
    final to = edge == ClipField.cutIn ? b : b + d;
    if (p.kind != null || p.fit == ClipFit.stretch) {
      return _partEdit(p, from, to);
    }
    if (edge == ClipField.cutIn) {
      return RowEdit.clipFields(
        trimmedStart(p, clip.copyWith(cutIn: () => from)),
        {ClipField.cutIn, ClipField.offset},
      );
    }
    if (edge == ClipField.cutOut) {
      final cut = clip.copyWith(cutOut: () => to);
      if (!p.isCut) return RowEdit.clipFields(cut, {ClipField.cutOut});
      return RowEdit.clipFields(
        cut.copyWith(
          fit: () => null,
          fadeOut: StudioController._rounded(p.fadeOut),
        ),
        {ClipField.cutOut, ClipField.fit, ClipField.fadeOut},
      );
    }
    return RowEdit.clipFields(
      clip.copyWith(cutIn: () => from, cutOut: () => to),
      {ClipField.cutIn, ClipField.cutOut},
    );
  }

  /// Has [p] play its sound [from] one moment of it [to] another and nothing
  /// else of it, so its beat no longer cuts it, though a stretch still fits
  /// it, and a speed of its own ([speedEdit]) stays. It holds on to the sound
  /// the part was chosen in.
  RowEdit _partEdit(PlacedClip p, Duration from, Duration to) {
    final clip = _held(p).copyWith(cutIn: () => from, cutOut: () => to);
    final fields = {
      ClipField.cutIn,
      ClipField.cutOut,
      if (p.kind != null) ClipField.sound,
    };
    if (p.fit == ClipFit.stretch) {
      if (clip.length == null) return _fieldsEdit(clip, fields);
      return _fieldsEdit(
        clip.copyWith(length: () => _lasting(to - from, p.speed)),
        {...fields, ClipField.length},
      );
    }
    return _fieldsEdit(
      clip.copyWith(
        fit: () => null,
        fadeOut: p.isCut ? StudioController._rounded(p.fadeOut) : null,
      ),
      {...fields, ClipField.fit, if (p.isCut) ClipField.fadeOut},
    );
  }

  /// The edit that plays the part of its sound [p] plays now at [speed] times
  /// as recorded, at its own pitch and still on its moment, or null when it
  /// plays at that speed already. The speed is held to
  /// [PlacedClip.stretches]; at 1 the sound plays as recorded.
  ///
  /// A sound its beat cuts off keeps the part that is heard, so it ends
  /// sooner or later than the beat, and the short fade it had there is played
  /// at that speed too.
  RowEdit? speedEdit(PlacedClip p, double speed) {
    final (:slowest, :fastest) = PlacedClip.stretches;
    final to = speed.clamp(slowest, fastest);
    if ((to - p.stretch).abs() < .0005) return null;
    final (:start, :end) = p.part;
    final held = _held(p);
    final part = p.isCut
        ? held.copyWith(
            cutIn: () => start,
            cutOut: () => StudioController._rounded(end),
            fadeOut: p.clip.fadeOut == Duration.zero
                ? _lasting(p.fadeOut, to / p.stretch)
                : null,
          )
        : held;
    final window = part.toIn(p.sound) - part.fromIn(p.sound);
    final recorded = to == 1;
    final wouldBeCut =
        p.kind?.ending == SoundEnding.beat && part.cutOut == null;
    final clip = part.copyWith(
      fit: () => !recorded
          ? ClipFit.stretch
          : wouldBeCut
          ? ClipFit.whole
          : null,
      length: () =>
          recorded ? null : _lasting(window, to * p.speed / p.stretch),
    );
    final led = _led(p, clip);
    return _fieldsEdit(clip.copyWith(offset: clip.offset + led), {
      ClipField.fit,
      ClipField.length,
      if (p.kind != null) ClipField.sound,
      if (p.isCut) ...{ClipField.cutIn, ClipField.cutOut, ClipField.fadeOut},
      if (led != Duration.zero) ClipField.offset,
    });
  }

  /// Plays [p] at [speed] times as recorded ([speedEdit]).
  void setSpeed(PlacedClip p, double speed) {
    preview(speedEdit(p, speed));
    commitPreview();
  }

  /// Moves the side of the part [p] plays at [edge] to [to] in its sound.
  void setPart(PlacedClip p, ClipField edge, Duration to) {
    final (:start, :end) = p.part;
    final was = edge == ClipField.cutIn ? start : end;
    preview(sourceEdit(p, to - was, edge));
    commitPreview();
  }
}
