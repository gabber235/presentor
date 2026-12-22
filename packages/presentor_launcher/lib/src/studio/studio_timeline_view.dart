import "dart:async";
import "dart:math";

import "package:desktop_drop/desktop_drop.dart";
import "package:flutter/foundation.dart";
import "package:flutter/gestures.dart";
import "package:flutter/scheduler.dart";
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_audio_lane.dart";
import "package:presentor_launcher/src/studio/studio_clip_menu.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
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

/// The tracks of the timeline, each with its height.
enum _Track {
  stages("Stages", 40),
  beats("Beats", 26),
  voice("Voice", 44, {ClipTrack.voice, ClipTrack.narration}),
  sounds("Sounds", 26, {ClipTrack.sound, ClipTrack.pick}),
  music("Music", 26, {ClipTrack.music});

  const _Track(this.label, this.height, [this.clips = const {}]);

  final String label;
  final double height;

  /// The clip tracks whose clips it shows.
  final Set<ClipTrack> clips;
}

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

  @override
  State<StudioTimelineView> createState() => _TimelineViewState();
}

class _TimelineViewState extends State<StudioTimelineView> {
  static const _labels = 84.0;
  static const _ruler = 34.0;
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
  static const _edgeSlop = 8.0;
  static const _edgeSpeed = 600.0;
  Ticker? _edgeTicker;
  Duration _edgeLast = Duration.zero;
  double _edgeRate = 0;
  double? _edgeLimit;
  VoidCallback? _edgeReplay;

  /// Scrolls while a horizontal drag rests near a side of the tracks.
  /// [global] is the pointer and [by] how far it moved since the drag
  /// began; [replay] applies the drag again after each scroll step. A null
  /// [global] ends the scrolling.
  void _edge(Offset? global, [Offset? by, VoidCallback? replay]) {
    final box = global == null
        ? null
        : _surface.currentContext?.findRenderObject() as RenderBox?;
    var depth = 0.0;
    if (global != null &&
        box != null &&
        (by == null ||
            (by.dx.abs() >= _edgeSlop && by.dx.abs() > by.dy.abs()))) {
      final point = box.globalToLocal(global);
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
    _edgeReplay = _edgeRate == 0 ? null : replay;
    final ticker = _edgeTicker;
    if (_edgeRate == 0 || !mounted) {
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
    if (_surface.currentContext == null || next == _scroll) {
      if (seconds > 0) _edgeTicker?.stop();
      return;
    }
    setState(() {
      _fitted = false;
      _zoomed = false;
      _scroll = next;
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
    final frame = Animator.timeOf(1);
    final limit = (_adjustStart ?? false) ? anchor - frame : anchor + frame;
    _studio.selectRange(anchor, switch (_adjustStart) {
      true when at > limit => limit,
      false when at < limit => limit,
      _ => at,
    });
  }

  void _rangeEnd() {
    _adjustStart = null;
    _grabOffset = 0;
    _anchor = null;
    _edge(null);
    if (_studio.cancelGesture == _rangeCancel) _studio.cancelGesture = null;
  }

  void _rangeCancel() {
    if (_anchor == null) return;
    _rangeEnd();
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
    _edgeTicker?.dispose();
    _edgeTicker = null;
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

  void _wheel(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final zoom =
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isControlPressed;
    final delta = event.scrollDelta;
    if (zoom) {
      _navigate(
        event.localPosition.dx,
        factor: pow(1.002, -delta.dy).toDouble(),
      );
      return;
    }
    _navigate(event.localPosition.dx, pan: delta.dx != 0 ? delta.dx : delta.dy);
  }

  void _trackpad(PointerPanZoomUpdateEvent event) {
    final delta = event.panDelta;
    _navigate(
      event.localPosition.dx,
      factor: event.scale / _gestureScale,
      pan: delta.dx != 0 ? -delta.dx : -delta.dy,
    );
    _gestureScale = event.scale;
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
      final band = _bands[_lane(ref)]!;
      final chosen = ref == _hover;
      if (ref.audio != null && !chosen) continue;
      if (x < 0 || x > _width) continue;
      if (chosen && ref.end != null) {
        yield Positioned(
          left: _labels + x,
          top: band.top,
          width: max(1, _x(ref.end!) - x),
          height: band.height - 4,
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
    final track = _bands.entries
        .where((e) => e.value.contains(point))
        .firstOrNull
        ?.key;
    final x = point.dx - _labels;
    StudioTarget? target;
    var best = 12.0;
    for (final ref in _studio.targets(placed.clip)) {
      if (ref.key == StudioClip.fixed || track != _lane(ref)) continue;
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

  Duration _move(PlacedClip p, double dx) {
    final start = _snap(p.start + _span(dx), except: p.clip.id);
    return (start.isNegative ? Duration.zero : start) - p.at;
  }

  Duration _snap(Duration desired, {String? except}) {
    if (!_studio.snapping || HardwareKeyboard.instance.isAltPressed) {
      return desired;
    }
    final independent = except == null
        ? null
        : {
            for (final clip in _studio.layer.clips)
              if (clip.id != except) clip.id: clip,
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
        if (other.clip.id != except &&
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
      onPointerPanZoomStart: (_) => _gestureScale = 1,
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
          final rows = <Widget>[];
          final available = max(
            0.0,
            constraints.maxHeight - _ruler - 4 * _Track.values.length,
          );
          final scale =
              available /
              _Track.values.fold<double>(0, (sum, track) => sum + track.height);
          var top = _ruler;
          for (final track in _Track.values) {
            final height = track.height * scale;
            _bands[track] = Rect.fromLTWH(_labels, top, _width, height + 4);
            rows.add(
              Positioned(
                left: 0,
                top: top,
                width: _labels,
                height: height,
                child: StudioWatch(
                  shows: (
                    _studio,
                    track.clips.isEmpty ||
                        _studio.monitors(StudioAudioLane.of(track.clips.first)),
                    _studio.soloLane,
                  ),
                  builder: () => _LaneLabel(_studio, track),
                ),
              ),
            );
            final items = switch (track) {
              _Track.stages => [
                for (final stage in _studio.timeline.stages)
                  if (seen(stage.start, stage.end) ||
                      _studio.selected == SelectedStage(stage.key))
                    _stageBlock(stage),
              ],
              _Track.beats => [
                for (final stage in _studio.timeline.stages)
                  for (final beat in stage.beats)
                    if (seen(beat.start, beat.end) ||
                        _studio.selected == SelectedBeat(beat.key))
                      _beatBlock(beat),
              ],
              _Track.voice ||
              _Track.sounds ||
              _Track.music => _audioBlocks(track, height, seen),
            };
            rows.add(
              Positioned(
                left: _labels,
                right: 0,
                top: top,
                height: height,
                child: ClipRect(
                  key: ValueKey("track:${track.label}"),
                  child: Opacity(
                    opacity:
                        track.clips.isEmpty ||
                            _studio.monitors(
                              StudioAudioLane.of(track.clips.first),
                            )
                        ? 1
                        : .45,
                    child: Stack(clipBehavior: Clip.none, children: items),
                  ),
                ),
              ),
            );
            top += height + 4;
          }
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
            final src = _bands[source]!;
            final dst = _bands[dest]!;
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
                          src.top < dst.top ? src.bottom - 5 : src.top + 1,
                        ),
                        Offset(
                          _x(active.start),
                          src.top <= dst.top ? dst.top : dst.bottom - 4,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }
          return ColoredBox(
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
                        _studio.select(null);
                        _studio.seek(_time(details.localPosition.dx));
                      },
                      onHorizontalDragUpdate: (details) =>
                          _navigate(_labels, pan: -details.delta.dx),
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
                            top: BorderSide(width: 5, color: Color(0xFFB9AFFF)),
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
                          _hover?.label ?? "Drop on audio or a cue",
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: 12.0.chrome(color: const Color(0xFFFFBF78)),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _stageBlock(TimelineStage stage) {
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
      edit: (dx) =>
          _studio.holdEdit(stage.key, (stage.hold ?? stage.length) + _span(dx)),
      shows: [rests, _perSecond, fromStudio],
      builder: (width) => _StageBody(
        name: stage.key.split("/").last.replaceAll("_", " "),
        solid: min(width, _wide(rests)),
        fromStudio: fromStudio,
        selected: selected,
      ),
    );
  }

  Widget _beatBlock(TimelineBeat beat) {
    final selected = _studio.selected == SelectedBeat(beat.key);
    return _TimedBlock(
      key: ValueKey("beat:${beat.key}"),
      left: _x(beat.start),
      width: max(2, _wide(beat.end - beat.start)),
      item: SelectedBeat(beat.key),
      onEdge: _edge,
      scroll: () => _scroll,
      studio: _studio,
      edit: (dx) => _studio.lengthEdit(beat.key, beat.length + _span(dx)),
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

  /// The menu of the pick [placed], at [at]: every sound of its kind's
  /// group to pin it to, and the automatic pick.
  Future<void> _pickMenu(PlacedClip placed, Offset at) async {
    final kind = placed.kind!;
    final pinned = placed.clip.sound is PinnedSound;
    final chosen = await showMenu<({StudioSound? sound})>(
      context: context,
      position: RelativeRect.fromLTRB(at.dx, at.dy, at.dx, at.dy),
      items: [
        PopupMenuItem(
          key: const ValueKey("pick:auto"),
          value: (sound: null),
          child: Text(
            pinned ? "Automatic pick" : "Automatic pick (now)",
            style: 13.0.chrome(),
          ),
        ),
        for (final sound in _studio.layer.library.groupOf(kind.name))
          PopupMenuItem(
            key: ValueKey("pick:${sound.hash}"),
            value: (sound: sound),
            child: Text(
              sound.hash == placed.sound.hash && pinned
                  ? "${sound.name} (pinned)"
                  : sound.name,
              style: 13.0.chrome(),
            ),
          ),
      ],
    );
    if (!mounted || chosen == null) return;
    _studio.pin(placed.key, chosen.sound);
  }

  List<Widget> _audioBlocks(
    _Track track,
    double height,
    bool Function(Duration, Duration) seen,
  ) {
    if (!identical(_packedTimeline, _studio.timeline)) {
      _packedTimeline = _studio.timeline;
      _packed.clear();
    }
    final layout = _packed.putIfAbsent(track, () => _pack(track));
    final band = height / max(1, layout.count);
    return [
      for (final (p, row) in layout.items)
        if (seen(p.start, p.end) || _studio.selected == SelectedClip(p.clip.id))
          _clipBlock(p, track, row * band, (layout.count - 1 - row) * band),
    ];
  }

  StudioTimeline? _packedTimeline;
  final _packed = <_Track, ({int count, List<(PlacedClip, int)> items})>{};

  ({int count, List<(PlacedClip, int)> items}) _pack(_Track track) {
    final clips =
        [
          for (final p in _studio.timeline.clips)
            if (track.clips.contains(p.clip.track)) p,
        ]..sort((a, b) {
          final order = a.start.compareTo(b.start);
          return order == 0 ? a.clip.id.compareTo(b.clip.id) : order;
        });
    final ends = <Duration>[];
    final rows = <int>[];
    for (final p in clips) {
      final free = ends.indexWhere((end) => end <= p.start);
      if (free < 0) {
        rows.add(ends.length);
        ends.add(p.end);
      } else {
        rows.add(free);
        ends[free] = p.end;
      }
    }
    return (
      count: ends.length,
      items: [for (final (i, p) in clips.indexed) (p, rows[i])],
    );
  }

  Widget _clipBlock(
    PlacedClip placed,
    _Track track,
    double top,
    double bottom,
  ) {
    final clip = placed.clip;
    final selected = _studio.selected == SelectedClip(clip.id);
    final left = _x(placed.start);
    final width = max(3.0, _wide(placed.end - placed.start));
    final inset = max(0.0, -left);
    final peaks = _studio.waveformPeaks(placed);
    final fade = placed.fadeAt == null
        ? null
        : (placed.fadeAt! - placed.start).inMicroseconds /
              max(1, (placed.end - placed.start).inMicroseconds);
    return _TimedBlock(
      key: ValueKey("clip:${clip.id}:${placed.key}"),
      left: left,
      width: width,
      moves: true,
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
      trim: placed.kind == null
          ? (edge, dx) {
              final original = edge == ClipField.cutIn
                  ? placed.start
                  : placed.end;
              final snapped = _snap(
                original + _span(dx),
                except: placed.clip.id,
              );
              final bound = edge == ClipField.cutOut
                  ? placed.start + placed.played
                  : original;
              return _studio.sourceEdit(placed, snapped - bound, edge);
            }
          : null,
      item: SelectedClip(clip.id),
      onMenu: placed.kind == null
          ? (at) => unawaited(showClipMenu(context, _studio, placed, at))
          : (at) => unawaited(_pickMenu(placed, at)),
      studio: _studio,
      edit: (dx) => _studio.movedClip(clip, _move(placed, dx)),
      shows: [clip, placed.sound, placed.kind?.name, peaks, inset, fade],
      builder: (width) => switch (track) {
        _Track.voice => _VoiceBody(
          inset: inset,
          clip: clip,
          sound: placed.sound,
          peaks: peaks,
          selected: selected,
        ),
        _Track.sounds => _Waveform(
          clip: clip,
          sound: placed.sound,
          peaks: peaks,
          color: const Color(0x77FFBF78),
          child: _SoundTick(
            showName: width >= 44,
            selected: selected,
            name: switch (placed.kind) {
              final kind? => "${kind.name}: ${placed.sound.name}",
              null => placed.sound.name,
            },
          ),
        ),
        _ => _MusicBar(
          inset: inset,
          name: placed.sound.name,
          peaks: peaks,
          clip: clip,
          sound: placed.sound,
          fade: fade,
          selected: selected,
        ),
      },
    );
  }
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
