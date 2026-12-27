import "dart:async";
import "dart:math";

import "package:desktop_drop/desktop_drop.dart";
import "package:flutter/foundation.dart";
import "package:flutter/gestures.dart";
import "package:flutter/rendering.dart";
import "package:flutter/scheduler.dart";
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/code_sound.dart";
import "package:presentor_launcher/src/studio/studio_audio_lane.dart";
import "package:presentor_launcher/src/studio/studio_clip_menu.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_selection.dart";
import "package:presentor_launcher/src/studio/studio_sound_chooser.dart";
import "package:presentor_launcher/src/studio/studio_time.dart";
import "package:presentor_launcher/src/studio/studio_watch.dart";
import "package:presentor_launcher/src/studio/studio_wave_painter.dart";

part "studio_drop.dart";
part "studio_timeline_blocks.dart";
part "studio_transport.dart";
part "studio_waveform.dart";

const _dragDevices = {
  PointerDeviceKind.mouse,
  PointerDeviceKind.touch,
  PointerDeviceKind.stylus,
  PointerDeviceKind.invertedStylus,
};

/// The tracks of the timeline, each with the height one of its rows starts
/// at.
enum _Track {
  notes("Notes", 20),
  stages("Stages", 26),
  beats("Beats", 22),
  voice("Voice", 58, {
    ClipTrack.voice,
    ClipTrack.narration,
  }, "What you say: record it on a stage, or drop a recording here"),
  sounds("Sounds", 54, {
    ClipTrack.sound,
    ClipTrack.pick,
  }, "Effects on a beat or a stage: drop one here"),
  music("Music", 50, {
    ClipTrack.music,
  }, "Music under the talk: drop a piece here");

  const _Track(
    this.label,
    this.height, [
    this.clips = const {},
    this.purpose = "",
  ]);

  final String label;
  final double height;

  /// The clip tracks whose clips it shows.
  final Set<ClipTrack> clips;

  /// What it is for, said while it is empty.
  final String purpose;

  /// Whether it stays below the ruler while the tracks under it scroll.
  bool get pinned => clips.isEmpty;
}

/// What the fingers or the wheel do until they rest: move along the time,
/// along the tracks, or zoom.
enum _Scrolls { time, tracks, zoom }

class _LaneLabel extends StatelessWidget {
  const _LaneLabel(this.studio, this.track);

  final StudioController studio;
  final _Track track;

  Future<void> _menu(
    BuildContext context,
    Offset point,
    StudioAudioLane lane,
  ) async {
    final box = Overlay.of(context).context.findRenderObject()! as RenderBox;
    final action = await showMenu<VoidCallback>(
      context: context,
      color: const Color(0xFF22262F),
      position: RelativeRect.fromRect(
        box.globalToLocal(point) & Size.zero,
        Offset.zero & box.size,
      ),
      items: [
        for (final (label, run) in <(String, VoidCallback)>[
          (
            studio.soloLane == lane ? "Stop solo" : "Solo ${track.label}",
            () => studio.toggleMonitor(lane, solo: true),
          ),
          if (studio.soloLane != lane)
            (
              studio.monitors(lane)
                  ? "Mute ${track.label}"
                  : "Unmute ${track.label}",
              () => studio.toggleMonitor(lane),
            ),
          ("Hear all tracks", studio.resetMonitor),
        ])
          PopupMenuItem(
            value: run,
            height: 34,
            child: Text(label, style: 13.0.chrome()),
          ),
      ],
    );
    if (context.mounted) action?.call();
  }

  @override
  Widget build(BuildContext context) {
    final label = Text(track.label, style: 12.0.chrome(color: track.tint));
    if (track.clips.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(left: 12),
        child: Align(alignment: Alignment.centerLeft, child: label),
      );
    }
    final lane = StudioAudioLane.of(track.clips.first);
    final heard = studio.monitors(lane);
    final solo = studio.soloLane == lane;
    final modifier = Theme.of(context).platform == TargetPlatform.macOS
        ? "Option"
        : "Alt";
    return Tooltip(
      message: solo
          ? "Stop solo"
          : "${heard ? "Mute" : "Unmute"} ${track.label} in preview · $modifier + click to solo",
      child: InkWell(
        key: ValueKey("monitor:${track.label}"),
        onSecondaryTapDown: (details) =>
            unawaited(_menu(context, details.globalPosition, lane)),
        onTap: () => studio.toggleMonitor(
          lane,
          solo: HardwareKeyboard.instance.isAltPressed,
        ),
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.only(left: 12, right: 7),
          child: Row(
            children: [
              Expanded(child: label),
              Icon(
                solo
                    ? Icons.headphones_rounded
                    : heard
                    ? Icons.volume_up_rounded
                    : Icons.volume_off_rounded,
                size: 14,
                color: solo || !heard
                    ? track.tint
                    : ChromeColors.muted.withValues(alpha: .65),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LinkLine extends CustomPainter {
  const _LinkLine(this.from, this.to);
  final Offset from;
  final Offset to;
  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = const Color(0xB0FFBF78)
      ..strokeWidth = 1;
    canvas
      ..drawLine(from, Offset(from.dx, to.dy), line)
      ..drawLine(Offset(from.dx, to.dy), to, line)
      ..drawLine(Offset(from.dx, to.dy - 4), Offset(from.dx, to.dy + 4), line)
      ..drawPath(
        Path()
          ..moveTo(from.dx - 4, from.dy)
          ..lineTo(from.dx, from.dy - 4)
          ..lineTo(from.dx + 4, from.dy)
          ..lineTo(from.dx, from.dy + 4)
          ..close(),
        line..color = const Color(0xFFFFBF78),
      );
  }

  @override
  bool shouldRepaint(_LinkLine oldDelegate) =>
      from != oldDelegate.from || to != oldDelegate.to;
}

/// The continuous talk timeline with playback controls above the tracks.
class StudioTimelineView extends StatefulWidget {
  /// Keeps playback available even when the tracks are hidden.
  const StudioTimelineView({
    super.key,
    required this.studio,
    required this.height,
    required this.clockFocus,
    required this.visible,
  });

  /// Requests precise time entry from the keyboard.
  final FocusNode clockFocus;

  /// Height of the track area when expanded.
  final double height;

  /// Whether the tracks are expanded.
  final bool visible;

  /// The single playback clock and edit session for this talk.
  final StudioController studio;

  /// Where on the screen the part from [start] to [end] is on the timeline
  /// with [key], or null while it is hidden.
  static Offset? pointAt(GlobalKey key, Duration start, Duration end) =>
      switch (key.currentState) {
        final _TimelineViewState view => view.pointAt(start, end),
        _ => null,
      };

  @override
  State<StudioTimelineView> createState() => _TimelineViewState();
}

/// The rows of a track: its clips and the sounds that have nothing to play,
/// each with the row it is on.
typedef _RowLayout = ({
  int count,
  List<(PlacedClip, int)> items,
  List<(SilentHit, int)> silent,
  List<(CodeSound, int)> code,
});

class _TimelineViewState extends State<StudioTimelineView>
    with SingleTickerProviderStateMixin {
  static const _labels = 84.0;
  static const _ruler = 34.0;
  static const _gap = 4.0;
  static const _rowGap = 3.0;
  Duration? _anchor;
  Duration? _lastPlayhead;
  bool _fitted = false;
  bool _zoomed = false;
  bool _manualPan = false;

  void _fit({bool range = false}) {
    setState(() {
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

  double _perSecond = 80;
  double _scroll = 0;
  double _width = 0;
  final _source = GlobalKey<_SourceViewState>();

  void _zoom(double factor) {
    if (_studio.waveform != null) {
      _source.currentState?._zoom(factor);
      return;
    }
    final head = _x(_studio.playhead);
    _navigate(
      _labels + (head >= 0 && head <= _width ? head : _width / 2),
      factor: factor,
    );
  }

  StudioController get _studio => widget.studio;

  /// Where on the screen the part from [start] to [end] is, or as much of it
  /// as is in sight: the middle of it at the top of the ruler. Null while
  /// the timeline is hidden.
  Offset? pointAt(Duration start, Duration end) {
    final box = _surface.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    final left = _x(start).clamp(0.0, _width);
    final right = _x(end).clamp(0.0, _width);
    return box.localToGlobal(Offset(_labels + (left + right) / 2, 0));
  }

  double _x(Duration time) =>
      time.inMicroseconds / 1000000 * _perSecond - _scroll;

  Duration _time(double x) => ((x + _scroll) / _perSecond).seconds;

  double _wide(Duration length) => length.inMicroseconds / 1000000 * _perSecond;

  Duration _span(double dx) => (dx / _perSecond).seconds;

  void _follow() {
    final x = _x(_studio.playhead);
    if (x >= 0 && x <= _width) return;
    _scroll = max(0, _scroll + x - _width * 0.2);
  }

  static const _edgeZone = 32.0;
  static const _edgeRows = 20.0;
  static const _edgeSlop = 8.0;
  static const _edgeSpeed = 600.0;
  Ticker? _edgeTicker;
  Duration _edgeLast = Duration.zero;
  double _edgeRate = 0;
  double _edgeRowRate = 0;
  double? _edgeLimit;
  VoidCallback? _edgeReplay;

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
        (by == null || by.dy.abs() >= 2 * _edgeSlop)) {
      final fromTop = point.dy - _pinnedEnd - _edgeRows;
      final fromBottom = point.dy - box.size.height + _edgeRows;
      if (fromTop < 0 && (by == null || by.dy < 0)) rowDepth = fromTop;
      if (fromBottom > 0 && (by == null || by.dy > 0)) rowDepth = fromBottom;
    }
    if (point != null &&
        box != null &&
        (by == null ||
            (by.dx.abs() >= _edgeSlop && by.dx.abs() > by.dy.abs()))) {
      final x = point.dx - _labels;
      final inside = point.dy >= 0 && point.dy <= box.size.height;
      if (inside && (by == null || by.dx < 0) && x < _edgeZone) {
        depth = x - _edgeZone;
      }
      if (inside && (by == null || by.dx > 0) && x > _width - _edgeZone) {
        depth = x - (_width - _edgeZone);
      }
    }
    if (global == null) _edgeLimit = null;
    _edgeRate =
        depth.clamp(-3 * _edgeZone, 3 * _edgeZone) / _edgeZone * _edgeSpeed;
    _edgeRowRate = rowDepth / _edgeRows * _edgeSpeed / 2;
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
    setState(() {
      if (next != _scroll) {
        _fitted = false;
        _zoomed = false;
      }
      _scroll = next;
      _rowScroll = row;
    });
    _edgeReplay?.call();
  }

  ({Duration start, Duration end})? _rangeBefore;
  bool _rangeLoop = false;
  bool _rangePlaying = false;
  Duration _rangePlayhead = Duration.zero;
  ({bool fitted, bool zoomed, double scroll}) _rangeView = (
    fitted: false,
    zoomed: false,
    scroll: 0,
  );
  Offset _rangeFrom = Offset.zero;
  Offset _rangeAt = Offset.zero;
  bool _rangeMoved = false;

  bool? _adjustStart;
  double _grabOffset = 0;

  Widget _handle(Duration edge, Duration opposite, {required bool start}) {
    final x = _x(edge);
    final narrow = (x - _x(opposite)).abs() < 28;
    final inset = narrow ? (start ? 14.0 : 0.0) : (start ? 0.0 : 14.0);
    return Positioned(
      key: ValueKey(start ? "range_start" : "range_end"),
      left: _labels + x - inset,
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

  bool _scrubbing = false;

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
    _studio.seek(_time(box.globalToLocal(_rangeAt).dx - _labels));
  }

  void _rulerUpdate(DragUpdateDetails details) {
    if (!_scrubbing) return _rangeUpdate(details);
    _rangeAt = details.globalPosition;
    _scrub();
    _edge(_rangeAt, _rangeAt - _rangeFrom, _scrub);
  }

  void _stopScrub() {
    _scrubbing = false;
    _edge(null);
    if (_studio.cancelGesture == _stopScrub) _studio.cancelGesture = null;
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
    final at = _time(max(0, details.localPosition.dx - _labels));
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
    final at = _time(box.globalToLocal(_rangeAt).dx - _labels - _grabOffset);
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

  void _rangeCancel() {
    if (_anchor == null) return;
    _rangeStop();
    if (!_rangeMoved) return;
    _studio.restoreRange(
      _rangeBefore,
      _rangePlayhead,
      loop: _rangeLoop,
      play: _rangePlaying,
    );
    if (!mounted) return;
    setState(() {
      _fitted = _rangeView.fitted;
      _zoomed = _rangeView.zoomed && _rangeBefore != null;
      _scroll = _rangeView.scroll;
    });
  }

  @override
  void dispose() {
    if (_studio.cancelGesture == _rangeCancel) _studio.cancelGesture = null;
    if (_studio.cancelGesture == _stopScrub) _studio.cancelGesture = null;
    if (_studio.cancelGesture == _boxCancel) _studio.cancelGesture = null;
    _edgeTicker?.dispose();
    _edgeTicker = null;
    _beatRows.dispose();
    super.dispose();
  }

  double _gestureScale = 1;

  void _navigate(double x, {double factor = 1, double pan = 0}) {
    setState(() {
      _fitted = false;
      _zoomed = false;
      _manualPan = _studio.playing;
      final pivot = max(0.0, x - _labels);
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

  final _heights = <_Track, double>{};

  /// How many rows of beats show, part of one while they open or close.
  late final _beatRows = AnimationController.unbounded(vsync: this, value: 1)
    ..addListener(() => setState(() {}));
  int _beatRowsTo = 1;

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
        beat.key: _freeRow(ends, beat.start - beat.wait, beat.end),
    };
  }

  StudioTimeline? _beatTimeline;
  Map<String, int> _beatRowsByKey = const {};

  /// Where the stage or beat [key] names, or a mark of it, lies in the
  /// tracks' own space.
  Rect _cueBand(_Track track, String key) {
    final band = _inSight(track);
    if (track != _Track.beats) return band;
    final row = _beatRowOf[key.split("@").first] ?? 0;
    final height = _rowHeight(track);
    return Rect.fromLTWH(
      band.left,
      band.top + row * (height + _rowGap),
      band.width,
      height + _gap,
    );
  }

  double _rowScroll = 0;
  double _mostRowScroll = 0;
  double _pinnedEnd = 0;
  double _panel = 0;
  StudioItem? _revealed;

  /// Whether [track] is there: the notes only once there are any.
  bool _shows(_Track track) =>
      track != _Track.notes || _studio.notes.isNotEmpty;

  /// The least width of a note, so its number fits.
  static const _noteWidth = 30.0;

  /// The most room the words of a note on a moment take beside it.
  static const _noteRoom = 200.0;

  /// The notes on each row, none over another.
  var _noteRows = const <List<PlacedNote>>[];

  void _packNotes() {
    final ends = <Duration>[];
    final rows = <List<PlacedNote>>[];
    for (final placed in _studio.notes) {
      final least = placed.start + _span(_noteWidth + 2);
      final row = _freeRow(
        ends,
        placed.start,
        placed.end > least ? placed.end : least,
      );
      if (row == rows.length) rows.add([]);
      rows[row].add(placed);
    }
    _noteRows = rows;
  }

  /// How tall one row of [track] is, which the presenter may change.
  double _rowHeight(_Track track) => _heights[track] ?? track.height;

  /// How tall [track] is with a row for each of its clips that overlap.
  double _trackHeight(_Track track) {
    final rows = switch (track) {
      _Track.notes => max(1, _noteRows.length),
      _Track.stages => 1,
      _Track.beats => _beatRows.value,
      _ => max(1, _layoutOf(track).count),
    };
    return rows * _rowHeight(track) + (rows - 1) * _rowGap;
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
      band.top + row * (height + _rowGap),
      band.width,
      height,
    );
  }

  /// The track at [point], where the pinned ones cover those that scroll.
  _Track? _trackAt(Offset point) {
    if (point.dy < _ruler) return null;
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
    var top = _ruler;
    _packNotes();
    for (final track in _Track.values) {
      final height = _shows(track) ? _trackHeight(track) + _gap : 0.0;
      _bands[track] = Rect.fromLTWH(_labels, top, _width, height);
      top += height;
      if (track.pinned) _pinnedEnd = top;
    }
    _mostRowScroll = max(0, top - _gap - panel);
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
        : row.bottom + _gap - _panel;
    _rowScroll = (_rowScroll + by).clamp(0, _mostRowScroll).toDouble();
  }

  void _scrollRows(double by) {
    if (by == 0) return;
    setState(
      () => _rowScroll = (_rowScroll + by).clamp(0, _mostRowScroll).toDouble(),
    );
  }

  /// Makes the rows of the track at [y] taller by [factor], and keeps what
  /// is at [y] in its place.
  void _grow(_Track track, double factor, double y) {
    final band = _bands[track]!;
    final before = _trackHeight(track);
    final inside = ((y - band.top) / before).clamp(0.0, 1.0);
    setState(() {
      _heights[track] = (_rowHeight(track) * factor).clamp(
        track.height * .6,
        track.height * 4,
      );
      if (track.pinned) return;
      _rowScroll = max(0, _rowScroll + inside * (_trackHeight(track) - before));
    });
  }

  _Scrolls? _scrolls;
  Duration _scrolledAt = Duration.zero;

  static bool get _zoomKey =>
      HardwareKeyboard.instance.isMetaPressed ||
      HardwareKeyboard.instance.isControlPressed;

  /// Moves or zooms by [delta], how far the content scrolls, as the keys
  /// held say. Returns whether a key decided it.
  bool _scrollByKeys(Offset at, Offset delta) {
    final along = delta.dy != 0 ? delta.dy : delta.dx;
    if (_zoomKey) {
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

  /// Gives the keys to the studio around the timeline, away from a sound list
  /// or text field that had them.
  void _takeKeys() =>
      Focus.maybeOf(context, createDependency: false)?.requestFocus();

  @override
  Widget build(BuildContext context) {
    if (_studio.range == null) _zoomed = false;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StudioWatch(
          shows: (
            _studio,
            (_studio.playhead, _studio.waveform, _studio.range),
            (_studio.playing, _studio.preparingAudio, _studio.listening),
            (_studio.looping, _studio.snapping),
            (_zoomed, widget.visible, widget.clockFocus),
          ),
          builder: () => _Transport(
            clockFocus: widget.clockFocus,
            studio: _studio,
            zoomed: _zoomed,
            visible: widget.visible,
            onZoom: _zoom,
            onFit: _studio.waveform == null
                ? _fit
                : () => _source.currentState?._fit(),
            onRange: () => _fit(range: true),
          ),
        ),
        if (widget.visible || _studio.waveform != null)
          SizedBox(
            height: widget.height,
            child: Listener(
              onPointerDown: (_) => _takeKeys(),
              child: switch (_studio.waveform) {
                final p? => _SourceView(
                  key: _source,
                  studio: _studio,
                  placed: p,
                  peaks: _studio.waveformPeaks(p),
                ),
                null => _acceptAudio(_tracks()),
              },
            ),
          ),
      ],
    );
  }

  _Landing? _ghost;

  void _indicate(_Landing? next) {
    if (_ghost != next && mounted) setState(() => _ghost = next);
  }

  final _surface = GlobalKey();
  final _bands = <_Track, Rect>{};
  StudioTarget? _hover;
  Offset? _pointer;

  _Track _lane(StudioTarget ref) {
    if (ref.audio case final audio?) {
      return _Track.values.firstWhere((tr) => tr.clips.contains(audio));
    }
    return ref.stage ? _Track.stages : _Track.beats;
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
          left: _labels + x,
          top: band.top,
          width: max(1, _x(ref.end!) - x),
          height: max(0, band.height - _gap),
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: const Color(0xFFFFBF78), width: 2),
              ),
            ),
          ),
        );
      }
      yield Positioned(
        left: _labels + x - 3,
        top: band.bottom - 10,
        child: IgnorePointer(
          child: Transform.rotate(
            angle: pi / 4,
            child: ColoredBox(
              color: chosen ? const Color(0xFFFFBF78) : const Color(0xFFDDD6FF),
              child: const SizedBox.square(dimension: 7),
            ),
          ),
        ),
      );
    }
  }

  /// Whether [global] lies on the stages or beats, which hold no clips, so a
  /// clip dragged there can only mean to follow one of them.
  bool _overCues(Offset global) {
    final box = _surface.currentContext?.findRenderObject() as RenderBox?;
    final track = box == null ? null : _trackAt(box.globalToLocal(global));
    return track == _Track.stages || track == _Track.beats;
  }

  void _drop(PlacedClip placed, Offset? global, bool end) {
    if (global == null) {
      final target = _hover;
      setState(() {
        _hover = null;
        _pointer = null;
      });
      if (end && target != null) _studio.attach(target);
      return;
    }
    final box = _surface.currentContext!.findRenderObject()! as RenderBox;
    final point = box.globalToLocal(global);
    final track = _trackAt(point);
    final x = point.dx - _labels;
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
    setState(() {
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

  /// Where a box over the tracks started, in the time and the rows scrolled
  /// so far, and what was selected before it.
  ({Offset from, List<PlacedClip> had})? _box;
  Offset _boxFrom = Offset.zero;
  Offset _boxAt = Offset.zero;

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
      _navigate(_labels, pan: -details.delta.dx);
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
    setState(() {});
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
        final top = _bands[track]!.top + row * (height + _rowGap);
        final left = _labels + _x(placed.start);
        final right = max(left + 3, _labels + _x(placed.end));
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
    if (mounted) setState(() => _box = null);
  }

  void _boxCancel() {
    final had = _box?.had;
    if (had == null) return;
    _boxEnd();
    _studio.selectPlacements(had);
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

  Widget _tracks() {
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
          _width = constraints.maxWidth - _labels;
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
            final to = src.top <= row.top ? row.top : row.bottom - _gap;
            rows.add(
              Positioned(
                left: _labels,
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
                    left: _labels,
                    right: 0,
                    top: 0,
                    height: _ruler,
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
                    left: _labels,
                    top: _ruler,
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
                      left: _labels + _x(r.start).clamp(0.0, _width),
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
                      left: _labels + playhead - 7,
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
                                height: _ruler,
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
                            style: 12.0.chrome(color: const Color(0xFFFFBF78)),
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
    final height = band.height - _gap;
    final heard =
        track.pinned || _studio.monitors(StudioAudioLane.of(track.clips.first));
    final tall = min(height, 40.0);
    return [
      Positioned(
        left: 0,
        top: band.top < 0 ? min(0, band.top + height - tall) : band.top,
        width: _labels,
        height: tall,
        child: StudioWatch(
          shows: (_studio, track, heard, _studio.soloLane),
          builder: () => _LaneLabel(_studio, track),
        ),
      ),
      Positioned(
        left: _labels,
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
                      if (seen(placed.start, placed.end + _span(_noteRoom)) ||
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
                _ => _audioBlocks(track, seen),
              },
            ),
          ),
        ),
      ),
      Positioned(
        left: 0,
        top: band.bottom - _gap - 3,
        width: _labels,
        height: _gap + 5,
        child: _RowGrip(
          key: ValueKey("grow:${track.label}"),
          onDrag: (dy) =>
              _grow(track, 1 + dy / _trackHeight(track), _bands[track]!.top),
          onReset: () => setState(() => _heights.remove(track)),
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
    final least = max(_noteWidth, _wide(placed.end - placed.start));
    final room = next == null
        ? _noteRoom
        : min(_noteRoom, _x(next.start) - left - 3);
    final part = note.length != null;
    final width = part ? least : max(least, room);
    final top = row * (_rowHeight(_Track.notes) + _rowGap);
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
      _beatRowOf[beat.key]! * (_rowHeight(_Track.beats) + _rowGap);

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
    final step = _rowHeight(track) + _rowGap;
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
        if (seen(hit.at, hit.at + _silentLength))
          _silentBlock(hit, row * step, (layout.count - 1 - row) * step),
      for (final item in layout.items)
        if (chosen(item)) block(item),
    ];
  }

  /// How long a sound that has nothing to play is drawn.
  static final _silentLength = 600.ms;

  Widget _silentBlock(SilentHit hit, double top, double bottom) {
    final width = max(12.0, _wide(_silentLength));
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

  _RowLayout _layoutOf(_Track track) {
    if (!identical(_packedTimeline, _studio.timeline)) {
      _packedTimeline = _studio.timeline;
      _packed.clear();
    }
    return _packed.putIfAbsent(track, () => _pack(track));
  }

  StudioTimeline? _packedTimeline;
  final _packed = <_Track, _RowLayout>{};

  /// The first row that is free at [start], taken until [end]. [ends] holds
  /// when each row is free again.
  static int _freeRow(List<Duration> ends, Duration start, Duration end) {
    final free = ends.indexWhere((taken) => taken <= start);
    if (free < 0) {
      ends.add(end);
      return ends.length - 1;
    }
    ends[free] = end;
    return free;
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
            end: hit.at + _silentLength,
            put: (row) => silent.add((hit, row)),
          ),
    ];
    mergeSort(blocks, compare: (a, b) => a.start.compareTo(b.start));
    final ends = <Duration>[];
    for (final (:start, :end, :put) in blocks) {
      put(_freeRow(ends, start, end));
    }
    return (count: ends.length, items: items, silent: silent, code: code);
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

/// Drags out a range with the right mouse button. It takes over only once
/// the pointer clearly moved, so a right click still opens a menu.
class _RangeDrag extends HorizontalDragGestureRecognizer {
  _RangeDrag()
    : super(
        supportedDevices: _dragDevices,
        allowedButtonsFilter: (buttons) => buttons == kSecondaryButton,
      );

  static const _slop = 4.0;

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) => globalDistanceMoved.abs() > _slop;
}

/// The bottom of a track's label, dragged to make its rows taller; a double
/// tap puts them back.
class _RowGrip extends StatelessWidget {
  const _RowGrip({required this.onDrag, required this.onReset, super.key});

  final ValueChanged<double> onDrag;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.resizeUpDown,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      supportedDevices: _dragDevices,
      dragStartBehavior: DragStartBehavior.down,
      onVerticalDragUpdate: (details) => onDrag(details.delta.dy),
      onDoubleTap: onReset,
      child: const Center(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: ChromeColors.line,
            borderRadius: BorderRadius.all(Radius.circular(1)),
          ),
          child: SizedBox(width: 22, height: 2),
        ),
      ),
    ),
  );
}

class _RulerPainter extends CustomPainter {
  const _RulerPainter({
    required this.perSecond,
    required this.scroll,
    this.end,
  });

  final double? end;

  final double perSecond;
  final double scroll;

  @override
  void paint(Canvas canvas, Size size) {
    final step = [
      0.001,
      0.005,
      0.01,
      0.05,
      0.1,
      0.5,
      1,
      5,
      10,
      30,
      60,
      300,
    ].firstWhere((seconds) => seconds * perSecond >= 60, orElse: () => 600);
    final line = Paint()..color = ChromeColors.line;
    canvas.drawLine(
      Offset(0, size.height - 1),
      Offset(size.width, size.height - 1),
      line,
    );
    final first = max(0, (scroll / perSecond / step).floor());
    for (var index = first; ; index++) {
      final seconds = index * step;
      final x = seconds * perSecond - scroll;
      if (x > size.width || (end != null && seconds > end!)) break;
      for (var tick = 1; tick < 5; tick++) {
        if (end != null && seconds + step * tick / 5 > end!) break;
        final minor = x + step * perSecond * tick / 5;
        canvas.drawLine(
          Offset(minor, size.height - 4),
          Offset(minor, size.height),
          line,
        );
      }
      canvas.drawLine(Offset(x, size.height - 8), Offset(x, size.height), line);
      if (x < 0 || x + (step >= 1 ? 34 : 56) > size.width) continue;
      TextPainter(
          text: TextSpan(
            text: step >= 1
                ? studioTime(seconds.seconds).split(".").first
                : studioTime(seconds.seconds),
            style: 10.0.chrome(color: ChromeColors.muted),
          ),
          textDirection: TextDirection.ltr,
        )
        ..layout()
        ..paint(canvas, Offset(x + 3, 9))
        ..dispose();
    }
  }

  @override
  bool shouldRepaint(_RulerPainter oldDelegate) =>
      oldDelegate.perSecond != perSecond ||
      oldDelegate.scroll != scroll ||
      oldDelegate.end != end;
}
