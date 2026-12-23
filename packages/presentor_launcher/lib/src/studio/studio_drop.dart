part of "studio_timeline_view.dart";

typedef _Landing = ({_Track lane, Duration start, Duration? length});

extension on _Track {
  ClipTrack get destination => switch (this) {
    _Track.voice => ClipTrack.narration,
    _Track.music => ClipTrack.music,
    _Track.sounds => ClipTrack.sound,
    _ => throw StateError("Choose an audio track"),
  };

  Color get tint => switch (this) {
    _Track.voice => const Color(0xFF75DFCA),
    _Track.sounds => const Color(0xFFF5BE83),
    _Track.music => const Color(0xFF98B8FF),
    _Track.notes => NoteLook.open,
    _ => ChromeColors.muted,
  };

  /// What the waves of its clips are drawn with.
  Color get ink => switch (this) {
    _Track.voice => const Color(0xFF57A98F),
    _Track.sounds => const Color(0xFFD9A266),
    _ => const Color(0xFF8EA6EE),
  };

  /// What lies behind the waves of its clips.
  Color get fill => switch (this) {
    _Track.voice => const Color(0xFF1D3A33),
    _Track.sounds => const Color(0xFF3A2F24),
    _ => const Color(0xFF2C3C69),
  };
}

extension _StudioDrop on _TimelineViewState {
  _Landing? _landing(
    Offset global, {
    StudioSound? source,
    PlacedClip? moving,
    double dx = 0,
  }) {
    final box = _surface.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return null;
    final point = box.globalToLocal(global);
    if (point.dx < _TimelineViewState._labels) return null;
    final lane = _trackAt(point);
    if (lane == null || lane.clips.isEmpty) return null;
    if (moving != null) {
      if (lane.clips.contains(moving.clip.track)) return null;
      final start = dx.abs() < 5 ? moving.start : moving.at + _move(moving, dx);
      return (lane: lane, start: start, length: moving.played);
    }
    final marks = source == null ? null : _studio.sourceRange(source);
    final snapped = _snap(_time(point.dx - _TimelineViewState._labels));
    final start = snapped.isNegative ? Duration.zero : snapped;
    return (
      lane: lane,
      start: start,
      length: source == null
          ? null
          : marks != null
          ? marks.end - marks.start
          : lane.destination.trimmed
          ? source.end - source.start
          : source.length,
    );
  }

  bool _cross(PlacedClip placed, Offset? global, double dx, bool commit) {
    if (global != null) {
      final next = _landing(global, moving: placed, dx: dx);
      _indicate(next);
      return next != null;
    }
    final drop = _ghost;
    _indicate(null);
    if (drop == null || !commit) return false;
    _studio.moveTo(
      placed,
      drop.lane.destination,
      offset: drop.start - placed.at,
    );
    return true;
  }

  void _dragSource(Offset? point, [StudioSound? source]) {
    final drop = point == null ? null : _landing(point, source: source);
    _indicate(drop);
    if (drop == null || point == null) {
      _edge(null);
      return;
    }
    _edge(point, null, () => _indicate(_landing(point, source: source)));
  }

  Widget _acceptAudio(Widget child) {
    return DropTarget(
      enable:
          _studio.session.readAudio != null &&
          !_studio.recording &&
          !_studio.importing &&
          (ModalRoute.of(context)?.isCurrent ?? true),
      onDragEntered: (e) => _dragSource(e.globalPosition),
      onDragUpdated: (e) => _dragSource(e.globalPosition),
      onDragExited: (_) => _dragSource(null),
      onDragDone: (e) {
        final drop = _landing(e.globalPosition);
        _dragSource(null);

        unawaited(
          _studio.importAudio(
            e.files.map((file) => file.path),
            track: drop?.lane.destination,
            at: drop?.start,
          ),
        );
      },
      child: DragTarget<StudioSound>(
        onWillAcceptWithDetails: (_) => !_studio.recording,
        onMove: (e) => _dragSource(e.offset, e.data),
        onLeave: (_) => _dragSource(null),
        onAcceptWithDetails: (e) {
          final drop = _landing(e.offset, source: e.data);
          _dragSource(null);
          if (drop != null) {
            _studio.insert(e.data, drop.lane.destination, drop.start);
          }
        },
        builder: (_, _, _) => child,
      ),
    );
  }

  Iterable<Widget> _feedback(_Landing drop) sync* {
    final band = _inSight(drop.lane);
    final x = band.left + _x(drop.start);
    final end = drop.length == null
        ? x + 3
        : band.left + _x(drop.start + drop.length!);
    final color = drop.lane.tint;
    yield Positioned(
      left: max(band.left, x),
      top: band.top,
      width: max(2, min(band.right, end) - max(band.left, x)),
      height: max(1, band.height - _TimelineViewState._gap),
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color.withValues(alpha: .25),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: color, width: 1.5),
          ),
        ),
      ),
    );
    yield Positioned(
      left: x.clamp(band.left, max(band.left, band.right - 158)),
      top: band.top - 27,
      child: IgnorePointer(
        child: Container(
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(5),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Text(
            "${drop.lane.label}  ${studioTime(drop.start)}",
            style: 12.0.chrome(color: const Color(0xFF101217), weight: 650),
          ),
        ),
      ),
    );
  }
}
