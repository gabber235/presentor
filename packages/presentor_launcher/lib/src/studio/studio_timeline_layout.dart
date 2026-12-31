part of "studio_timeline_view.dart";

/// Where times, tracks and rows of the timeline lie, and what is in sight.
extension _TimelineLayout on _TimelineViewState {
  void _fit({bool range = false}) {
    _redraw(() {
      _zoomed = range;
      _fitted = true;
    });
  }

  void _layoutScale() {
    if (!_fitted || _studio.previewing) return;
    final r = _zoomed ? _studio.range : null;
    final start = r?.start ?? Duration.zero;
    final end = r?.end ?? _studio.timeline.length;
    if (end <= start || _width <= 0) return;
    _perSecond = _width * 1000000 / (end - start).inMicroseconds;
    _scroll = start.inMicroseconds * _perSecond / 1000000;
  }

  void _zoom(double factor) {
    if (_studio.waveform != null) {
      _source.currentState?._zoom(factor);
      return;
    }
    final head = _x(_studio.playhead);
    _navigate(
      _TimelineViewState._labels +
          (head >= 0 && head <= _width ? head : _width / 2),
      factor: factor,
    );
  }

  double _x(Duration time) =>
      time.inMicroseconds / 1000000 * _perSecond - _scroll;

  void _follow() {
    final x = _x(_studio.playhead);
    if (x >= 0 && x <= _width) return;
    _scroll = max(0, _scroll + x - _width * 0.2);
  }

  void _navigate(double x, {double factor = 1, double pan = 0}) {
    _redraw(() {
      _fitted = false;
      _zoomed = false;
      _manualPan = _studio.playing;
      final pivot = max(0.0, x - _TimelineViewState._labels);
      final at = (pivot + _scroll) / _perSecond;
      _perSecond = (_perSecond * factor)
          .clamp(min(4.0, _perSecond), max(2000.0, _perSecond))
          .toDouble();
      final end =
          max(
            _studio.timeline.length.inMicroseconds,
            _studio.audioEnd.inMicroseconds,
          ) *
          _perSecond /
          1000000;
      _scroll = (at * _perSecond - pivot + pan)
          .clamp(0.0, max(0.0, end - _width / 2))
          .toDouble();
    });
  }

  /// Opens a row for every beat in sight that overlaps another, and closes
  /// the rows again once those beats have left.
  void _openBeatRows(bool Function(Duration, Duration) seen) {
    final rows = _beatRowOf;
    var to = 1;
    for (final stage in _studio.timeline.stages) {
      for (final beat in stage.beats) {
        if (seen(beat.start - beat.wait, beat.end)) {
          to = max(to, rows[beat.key]! + 1);
        }
      }
    }
    if (to == _beatRowsTo) return;
    _beatRowsTo = to;
    unawaited(
      _beatRows.animateTo(
        to.toDouble(),
        duration: 220.ms,
        curve: Curves.easeInOutCubic,
      ),
    );
  }

  /// The row of every beat, by key: the first one that is free from where
  /// its wait starts, so no block or wait line runs through another.
  Map<String, int> get _beatRowOf {
    if (identical(_beatTimeline, _studio.timeline)) return _beatRowsByKey;
    _beatTimeline = _studio.timeline;
    final beats = [for (final stage in _studio.timeline.stages) ...stage.beats]
      ..sort((a, b) => (a.start - a.wait).compareTo(b.start - b.wait));
    final ends = <Duration>[];
    return _beatRowsByKey = {
      for (final beat in beats)
        beat.key: _TimelineViewState._freeRow(
          ends,
          beat.start - beat.wait,
          beat.end,
        ),
    };
  }

  /// Where the stage or beat [key] names, or a mark of it, lies in the
  /// tracks' own space.
  Rect _cueBand(_Track track, String key) {
    final band = _inSight(track);
    if (track != _Track.beats) return band;
    final row = _beatRowOf[key.split("@").first] ?? 0;
    final height = _rowHeight(track);
    return Rect.fromLTWH(
      band.left,
      band.top + row * (height + _TimelineViewState._rowGap),
      band.width,
      height + _TimelineViewState._gap,
    );
  }

  /// Whether [track] is there: the notes and the controls only once there are
  /// any.
  bool _shows(_Track track) => switch (track) {
    _Track.notes => _studio.notes.isNotEmpty,
    _Track.controls => _spans.isNotEmpty,
    _ => true,
  };

  void _packNotes() {
    final ends = <Duration>[];
    final rows = <List<PlacedNote>>[];
    for (final placed in _studio.notes) {
      final least = placed.start + _span(_TimelineViewState._noteWidth + 2);
      final row = _TimelineViewState._freeRow(
        ends,
        placed.start,
        placed.end > least ? placed.end : least,
      );
      if (row == rows.length) rows.add([]);
      rows[row].add(placed);
    }
    _noteRows = rows;
  }

  /// How tall [track] is with a row for each of its clips that overlap.
  double _trackHeight(_Track track) {
    final rows = switch (track) {
      _Track.notes => max(1, _noteRows.length),
      _Track.stages => 1,
      _Track.controls => _spans.map((it) => it.row + 1).fold(1, max),
      _Track.beats => _beatRows.value,
      _ => max(1, _layoutOf(track).count),
    };
    return rows * _rowHeight(track) + (rows - 1) * _TimelineViewState._rowGap;
  }

  /// Where [placed] lies on [track], in the tracks' own space.
  Rect _rowOf(PlacedClip placed, _Track track) {
    final band = _bands[track]!;
    final row =
        _layoutOf(
          track,
        ).items.where((item) => item.$1 == placed).firstOrNull?.$2 ??
        0;
    final height = _rowHeight(track);
    return Rect.fromLTWH(
      band.left,
      band.top + row * (height + _TimelineViewState._rowGap),
      band.width,
      height,
    );
  }

  /// The track at [point], where the pinned ones cover those that scroll.
  _Track? _trackAt(Offset point) {
    if (point.dy < _TimelineViewState._ruler) return null;
    final pinned = point.dy < _pinnedEnd;
    return _bands.entries
        .where(
          (e) =>
              e.key.pinned == pinned &&
              point.dy >= e.value.top &&
              point.dy < e.value.bottom,
        )
        .firstOrNull
        ?.key;
  }

  /// [track] as far as it is in sight.
  Rect _inSight(_Track track) {
    final band = _bands[track]!;
    if (track.pinned) return band;
    final top = band.top.clamp(_pinnedEnd, max(_pinnedEnd, _panel)).toDouble();
    return Rect.fromLTRB(
      band.left,
      top,
      band.right,
      band.bottom.clamp(top, max(top, _panel)).toDouble(),
    );
  }

  void _layoutRows(double panel) {
    _panel = panel;
    var top = _TimelineViewState._ruler;
    _packNotes();
    for (final track in _Track.values) {
      final height = _shows(track)
          ? _trackHeight(track) + _TimelineViewState._gap
          : 0.0;
      _bands[track] = Rect.fromLTWH(
        _TimelineViewState._labels,
        top,
        _width,
        height,
      );
      top += height;
      if (track.pinned) _pinnedEnd = top;
    }
    _mostRowScroll = max(0, top - _TimelineViewState._gap - panel);
    _rowScroll = _rowScroll.clamp(0, _mostRowScroll).toDouble();
    _reveal();
    for (final track in _Track.values) {
      if (track.pinned) continue;
      _bands[track] = _bands[track]!.shift(Offset(0, -_rowScroll));
    }
  }

  /// Scrolls the tracks to a clip that was just selected out of sight, such
  /// as one placed from the sound browser.
  void _reveal() {
    if (_revealed == _studio.selected) return;
    _revealed = _studio.selected;
    final placed = _studio.placement;
    if (placed == null) return;
    final track = _Track.values.firstWhere(
      (track) => track.clips.contains(placed.clip.track),
    );
    final row = _rowOf(placed, track).shift(Offset(0, -_rowScroll));
    if (row.bottom > _pinnedEnd && row.top < _panel) return;
    final by = row.top < _pinnedEnd
        ? row.top - _pinnedEnd
        : row.bottom + _TimelineViewState._gap - _panel;
    _rowScroll = (_rowScroll + by).clamp(0, _mostRowScroll).toDouble();
  }

  void _scrollRows(double by) {
    if (by == 0) return;
    _redraw(
      () => _rowScroll = (_rowScroll + by).clamp(0, _mostRowScroll).toDouble(),
    );
  }

  /// Makes the rows of the track at [y] taller by [factor], and keeps what
  /// is at [y] in its place.
  void _grow(_Track track, double factor, double y) {
    final band = _bands[track]!;
    final before = _trackHeight(track);
    final inside = ((y - band.top) / before).clamp(0.0, 1.0);
    _redraw(() {
      _heights[track] = (_rowHeight(track) * factor).clamp(
        track.height * .6,
        track.height * 4,
      );
      if (track.pinned) return;
      _rowScroll = max(0, _rowScroll + inside * (_trackHeight(track) - before));
    });
  }

  Duration _snap(Duration desired, {Set<String>? except}) {
    if (!_studio.snapping || HardwareKeyboard.instance.isAltPressed) {
      return desired;
    }
    final independent = except == null
        ? null
        : {
            for (final clip in _studio.layer.clips)
              if (!except.contains(clip.id)) clip.id: clip,
          };
    final times = [
      _studio.playhead,
      for (final stage in _studio.timeline.stages) ...[
        stage.start,
        stage.end,
        for (final beat in stage.beats) ...[
          beat.start,
          beat.end,
          for (final mark in beat.marks) beat.start + mark.at,
        ],
      ],
      for (final other in _studio.timeline.clips)
        if (!(except?.contains(other.clip.id) ?? false) &&
            (independent == null ||
                other.clip.rootIn(independent) != null)) ...[
          other.start,
          other.end,
        ],
    ];
    var best = 7.0;
    var result = desired;
    for (final at in times) {
      final distance = (_x(at) - _x(desired)).abs();
      if (distance < best) {
        best = distance;
        result = at;
      }
    }
    return result;
  }

  _RowLayout _layoutOf(_Track track) {
    if (!identical(_packedTimeline, _studio.timeline)) {
      _packedTimeline = _studio.timeline;
      _packed.clear();
    }
    return _packed.putIfAbsent(track, () => _pack(track));
  }

  _RowLayout _pack(_Track track) {
    final clips =
        [
          for (final p in _studio.timeline.clips)
            if (track.clips.contains(p.clip.track)) p,
        ]..sort((a, b) {
          final order = a.start.compareTo(b.start);
          return order == 0 ? a.clip.id.compareTo(b.clip.id) : order;
        });
    final items = <(PlacedClip, int)>[];
    final silent = <(SilentHit, int)>[];
    final code = <(CodeSound, int)>[];
    final blocks = <({Duration start, Duration end, ValueChanged<int> put})>[
      for (final sound in _studio.codeSounds)
        if (track.clips.contains(sound.track))
          (
            start: sound.start,
            end: sound.end,
            put: (row) => code.add((sound, row)),
          ),
      for (final p in clips)
        (start: p.start, end: p.end, put: (row) => items.add((p, row))),
      if (track == _Track.sounds)
        for (final hit in _studio.timeline.silentHits)
          (
            start: hit.at,
            end: hit.at + _TimelineViewState._silentLength,
            put: (row) => silent.add((hit, row)),
          ),
    ];
    mergeSort(blocks, compare: (a, b) => a.start.compareTo(b.start));
    final ends = <Duration>[];
    for (final (:start, :end, :put) in blocks) {
      put(_TimelineViewState._freeRow(ends, start, end));
    }
    return (count: ends.length, items: items, silent: silent, code: code);
  }
}
