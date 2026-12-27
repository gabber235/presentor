part of "studio_timeline_view.dart";

/// What the pointer, the wheel and the trackpad do on the timeline.
extension _TimelineGestures on _TimelineViewState {
  /// Scrolls while a drag rests near a side of the tracks, or near the top
  /// or bottom of those that scroll.
  /// [global] is the pointer and [by] how far it moved since the drag
  /// began; [replay] applies the drag again after each scroll step. A null
  /// [global] ends the scrolling.
  void _edge(Offset? global, [Offset? by, VoidCallback? replay]) {
    final box = global == null
        ? null
        : _surface.currentContext?.findRenderObject() as RenderBox?;
    var depth = 0.0;
    var rowDepth = 0.0;
    final point = global == null ? null : box?.globalToLocal(global);
    if (point != null &&
        box != null &&
        _anchor == null &&
        !_scrubbing &&
        point.dy >= _pinnedEnd &&
        point.dy <= box.size.height &&
        (by == null || by.dy.abs() >= 2 * _TimelineViewState._edgeSlop)) {
      final fromTop = point.dy - _pinnedEnd - _TimelineViewState._edgeRows;
      final fromBottom =
          point.dy - box.size.height + _TimelineViewState._edgeRows;
      if (fromTop < 0 && (by == null || by.dy < 0)) rowDepth = fromTop;
      if (fromBottom > 0 && (by == null || by.dy > 0)) rowDepth = fromBottom;
    }
    if (point != null &&
        box != null &&
        (by == null ||
            (by.dx.abs() >= _TimelineViewState._edgeSlop &&
                by.dx.abs() > by.dy.abs()))) {
      final x = point.dx - _TimelineViewState._labels;
      final inside = point.dy >= 0 && point.dy <= box.size.height;
      if (inside &&
          (by == null || by.dx < 0) &&
          x < _TimelineViewState._edgeZone) {
        depth = x - _TimelineViewState._edgeZone;
      }
      if (inside &&
          (by == null || by.dx > 0) &&
          x > _width - _TimelineViewState._edgeZone) {
        depth = x - (_width - _TimelineViewState._edgeZone);
      }
    }
    if (global == null) _edgeLimit = null;
    _edgeRate =
        depth.clamp(
          -3 * _TimelineViewState._edgeZone,
          3 * _TimelineViewState._edgeZone,
        ) /
        _TimelineViewState._edgeZone *
        _TimelineViewState._edgeSpeed;
    _edgeRowRate =
        rowDepth /
        _TimelineViewState._edgeRows *
        _TimelineViewState._edgeSpeed /
        2;
    final still = _edgeRate == 0 && _edgeRowRate == 0;
    _edgeReplay = still ? null : replay;
    final ticker = _edgeTicker;
    if (still || !mounted) {
      ticker?.stop();
      return;
    }
    if (ticker != null && ticker.isActive) return;
    _edgeLimit ??=
        max(
          _studio.timeline.length.inMicroseconds,
          _studio.audioEnd.inMicroseconds,
        ) *
        _perSecond /
        1000000;
    _edgeLast = Duration.zero;
    unawaited((_edgeTicker ??= Ticker(_edgeTick)).start());
  }

  void _edgeTick(Duration elapsed) {
    final seconds = (elapsed - _edgeLast).inMicroseconds / 1000000;
    _edgeLast = elapsed;
    final end = _edgeLimit ?? _width;
    final next = (_scroll + _edgeRate * seconds)
        .clamp(0.0, max(_scroll, end - _width / 2))
        .toDouble();
    final row = (_rowScroll + _edgeRowRate * seconds).clamp(
      0.0,
      _mostRowScroll,
    );
    if (_surface.currentContext == null ||
        (next == _scroll && row == _rowScroll)) {
      if (seconds > 0) _edgeTicker?.stop();
      return;
    }
    _redraw(() {
      if (next != _scroll) {
        _fitted = false;
        _zoomed = false;
      }
      _scroll = next;
      _rowScroll = row;
    });
    _edgeReplay?.call();
  }

  void _rulerStart(DragStartDetails details) {
    if (HardwareKeyboard.instance.isShiftPressed) {
      _rangeStart(details);
      return;
    }
    _scrubbing = true;
    if (_studio.playing) _studio.togglePlay();
    _rangeFrom = details.globalPosition;
    _studio.cancelGesture = _stopScrub;
  }

  void _scrub() {
    final box = _surface.currentContext?.findRenderObject() as RenderBox?;
    if (!_scrubbing || box == null) return;
    _studio.seek(
      _time(box.globalToLocal(_rangeAt).dx - _TimelineViewState._labels),
    );
  }

  void _rulerUpdate(DragUpdateDetails details) {
    if (!_scrubbing) return _rangeUpdate(details);
    _rangeAt = details.globalPosition;
    _scrub();
    _edge(_rangeAt, _rangeAt - _rangeFrom, _scrub);
  }

  void _rangeStart(DragStartDetails details) {
    _rangeBefore = _studio.range;
    _rangeLoop = _studio.looping;
    _rangePlaying = _studio.playing;
    _rangePlayhead = _studio.playhead;
    _rangeView = (fitted: _fitted, zoomed: _zoomed, scroll: _scroll);
    _rangeFrom = details.globalPosition;
    _rangeMoved = false;
    _anchor = _time(details.localPosition.dx);
    _fitted = false;
    _zoomed = false;
    _studio.cancelGesture = _rangeCancel;
  }

  /// Starts a range at the pointer, anywhere on the tracks.
  void _rangeDrag(DragStartDetails details) {
    _rangeStart(details);
    final at = _time(
      max(0, details.localPosition.dx - _TimelineViewState._labels),
    );
    _anchor = at.isNegative ? Duration.zero : at;
  }

  void _rangeUpdate(DragUpdateDetails details) {
    if (_anchor == null) return;
    _rangeAt = details.globalPosition;
    _rangeSelect();
    _edge(_rangeAt, _rangeAt - _rangeFrom, _rangeSelect);
  }

  void _rangeSelect() {
    final anchor = _anchor;
    final box = _surface.currentContext?.findRenderObject() as RenderBox?;
    if (anchor == null || box == null) return;
    _rangeMoved = true;
    final at = _time(
      box.globalToLocal(_rangeAt).dx - _TimelineViewState._labels - _grabOffset,
    );
    final frame = 1.frames;
    final limit = (_adjustStart ?? false) ? anchor - frame : anchor + frame;
    _studio.selectRange(anchor, switch (_adjustStart) {
      true when at > limit => limit,
      false when at < limit => limit,
      _ => at,
    }, glances: true);
  }

  void _rangeEnd() {
    if (_rangeMoved) _studio.turnToRange();
    _rangeStop();
  }

  void _rangeStop() {
    _studio.endGlance();
    _adjustStart = null;
    _grabOffset = 0;
    _anchor = null;
    _edge(null);
    if (_studio.cancelGesture == _rangeCancel) _studio.cancelGesture = null;
  }

  /// Moves or zooms by [delta], how far the content scrolls, as the keys
  /// held say. Returns whether a key decided it.
  bool _scrollByKeys(Offset at, Offset delta) {
    final along = delta.dy != 0 ? delta.dy : delta.dx;
    if (_TimelineViewState._zoomKey) {
      _navigate(at.dx, factor: pow(1.002, -along).toDouble());
      return true;
    }
    if (HardwareKeyboard.instance.isAltPressed) {
      final track = _trackAt(at);
      if (track != null) _grow(track, exp(-along * .004), at.dy);
      return true;
    }
    if (HardwareKeyboard.instance.isShiftPressed) {
      _navigate(at.dx, pan: delta.dx != 0 ? delta.dx : delta.dy);
      return true;
    }
    return false;
  }

  void _wheel(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final delta = event.scrollDelta;
    if (_scrollByKeys(event.localPosition, delta)) return;
    if (_scrolls == null || event.timeStamp - _scrolledAt > 160.ms) {
      _scrolls = delta.dx.abs() > delta.dy.abs()
          ? _Scrolls.time
          : _Scrolls.tracks;
    }
    _scrolledAt = event.timeStamp;
    if (_scrolls == _Scrolls.time) {
      _navigate(event.localPosition.dx, pan: delta.dx);
    } else {
      _scrollRows(delta.dy);
    }
  }

  void _trackpad(PointerPanZoomUpdateEvent event) {
    final delta = -event.panDelta;
    final factor = event.scale / _gestureScale;
    _gestureScale = event.scale;
    if ((event.scale - 1).abs() > .03) _scrolls = _Scrolls.zoom;
    if (_scrolls != _Scrolls.zoom &&
        _scrollByKeys(event.localPosition, delta)) {
      return;
    }
    if (_scrolls == null && delta.distance >= 1) {
      _scrolls = delta.dx.abs() > delta.dy.abs()
          ? _Scrolls.time
          : _Scrolls.tracks;
    }
    switch (_scrolls) {
      case null:
        return;
      case _Scrolls.tracks:
        _scrollRows(delta.dy);
      case _Scrolls.time:
        _navigate(event.localPosition.dx, pan: delta.dx);
      case _Scrolls.zoom:
        _navigate(event.localPosition.dx, factor: factor, pan: delta.dx);
    }
  }

  void _indicate(_Landing? next) {
    if (_ghost != next && mounted) _redraw(() => _ghost = next);
  }

  _Track _lane(StudioTarget ref) {
    if (ref.audio case final audio?) {
      return _Track.values.firstWhere((tr) => tr.clips.contains(audio));
    }
    return ref.stage ? _Track.stages : _Track.beats;
  }

  void _drop(PlacedClip placed, Offset? global, bool end) {
    if (global == null) {
      final target = _hover;
      _redraw(() {
        _hover = null;
        _pointer = null;
      });
      if (end && target != null) _studio.attach(target);
      return;
    }
    final box = _surface.currentContext!.findRenderObject()! as RenderBox;
    final point = box.globalToLocal(global);
    final track = _trackAt(point);
    final x = point.dx - _TimelineViewState._labels;
    StudioTarget? target;
    var best = 12.0;
    for (final ref in _studio.targets(placed.clip)) {
      if (ref.key == StudioClip.fixed || track != _lane(ref)) continue;
      if (track == _Track.beats) {
        final band = _cueBand(_Track.beats, ref.key);
        if (point.dy < band.top || point.dy >= band.bottom) continue;
      }
      final distance = (_x(ref.at) - x).abs();
      if (distance < best) {
        best = distance;
        target = ref;
      } else if (target == null &&
          ref.end != null &&
          x >= _x(ref.at) &&
          x < _x(ref.end!)) {
        target = ref;
      }
    }
    _redraw(() {
      _hover = target;
      _pointer = point;
    });
  }

  Duration _move(PlacedClip p, double dx, {Set<String>? among}) {
    final lands = _snap(p.lands + _span(dx), except: among ?? {p.clip.id});
    return (lands.isNegative ? Duration.zero : lands) - p.at;
  }

  /// How a drag of [grabbed], one of the selected clips, moves them all: the
  /// one that is held snaps, to none of the others.
  List<RowEdit> Function(double)? _together(PlacedClip grabbed) {
    if (_studio.selected is! SelectedClips ||
        !_studio.isSelected(SelectedClip(grabbed.clip.id))) {
      return null;
    }
    final clips = _studio.placements;
    final among = {for (final p in clips) p.clip.id};
    return (dx) => _studio.movedTogether(
      clips,
      _move(grabbed, dx, among: among) - (grabbed.lands - grabbed.at),
    );
  }

  /// The box in the tracks' own space.
  Rect? get _boxed => switch ((_box, _surface.currentContext)) {
    (final box?, final context?) => Rect.fromPoints(
      box.from - Offset(_scroll, _rowScroll),
      (context.findRenderObject()! as RenderBox).globalToLocal(_boxAt),
    ),
    _ => null,
  };

  void _boxStart(DragStartDetails details) {
    if (!_addsToSelection) return;
    final box = _surface.currentContext!.findRenderObject()! as RenderBox;
    _boxFrom = details.globalPosition;
    _boxAt = _boxFrom;
    _box = (
      from: box.globalToLocal(_boxFrom) + Offset(_scroll, _rowScroll),
      had: _studio.placements,
    );
    _studio.cancelGesture = _boxCancel;
  }

  void _boxUpdate(DragUpdateDetails details) {
    if (_box == null) {
      _navigate(_TimelineViewState._labels, pan: -details.delta.dx);
      _scrollRows(-details.delta.dy);
      return;
    }
    _boxAt = details.globalPosition;
    _boxSelect();
    _edge(_boxAt, _boxAt - _boxFrom, _boxSelect);
  }

  void _boxSelect() {
    final rect = _boxed;
    if (rect == null) return;
    _redraw(() {});
    _studio.selectPlacements([..._box!.had, ..._clipsIn(rect)]);
  }

  /// The clips that [rect] touches where they are in sight.
  Iterable<PlacedClip> _clipsIn(Rect rect) sync* {
    for (final track in _Track.values) {
      if (track.clips.isEmpty) continue;
      final seen = _inSight(track).intersect(rect);
      if (seen.width <= 0 || seen.height <= 0) continue;
      final height = _rowHeight(track);
      for (final (placed, row) in _layoutOf(track).items) {
        final top =
            _bands[track]!.top + row * (height + _TimelineViewState._rowGap);
        final left = _TimelineViewState._labels + _x(placed.start);
        final right = max(
          left + 3,
          _TimelineViewState._labels + _x(placed.end),
        );
        if (Rect.fromLTRB(left, top, right, top + height).overlaps(seen)) {
          yield placed;
        }
      }
    }
  }

  void _boxEnd() {
    if (_box == null) return;
    _edge(null);
    if (_studio.cancelGesture == _boxCancel) _studio.cancelGesture = null;
    if (mounted) _redraw(() => _box = null);
  }
}
