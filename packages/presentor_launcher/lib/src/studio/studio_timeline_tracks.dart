part of "studio_timeline_view.dart";

/// The tracks of the timeline with their blocks.
extension _TimelineTracks on _TimelineViewState {
  Widget _handle(Duration edge, Duration opposite, {required bool start}) {
    final x = _x(edge);
    final narrow = (x - _x(opposite)).abs() < 28;
    final inset = narrow ? (start ? 14.0 : 0.0) : (start ? 0.0 : 14.0);
    return Positioned(
      key: ValueKey(start ? "range_start" : "range_end"),
      left: _TimelineViewState._labels + x - inset,
      top: 13,
      child: MouseRegion(
        cursor: SystemMouseCursors.resizeLeftRight,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          supportedDevices: _dragDevices,
          dragStartBehavior: DragStartBehavior.down,
          onHorizontalDragStart: (details) {
            _rangeStart(details);
            _anchor = opposite;
            _adjustStart = start;
            _grabOffset = details.localPosition.dx - inset;
          },
          onHorizontalDragUpdate: _rangeUpdate,
          onHorizontalDragEnd: (_) => _rangeEnd(),
          onHorizontalDragCancel: _rangeCancel,
          child: Container(
            width: 14,
            height: 20,
            alignment: inset == 0
                ? Alignment.centerLeft
                : Alignment.centerRight,
            child: Container(
              width: 6,
              height: 16,
              decoration: BoxDecoration(
                color: const Color(0xFFB9AFFF),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Iterable<Widget> _destinations(PlacedClip active) sync* {
    for (final ref in _studio.targets(active.clip)) {
      if (ref.key == StudioClip.fixed) continue;
      final x = _x(ref.at);
      final band = _cueBand(_lane(ref), ref.key);
      final chosen = ref == _hover;
      if (ref.audio != null && !chosen) continue;
      if (x < 0 || x > _width) continue;
      if (chosen && ref.end != null) {
        yield Positioned(
          left: _TimelineViewState._labels + x,
          top: band.top,
          width: max(1, _x(ref.end!) - x),
          height: max(0, band.height - _TimelineViewState._gap),
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: StudioColors.problem, width: 2),
              ),
            ),
          ),
        );
      }
      yield Positioned(
        left: _TimelineViewState._labels + x - 3,
        top: band.bottom - 10,
        child: IgnorePointer(
          child: Transform.rotate(
            angle: pi / 4,
            child: ColoredBox(
              color: chosen ? StudioColors.problem : const Color(0xFFDDD6FF),
              child: const SizedBox.square(dimension: 7),
            ),
          ),
        ),
      );
    }
  }

  /// The tracks, which follow the signals of the slide shown for the blocks
  /// of the controls.
  Widget _withSlide() => switch (_studio.slideData) {
    null => _tracks(null),
    final data => PresentationData(
      presentor: data.presentor,
      signals: data.signals,
      isBeside: true,
      child: ConsumerBuilder(builder: (context, ref) => _tracks(ref.watch)),
    ),
  };

  Widget _tracks(SignalReader? read) {
    _placeSpans(read);
    return Listener(
      onPointerSignal: _wheel,
      onPointerPanZoomStart: (_) {
        _gestureScale = 1;
        _scrolls = null;
      },
      onPointerPanZoomEnd: (_) => _scrolls = null,
      onPointerPanZoomUpdate: _trackpad,
      child: LayoutBuilder(
        builder: (context, constraints) {
          _width = constraints.maxWidth - _TimelineViewState._labels;
          _layoutScale();
          if (_lastPlayhead != _studio.playhead &&
              _anchor == null &&
              !_scrubbing) {
            if (_zoomed &&
                (_x(_studio.playhead) < -0.01 ||
                    _x(_studio.playhead) > _width + .01)) {
              _zoomed = false;
              _fitted = false;
            }
            if (!_studio.playing ||
                (_x(_studio.playhead) >= 0 && _x(_studio.playhead) <= _width)) {
              _manualPan = false;
            }
            if (!_manualPan) _follow();
          }
          _lastPlayhead = _studio.playhead;
          final from = _time(0);
          final to = _time(_width);
          bool seen(Duration start, Duration end) => end >= from && start <= to;
          _openBeatRows(seen);
          _layoutRows(constraints.maxHeight);
          final rows = <Widget>[
            Positioned(
              left: 0,
              right: 0,
              top: _pinnedEnd,
              bottom: 0,
              child: ClipRect(
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    for (final track in _Track.values)
                      if (!track.pinned) ..._row(track, seen, _pinnedEnd),
                  ],
                ),
              ),
            ),
            for (final track in _Track.values)
              if (track.pinned && _shows(track)) ..._row(track, seen, 0),
            if (_mostRowScroll > 0) _scrollbar(),
          ];
          final playhead = _x(_studio.playhead);
          final active = _studio.placement;
          if (active != null && _pointer != null) {
            rows.addAll(_destinations(active));
          } else if (active != null &&
              !active.clip.track.onePerKey &&
              active.clip.key != StudioClip.fixed) {
            final parent = _studio.layer.clips
                .where((c) => c.id == active.clip.parentId)
                .firstOrNull;
            final source = parent != null
                ? _Track.values.firstWhere(
                    (tr) => tr.clips.contains(parent.track),
                  )
                : _studio.timeline.stages.any((st) => st.key == active.key)
                ? _Track.stages
                : _Track.beats;
            final dest = _Track.values.firstWhere(
              (tr) => tr.clips.contains(active.clip.track),
            );
            final src = _cueBand(source, active.key);
            final row = _rowOf(active, dest);
            final to = src.top <= row.top
                ? row.top
                : row.bottom - _TimelineViewState._gap;
            rows.add(
              Positioned(
                left: _TimelineViewState._labels,
                right: 0,
                top: 0,
                bottom: 0,
                child: IgnorePointer(
                  child: ClipRect(
                    child: CustomPaint(
                      painter: _LinkLine(
                        Offset(
                          _x(active.at),
                          src.top < row.top ? src.bottom - 5 : src.top + 1,
                        ),
                        Offset(
                          _x(active.start),
                          to.clamp(_pinnedEnd, max(_pinnedEnd, _panel)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }
          return RawGestureDetector(
            gestures: {
              _RangeDrag: GestureRecognizerFactoryWithHandlers<_RangeDrag>(
                _RangeDrag.new,
                (drag) => drag
                  ..dragStartBehavior = DragStartBehavior.down
                  ..onStart = _rangeDrag
                  ..onUpdate = _rangeUpdate
                  ..onEnd = ((_) => _rangeEnd())
                  ..onCancel = _rangeCancel,
              ),
            },
            child: ColoredBox(
              key: _surface,
              color: const Color(0xFF14171D),
              child: Stack(
                children: [
                  Positioned(
                    left: _TimelineViewState._labels,
                    right: 0,
                    top: 0,
                    height: _TimelineViewState._ruler,
                    child: GestureDetector(
                      key: const ValueKey("studio_ruler"),
                      behavior: HitTestBehavior.opaque,
                      supportedDevices: _dragDevices,
                      dragStartBehavior: DragStartBehavior.down,
                      onTapUp: (details) =>
                          _studio.seek(_time(details.localPosition.dx)),
                      onHorizontalDragStart: _rulerStart,
                      onHorizontalDragUpdate: _rulerUpdate,
                      onHorizontalDragEnd: (_) =>
                          _scrubbing ? _stopScrub() : _rangeEnd(),
                      onHorizontalDragCancel: () =>
                          _scrubbing ? _stopScrub() : _rangeCancel(),
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _RulerPainter(
                            perSecond: _perSecond,
                            scroll: _scroll,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    left: _TimelineViewState._labels,
                    top: _TimelineViewState._ruler,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.grab,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        supportedDevices: _dragDevices,
                        dragStartBehavior: DragStartBehavior.down,
                        onTapUp: (details) {
                          if (!_addsToSelection) _studio.select(null);
                          _studio.seek(_time(details.localPosition.dx));
                        },
                        onPanStart: _boxStart,
                        onPanUpdate: _boxUpdate,
                        onPanEnd: (_) => _boxEnd(),
                        onPanCancel: _boxCancel,
                      ),
                    ),
                  ),
                  ...rows,
                  if (_studio.range case final r?)
                    Positioned(
                      key: const ValueKey("studio_range"),
                      left:
                          _TimelineViewState._labels +
                          _x(r.start).clamp(0.0, _width),
                      right: _width - _x(r.end).clamp(0.0, _width),
                      top: 0,
                      bottom: 0,
                      child: const IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: Color(0x14B9AFFF),
                            border: Border(
                              top: BorderSide(
                                width: 5,
                                color: Color(0xFFB9AFFF),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (playhead >= 0 && playhead <= _width)
                    Positioned(
                      key: const ValueKey("studio_playhead"),
                      left: _TimelineViewState._labels + playhead - 7,
                      top: 0,
                      bottom: 0,
                      width: 14,
                      child: Stack(
                        children: [
                          const Center(
                            child: IgnorePointer(
                              child: SizedBox(
                                width: 2,
                                height: double.infinity,
                                child: ColoredBox(color: ChromeColors.ink),
                              ),
                            ),
                          ),
                          MouseRegion(
                            cursor: SystemMouseCursors.resizeLeftRight,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              supportedDevices: _dragDevices,
                              dragStartBehavior: DragStartBehavior.down,
                              onHorizontalDragStart: (_) {
                                if (_studio.playing) _studio.togglePlay();
                              },
                              onHorizontalDragUpdate: (details) => _studio.seek(
                                _studio.playhead + _span(details.delta.dx),
                              ),
                              child: const SizedBox(
                                width: 14,
                                height: _TimelineViewState._ruler,
                                child: Align(
                                  alignment: Alignment.topCenter,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: ChromeColors.ink,
                                      borderRadius: BorderRadius.vertical(
                                        bottom: Radius.circular(5),
                                      ),
                                    ),
                                    child: SizedBox(width: 10, height: 12),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (_studio.range case final r?) ...[
                    if (_x(r.start) >= 0 && _x(r.start) < _width)
                      _handle(r.start, r.end, start: true),
                    if (_x(r.end) >= 0 && _x(r.end) <= _width)
                      _handle(r.end, r.start, start: false),
                  ],
                  if (_boxed case final box?)
                    Positioned.fromRect(
                      key: const ValueKey("studio_box"),
                      rect: box,
                      child: const IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: Color(0x22B9AFFF),
                            border: Border.fromBorderSide(
                              BorderSide(color: Color(0xFFB9AFFF)),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (_ghost case final ghost?) ..._feedback(ghost),
                  if (_pointer case final point?)
                    Positioned(
                      left: point.dx
                          .clamp(0, max(0.0, constraints.maxWidth - 235))
                          .toDouble(),
                      top: max(0, point.dy - 32),
                      child: IgnorePointer(
                        child: Container(
                          width: 230,
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF191C23),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            switch (_hover) {
                              final target? => "Link to ${target.label}",
                              null => "Drop on a stage, beat or sound to link",
                            },
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: 12.0.chrome(color: StudioColors.problem),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// The label and the blocks of [track], in a stack whose top lies at
  /// [origin].
  List<Widget> _row(
    _Track track,
    bool Function(Duration, Duration) seen,
    double origin,
  ) {
    final band = _bands[track]!.shift(Offset(0, -origin));
    final height = band.height - _TimelineViewState._gap;
    final heard =
        track.pinned || _studio.monitors(StudioAudioLane.of(track.clips.first));
    final tall = min(height, 40.0);
    final name = track == _Track.controls ? _controlsLabel : track.label;
    return [
      Positioned(
        left: 0,
        top: band.top < 0 ? min(0, band.top + height - tall) : band.top,
        width: _TimelineViewState._labels,
        height: tall,
        child: StudioWatch(
          shows: (_studio, track, heard, _studio.soloLane, name),
          builder: () => _LaneLabel(_studio, track, name),
        ),
      ),
      Positioned(
        left: _TimelineViewState._labels,
        right: 0,
        top: band.top,
        height: height,
        child: ClipRect(
          key: ValueKey("track:${track.label}"),
          child: Opacity(
            opacity: heard ? 1 : .45,
            child: Stack(
              clipBehavior: Clip.none,
              children: switch (track) {
                _Track.notes => [
                  for (final (row, notes) in _noteRows.indexed)
                    for (final (at, placed) in notes.indexed)
                      if (seen(
                            placed.start,
                            placed.end + _span(_TimelineViewState._noteRoom),
                          ) ||
                          _studio.selected == SelectedNote(placed.note.id))
                        _noteBlock(placed, row, notes.elementAtOrNull(at + 1)),
                ],
                _Track.stages => [
                  for (final stage in _studio.timeline.stages)
                    if (seen(stage.start, stage.end) ||
                        _studio.selected == SelectedStage(stage.key))
                      _stageBlock(stage),
                ],
                _Track.beats => [
                  for (final stage in _studio.timeline.stages)
                    for (final beat in stage.beats)
                      if (seen(beat.start - beat.wait, beat.end) ||
                          _studio.selected == SelectedBeat(beat.key)) ...[
                        if (beat.wait > Duration.zero) _waitLine(beat),
                        _beatBlock(beat),
                      ],
                ],
                _Track.controls => [..._controlBlocks(seen)],
                _ => _audioBlocks(track, seen),
              },
            ),
          ),
        ),
      ),
      Positioned(
        left: 0,
        top: band.bottom - _TimelineViewState._gap - 3,
        width: _TimelineViewState._labels,
        height: _TimelineViewState._gap + 5,
        child: _RowGrip(
          key: ValueKey("grow:${track.label}"),
          onDrag: (dy) =>
              _grow(track, 1 + dy / _trackHeight(track), _bands[track]!.top),
          onReset: () => _redraw(() => _heights.remove(track)),
        ),
      ),
    ];
  }

  Widget _scrollbar() {
    final room = _panel - _pinnedEnd;
    final thumb = max(24.0, room * room / (room + _mostRowScroll));
    final travel = max(1.0, room - thumb);
    return Positioned(
      key: const ValueKey("studio_rows_scrollbar"),
      right: 0,
      top: _pinnedEnd + travel * _rowScroll / _mostRowScroll,
      width: 12,
      height: thumb,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        supportedDevices: _dragDevices,
        dragStartBehavior: DragStartBehavior.down,
        onVerticalDragUpdate: (details) =>
            _scrollRows(details.delta.dy * _mostRowScroll / travel),
        child: const Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: EdgeInsets.only(right: 2),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Color(0x66ECEEF4),
                borderRadius: BorderRadius.all(Radius.circular(2)),
              ),
              child: SizedBox(width: 4, height: double.infinity),
            ),
          ),
        ),
      ),
    );
  }

  Widget _stageBlock(TimelineStage stage) {
    final timeline = _studio.timeline;
    final rests = stage.rests < stage.length ? stage.rests : stage.length;
    final selected = _studio.selected == SelectedStage(stage.key);
    final fromStudio = stage.holdFrom != StudioSource.code;
    return _TimedBlock(
      key: ValueKey("stage:${stage.key}"),
      left: _x(stage.start),
      width: _wide(stage.end - stage.start),
      item: SelectedStage(stage.key),
      onEdge: _edge,
      scroll: () => _scroll,
      onTap: () => _studio.seek(stage.start, sound: false),
      studio: _studio,
      stretch: (dx) {
        final length = StudioController.lengthOf(stage) + _span(dx);
        if (!HardwareKeyboard.instance.isShiftPressed) {
          return _studio.endEdit(stage, length);
        }
        final next = timeline.stages
            .where((other) => other.start >= stage.end && other != stage)
            .firstOrNull;
        return next == null
            ? _studio.endEdit(stage, length)
            : _studio.borderEdit(stage, next, length);
      },
      shows: [rests, _perSecond, fromStudio, stage.speed],
      builder: (width) => _StageBody(
        name: stage.key.split("/").last.replaceAll("_", " "),
        solid: min(width, _wide(rests)),
        fromStudio: fromStudio,
        selected: selected,
        speed: stage.speed,
      ),
    );
  }

  /// A note on a moment or a sound lets its words run on up to [next], the
  /// note after it on its row.
  Widget _noteBlock(PlacedNote placed, int row, PlacedNote? next) {
    final note = placed.note;
    final left = _x(placed.start);
    final least = max(
      _TimelineViewState._noteWidth,
      _wide(placed.end - placed.start),
    );
    final room = next == null
        ? _TimelineViewState._noteRoom
        : min(_TimelineViewState._noteRoom, _x(next.start) - left - 3);
    final part = note.length != null;
    final width = part ? least : max(least, room);
    final top = row * (_rowHeight(_Track.notes) + _TimelineViewState._rowGap);
    final end = part ? placed.end : placed.start + _span(width);
    final selected = _studio.selected == SelectedNote(note.id);
    return _TimedBlock(
      key: ValueKey("note:${note.id}"),
      left: left,
      width: width,
      top: top,
      bottom: _trackHeight(_Track.notes) - top - _rowHeight(_Track.notes),
      item: SelectedNote(note.id),
      studio: _studio,
      onEdge: _edge,
      scroll: () => _scroll,
      onTap: () => _studio.goToNote(note.id),
      move: _studio.movesNote(placed)
          ? (dx) =>
                _studio.moveNoteEdit(placed, _snap(placed.start + _span(dx)))
          : null,
      trims: [if (part) ClipField.cutIn, ClipField.cutOut],
      trim: (edge, dx) => _studio.noteSpanEdit(
        placed,
        start: edge == ClipField.cutIn
            ? _snap(placed.start + _span(dx))
            : placed.start,
        end: edge == ClipField.cutIn ? placed.end : _snap(end + _span(dx)),
        least: _span(6),
      ),
      gripColor: note.state.look,
      tells: part
          ? "${((placed.end - placed.start).inMilliseconds / 1000).toStringAsFixed(2)} s"
          : null,
      shows: [note, max(0.0, -left), _studio.noteLine(placed)],
      builder: (_) => _NoteFlag(
        id: note.id,
        text: _studio.noteLine(placed),
        words: _studio.noteWords(placed),
        part: part,
        color: note.state.look,
        inset: max(0.0, -left),
        selected: selected,
      ),
    );
  }

  /// The time [beat] waits, as a thin line up to its block.
  Widget _waitLine(TimelineBeat beat) {
    final width = _wide(beat.wait);
    return Positioned(
      key: ValueKey("wait:${beat.key}"),
      left: _x(beat.start) - width,
      width: width,
      top: _beatTop(beat),
      height: _rowHeight(_Track.beats),
      child: const IgnorePointer(
        child: Stack(
          alignment: Alignment.centerLeft,
          children: [
            ColoredBox(
              color: Color(0xFF8F86C4),
              child: SizedBox(width: 2, height: 10),
            ),
            ColoredBox(
              color: Color(0xFF8F86C4),
              child: SizedBox(width: double.infinity, height: 2),
            ),
          ],
        ),
      ),
    );
  }

  double _beatTop(TimelineBeat beat) =>
      _beatRowOf[beat.key]! *
      (_rowHeight(_Track.beats) + _TimelineViewState._rowGap);

  Widget _beatBlock(TimelineBeat beat) {
    final selected = _studio.selected == SelectedBeat(beat.key);
    return _TimedBlock(
      key: ValueKey("beat:${beat.key}"),
      left: _x(beat.start),
      width: max(2, _wide(beat.end - beat.start)),
      top: _beatTop(beat),
      bottom:
          _trackHeight(_Track.beats) -
          _beatTop(beat) -
          _rowHeight(_Track.beats),
      item: SelectedBeat(beat.key),
      onEdge: _edge,
      scroll: () => _scroll,
      studio: _studio,
      move: (dx) => _studio.waitEdit(beat.key, beat.wait + _span(dx)),
      stretch: (dx) => [_studio.lengthEdit(beat.key, beat.length + _span(dx))],
      shows: [_perSecond, for (final mark in beat.marks) (mark.key, mark.at)],
      builder: (width) => Stack(
        fit: StackFit.expand,
        children: [
          _Bar(
            label: beat.key.split("/").last,
            color: const Color(0xFF554E80),
            selected: selected,
          ),
          for (final mark in beat.marks)
            Positioned(
              left: mark.at.inMicroseconds * _perSecond / 1000000 - 3,
              top: 2,
              child: Tooltip(
                message: mark.key,
                child: const SizedBox.square(
                  dimension: 6,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: ChromeColors.text,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _audioBlocks(
    _Track track,
    bool Function(Duration, Duration) seen,
  ) {
    final layout = _layoutOf(track);
    final step = _rowHeight(track) + _TimelineViewState._rowGap;
    Widget block((PlacedClip, int) item) => _clipBlock(
      item.$1,
      track,
      item.$2 * step,
      (layout.count - 1 - item.$2) * step,
    );
    bool chosen((PlacedClip, int) item) =>
        _studio.isSelected(SelectedClip(item.$1.clip.id));
    return [
      if (layout.count == 0)
        Positioned.fill(
          key: ValueKey("empty:${track.label}"),
          left: 10,
          child: IgnorePointer(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                track.purpose,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: 12.0.chrome(color: ChromeColors.muted),
              ),
            ),
          ),
        ),
      for (final item in layout.items)
        if (!chosen(item) && seen(item.$1.start, item.$1.end)) block(item),
      for (final (sound, row) in layout.code)
        if (seen(sound.start, sound.end))
          _codeBlock(sound, track, row * step, (layout.count - 1 - row) * step),
      for (final (hit, row) in layout.silent)
        if (seen(hit.at, hit.at + _TimelineViewState._silentLength))
          _silentBlock(hit, row * step, (layout.count - 1 - row) * step),
      for (final item in layout.items)
        if (chosen(item)) block(item),
    ];
  }

  Widget _silentBlock(SilentHit hit, double top, double bottom) {
    final width = max(12.0, _wide(_TimelineViewState._silentLength));
    final why = hit.muted ? "muted" : "no sound yet";
    return Positioned(
      key: ValueKey("silent:${hit.key}"),
      left: _x(hit.at),
      width: width,
      top: top,
      bottom: bottom,
      child: Tooltip(
        message: "${hit.kind.name}: $why",
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => unawaited(showSoundChooser(context, _studio, hit.key)),
            onSecondaryTap: () =>
                unawaited(showSoundChooser(context, _studio, hit.key)),
            child: CustomPaint(
              painter: _DashPainter(_Track.sounds.tint, faint: hit.muted),
              child: width < 40
                  ? null
                  : Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      child: Text(
                        "${hit.kind.name}\n$why",
                        overflow: TextOverflow.clip,
                        softWrap: false,
                        style: 12.0.chrome(
                          color: hit.muted
                              ? ChromeColors.muted
                              : _Track.sounds.tint,
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _codeBlock(CodeSound sound, _Track track, double top, double bottom) {
    final left = _x(sound.start);
    final inset = max(0.0, -left);
    final item = SelectedCodeSound(sound.lane, sound.index);
    return _TimedBlock(
      key: ValueKey("code:${sound.lane.name}:${sound.index}"),
      left: left,
      width: max(3.0, _wide(sound.end - sound.start)),
      top: top,
      bottom: bottom,
      item: item,
      studio: _studio,
      shows: [sound, inset],
      builder: (width) => _CodeSoundBody(
        sound: sound,
        track: track,
        inset: inset,
        selected: _studio.isSelected(item),
      ),
    );
  }

  Widget _clipBlock(
    PlacedClip placed,
    _Track track,
    double top,
    double bottom,
  ) {
    final clip = placed.clip;
    final selected = _studio.isSelected(SelectedClip(clip.id));
    final noted = _studio.selectedNote;
    final outline = noted != null && noted.note.isAbout(placed)
        ? noted.note.state.look
        : null;
    final left = _x(placed.start);
    final width = max(3.0, _wide(placed.end - placed.start));
    final inset = max(0.0, -left);
    final peaks = _studio.waveformPeaks(placed);
    return _TimedBlock(
      key: ValueKey("clip:${clip.id}:${placed.key}"),
      left: left,
      width: width,
      top: top,
      bottom: bottom,
      placed: placed,
      scroll: () => _scroll,
      onEdge: _edge,
      onCross: placed.kind == null
          ? (pos, dx, commit) => _cross(placed, pos, dx, commit)
          : null,
      onDrop: clip.track.onePerKey
          ? null
          : (pos, end) => _drop(placed, pos, end),
      linksAt: _overCues,
      trims: [ClipField.cutIn, if (!placed.loops) ClipField.cutOut],
      trim: (edge, dx) => _studio.trimEdit(
        placed,
        _snap(
          (edge == ClipField.cutIn ? placed.start : placed.end) + _span(dx),
          except: {placed.clip.id},
        ),
        edge,
      ),
      onOpen: (share) => placed.kind == null
          ? _studio.openWaveform(
              at: placed.start + (placed.end - placed.start) * share,
            )
          : unawaited(showSoundChooser(context, _studio, placed.key)),
      fade: track == _Track.voice
          ? null
          : (edge, dx) => _fadeEdit(placed, edge, dx),
      item: SelectedClip(clip.id),
      onMenu: (at) => unawaited(
        selected && _studio.selected is SelectedClips
            ? showClipsMenu(context, _studio, at)
            : placed.kind == null
            ? showClipMenu(context, _studio, placed, at)
            : showSoundChooser(context, _studio, placed.key),
      ),
      studio: _studio,
      move: (dx) => _studio.movedClip(clip, _move(placed, dx)),
      together: () => _together(placed),
      shows: [
        clip,
        placed.fit,
        placed.beatEnd,
        _perSecond,
        placed.sound,
        placed.kind?.name,
        peaks,
        inset,
        placed.lead,
        outline,
        ...placed.fades,
      ],
      builder: (width) => _ClipBody(
        placed: placed,
        ink: track.ink,
        fill: track.fill,
        tint: track.tint,
        inset: inset,
        peaks: peaks,
        selected: selected,
        outline: outline,
        named: width - inset >= 40,
      ),
    );
  }

  /// The fade of [placed] at [edge] once its handle moved [dx]: gone when
  /// the handle is all but back at the side of the clip.
  RowEdit _fadeEdit(PlacedClip placed, ClipField edge, double dx) {
    final rises = edge == ClipField.fadeIn;
    final from = rises
        ? placed.start + placed.fadeIn
        : placed.start + placed.played - placed.fadeOut;
    final at = _snap(from + _span(dx), except: {placed.clip.id});
    final length = rises
        ? at - placed.start
        : placed.start + placed.played - at;
    return _studio.fadeEdit(
      placed,
      edge,
      _wide(length) < 6 ? Duration.zero : length,
    );
  }
}
