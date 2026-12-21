import "dart:async";
import "dart:math";

import "package:flutter/gestures.dart";
import "package:flutter/scheduler.dart";
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";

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
  voice("Voice", 44, {ClipTrack.voice}),
  sounds("Sounds", 26, {ClipTrack.sound, ClipTrack.pick}),
  music("Music", 26, {ClipTrack.music});

  const _Track(this.label, this.height, [this.clips = const {}]);

  final String label;
  final double height;

  /// The clip tracks whose clips it shows.
  final Set<ClipTrack> clips;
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
      ..drawLine(from, to, line)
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

class _Magnet extends CustomPainter {
  const _Magnet(this.active);
  final bool active;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = active ? const Color(0xFFC4B8FF) : ChromeColors.text
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      Path()
        ..moveTo(3, 3)
        ..lineTo(7, 3)
        ..lineTo(7, 10)
        ..arcToPoint(
          const Offset(11, 10),
          radius: const Radius.circular(2),
          clockwise: false,
        )
        ..lineTo(11, 3)
        ..lineTo(15, 3)
        ..lineTo(15, 10)
        ..arcToPoint(const Offset(3, 10), radius: const Radius.circular(6))
        ..close()
        ..moveTo(3, 6)
        ..lineTo(7, 6)
        ..moveTo(11, 6)
        ..lineTo(15, 6),
      paint,
    );
  }

  @override
  bool shouldRepaint(_Magnet oldDelegate) => oldDelegate.active != active;
}

class _Transport extends StatelessWidget {
  const _Transport({
    required this.studio,
    required this.onFit,
    required this.onRange,
    required this.zoomed,
    required this.visible,
  });
  final StudioController studio;
  final VoidCallback onFit;
  final VoidCallback onRange;
  final bool zoomed;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    final range = studio.waveform == null ? studio.range : null;
    return Material(
      color: const Color(0xFF191C23),
      child: SizedBox(
        height: 46,
        child: LayoutBuilder(
          builder: (context, size) {
            final compact = size.maxWidth < 760;
            Widget action(
              String label,
              IconData? icon,
              VoidCallback? run, {
              bool on = false,
            }) {
              return Tooltip(
                message: label,
                child: InkWell(
                  onTap: run,
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    height: 32,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      color: on ? const Color(0xFF464260) : null,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (icon == null)
                          CustomPaint(
                            size: const Size.square(18),
                            painter: _Magnet(on),
                          )
                        else
                          Icon(
                            icon,
                            size: 18,
                            color: run == null
                                ? ChromeColors.line
                                : ChromeColors.text,
                          ),
                      ],
                    ),
                  ),
                ),
              );
            }

            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "${_clock(studio.playhead)}${compact ? "" : " / ${_clock(studio.timeline.length)}"}",
                          key: const ValueKey("studio_time"),
                          style: 14.0
                              .chrome(weight: 600)
                              .copyWith(
                                letterSpacing: .45,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (range != null && !compact)
                          Text(
                            "${_clock(range.start)} – ${_clock(range.end)}",
                            style: 11.0.chrome(color: const Color(0xFFCBC4FF)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),
                  if (studio.waveform == null)
                    action(
                      "Previous stage",
                      Icons.skip_previous_rounded,
                      () => studio.jumpStage(forward: false),
                    ),
                  action(
                    "Previous frame",
                    Icons.chevron_left_rounded,
                    () => studio.stepFrame(-1),
                  ),
                  Tooltip(
                    message: studio.playing ? "Pause" : "Play",
                    child: Material(
                      color: const Color(0xFFB9AFFF),
                      shape: const CircleBorder(),
                      child: InkWell(
                        key: const ValueKey("studio_play"),
                        customBorder: const CircleBorder(),
                        onTap: studio.togglePlay,
                        child: SizedBox.square(
                          dimension: 34,
                          child: Icon(
                            studio.playing
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            color: const Color(0xFF14171D),
                            size: 22,
                          ),
                        ),
                      ),
                    ),
                  ),
                  action(
                    "Next frame",
                    Icons.chevron_right_rounded,
                    () => studio.stepFrame(1),
                  ),
                  if (studio.waveform == null)
                    action(
                      "Next stage",
                      Icons.skip_next_rounded,
                      () => studio.jumpStage(forward: true),
                    ),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (range != null)
                          action(
                            "Clear range",
                            Icons.close_rounded,
                            studio.clearRange,
                          ),
                        if (studio.waveform == null)
                          action(
                            range == null
                                ? "Drag on the ruler to select a loop"
                                : "Loop range",
                            Icons.repeat_rounded,
                            range == null ? null : studio.toggleLoop,
                            on: studio.looping && studio.waveform == null,
                          ),
                        if (visible && studio.waveform == null)
                          action(
                            "Snap (N)",
                            null,
                            studio.toggleSnap,
                            on: studio.snapping,
                          ),
                        if (visible && studio.waveform == null) ...[
                          if (range != null && !zoomed)
                            action(
                              "Zoom to range",
                              Icons.zoom_in_rounded,
                              onRange,
                            ),
                          action("Fit talk", Icons.fit_screen_rounded, onFit),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// The continuous talk timeline with playback controls above the tracks.
class StudioTimelineView extends StatefulWidget {
  /// Keeps playback available even when the tracks are hidden.
  const StudioTimelineView({
    super.key,
    required this.studio,
    required this.height,
    required this.visible,
  });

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
  final _peaks = <String, Future<List<double>?>>{};

  StudioController get _studio => widget.studio;

  double _x(Duration time) =>
      time.inMicroseconds / 1000000 * _perSecond - _scroll;

  Duration _time(double x) => ((x + _scroll) / _perSecond).seconds;

  Duration _span(double dx) => (dx / _perSecond).seconds;

  void _follow() {
    final x = _x(_studio.playhead);
    if (x >= 0 && x <= _width) return;
    _scroll = max(0, _scroll + x - _width * 0.2);
  }

  double _gestureScale = 1;

  void _navigate(double x, {double factor = 1, double pan = 0}) {
    setState(() {
      _fitted = false;
      _zoomed = false;
      final pivot = max(0.0, x - _labels);
      final at = (pivot + _scroll) / _perSecond;
      _perSecond = (_perSecond * factor)
          .clamp(min(4.0, _perSecond), max(2000.0, _perSecond))
          .toDouble();
      final end = _studio.timeline.length.inMicroseconds * _perSecond / 1000000;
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

  /// The waveform of [sound], read once; one that cannot be read yet, such
  /// as audio not pulled, is read again on a later build, as playback
  /// loads it again, so it shows once its file is there.
  Future<List<double>?> _peaksOf(PlacedClip placed) =>
      _peaks[placed.sound.hash] ??= _studio.session.audio
          .peaks(placed, 400)
          .then((peaks) {
            if (peaks == null) _peaks.remove(placed.sound.hash);
            return peaks;
          });

  @override
  Widget build(BuildContext context) {
    if (_studio.range == null) _zoomed = false;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Transport(
          studio: _studio,
          zoomed: _zoomed,
          visible: widget.visible,
          onFit: _fit,
          onRange: () => _fit(range: true),
        ),
        if (widget.visible || _studio.waveform != null)
          SizedBox(
            height: widget.height,
            child: switch (_studio.waveform) {
              final p? => _SourceView(
                studio: _studio,
                placed: p,
                peaks: _peaksOf(p),
              ),
              null => _tracks(),
            },
          ),
      ],
    );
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
    final by = _span(dx);
    if (!_studio.snapping || HardwareKeyboard.instance.isAltPressed) {
      return p.clip.offset + by;
    }
    final desired = p.start + by;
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
        if (other.clip.id != p.clip.id) ...[other.start, other.end],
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
    return result - p.at;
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
          if (_lastPlayhead != _studio.playhead && _anchor == null) {
            if (_zoomed &&
                (_x(_studio.playhead) < -0.01 ||
                    _x(_studio.playhead) > _width + .01)) {
              _zoomed = false;
              _fitted = false;
            }
            _follow();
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
                child: Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      track.label,
                      style: 12.0.chrome(
                        color: switch (track) {
                          _Track.voice => const Color(0xFF75DFCA),
                          _Track.sounds => const Color(0xFFF5BE83),
                          _Track.music => const Color(0xFF98B8FF),
                          _ => ChromeColors.muted,
                        },
                      ),
                    ),
                  ),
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
              _Track.voice || _Track.sounds || _Track.music => [
                for (final placed in _studio.timeline.clips)
                  if (track.clips.contains(placed.clip.track) &&
                      (seen(placed.start, placed.end) ||
                          _studio.selected == SelectedClip(placed.clip.id)))
                    _clipBlock(placed, track),
              ],
            };
            rows.add(
              Positioned(
                left: _labels,
                right: 0,
                top: top,
                height: height,
                child: ClipRect(
                  key: ValueKey("track:${track.label}"),
                  child: Stack(clipBehavior: Clip.none, children: items),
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
                    onHorizontalDragStart: (details) {
                      _anchor = _time(details.localPosition.dx);
                      _fitted = false;
                      _zoomed = false;
                    },
                    onHorizontalDragUpdate: (details) => _studio.selectRange(
                      _anchor!,
                      _time(details.localPosition.dx),
                    ),
                    onHorizontalDragEnd: (_) => _anchor = null,
                    onHorizontalDragCancel: () => _anchor = null,
                    child: CustomPaint(
                      painter: _RulerPainter(
                        perSecond: _perSecond,
                        scroll: _scroll,
                      ),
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
    return _TimedBlock(
      key: ValueKey("stage:${stage.key}"),
      left: _x(stage.start),
      width: _x(stage.end) - _x(stage.start),
      item: SelectedStage(stage.key),
      onTap: () => _studio.seek(stage.start, sound: false),
      studio: _studio,
      edit: (dx) =>
          _studio.holdEdit(stage.key, (stage.hold ?? stage.length) + _span(dx)),
      builder: (width) => _StageBody(
        name: stage.key.split("/").last.replaceAll("_", " "),
        solid: min(width, rests.inMicroseconds / 1000000 * _perSecond),
        fromStudio: stage.holdFrom != StudioSource.code,
        selected: selected,
      ),
    );
  }

  Widget _beatBlock(TimelineBeat beat) {
    final selected = _studio.selected == SelectedBeat(beat.key);
    return _TimedBlock(
      key: ValueKey("beat:${beat.key}"),
      left: _x(beat.start),
      width: max(2, _x(beat.end) - _x(beat.start)),
      item: SelectedBeat(beat.key),
      studio: _studio,
      edit: (dx) => _studio.lengthEdit(beat.key, beat.length + _span(dx)),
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

  Widget _clipBlock(PlacedClip placed, _Track track) {
    final clip = placed.clip;
    final selected = _studio.selected == SelectedClip(clip.id);
    final left = _x(placed.start);
    final width = max(3.0, _x(placed.end) - left);
    return _TimedBlock(
      key: ValueKey("clip:${clip.id}:${placed.key}"),
      left: left,
      width: width,
      moves: true,
      placed: placed,
      onDrop: clip.track.onePerKey
          ? null
          : (pos, end) => _drop(placed, pos, end),
      trim: placed.kind == null
          ? (edge, dx) => _studio.sourceEdit(placed, _span(dx), edge)
          : null,
      item: SelectedClip(clip.id),
      onMenu: placed.kind == null
          ? null
          : (at) => unawaited(_pickMenu(placed, at)),
      studio: _studio,
      edit: (dx) => _studio.movedClip(clip, _move(placed, dx)),
      builder: (width) => switch (track) {
        _Track.voice => _VoiceBody(
          clip: clip,
          sound: placed.sound,
          peaks: _peaksOf(placed),
          selected: selected,
        ),
        _Track.sounds => _Waveform(
          clip: clip,
          sound: placed.sound,
          peaks: _peaksOf(placed),
          color: const Color(0x77FFBF78),
          child: _SoundTick(
            selected: selected,
            name: switch (placed.kind) {
              final kind? => "${kind.name}: ${placed.sound.name}",
              null => placed.sound.name,
            },
          ),
        ),
        _ => _MusicBar(
          name: placed.sound.name,
          peaks: _peaksOf(placed),
          clip: clip,
          sound: placed.sound,
          fade: placed.fadeAt == null
              ? null
              : (placed.fadeAt! - placed.start).inMicroseconds /
                    max(1, (placed.end - placed.start).inMicroseconds),
          selected: selected,
        ),
      },
    );
  }
}

/// A block on a track at [left], [width] wide, that drags: by its right
/// edge, or when it [moves] by its body, previewing [edit] until release; a
/// secondary tap opens its menu ([onMenu]) where it has one.
class _TimedBlock extends StatefulWidget {
  const _TimedBlock({
    required this.left,
    required this.width,
    required this.item,
    required this.studio,
    required this.edit,
    required this.builder,
    this.onTap,
    this.onMenu,
    this.moves = false,
    this.placed,
    this.onDrop,
    this.trim,
    super.key,
  });

  final double left;
  final double width;
  final bool moves;
  final PlacedClip? placed;
  final void Function(Offset?, bool)? onDrop;
  final RowEdit Function(ClipField, double)? trim;
  final StudioItem item;
  final VoidCallback? onTap;
  final ValueChanged<Offset>? onMenu;
  final StudioController studio;
  final RowEdit Function(double dx) edit;
  final Widget Function(double width) builder;

  @override
  State<_TimedBlock> createState() => _TimedBlockState();
}

class _TimedBlockState extends State<_TimedBlock> {
  double _drag = 0;
  RowEdit Function(double)? _edit;

  Duration? _lastTap;
  late Offset _tapPosition;
  Duration _down = Duration.zero;
  Offset? _startAt;
  bool _linking = false;
  bool _trimming = false;
  void _start(DragStartDetails details, [ClipField? edge]) {
    _lastTap = null;
    _startAt = details.globalPosition;
    _trimming = edge != null;
    final trim = widget.trim;
    _edit = edge == null ? widget.edit : (dx) => trim!(edge, dx);
    _drag = 0;
    if (widget.placed case final p?) {
      widget.studio.selectPlacement(p);
    } else {
      widget.studio.select(widget.item);
    }
  }

  int? _frame;

  void _update(DragUpdateDetails details) {
    if (_startAt == null) return;
    final by = details.globalPosition - _startAt!;
    if (!_trimming &&
        widget.onDrop != null &&
        (_linking ||
            by.dy.abs() > 16 ||
            HardwareKeyboard.instance.isShiftPressed)) {
      _linking = true;
      _unschedule();
      widget.studio.preview(null);
      widget.onDrop!(details.globalPosition, false);
      return;
    }
    _drag = by.dx;
    _frame ??= SchedulerBinding.instance.scheduleFrameCallback((_) {
      _frame = null;
      _preview();
    });
  }

  void _preview() => widget.studio.preview(_drag == 0 ? null : _edit!(_drag));

  void _end(DragEndDetails details) {
    if (_edit == null) return;
    if (_linking) {
      _linking = false;
      _edit = null;
      widget.onDrop!(null, true);
      return;
    }
    if (_frame != null) {
      _unschedule();
      _preview();
    }
    _edit = null;
    widget.studio.commitPreview();
  }

  void _unschedule() {
    if (_frame case final id?) {
      SchedulerBinding.instance.cancelFrameCallbackWithId(id);
    }
    _frame = null;
  }

  void _cancel() {
    if (_linking) {
      _linking = false;
      widget.onDrop?.call(null, false);
    }
    if (_edit == null) return;
    _edit = null;
    _unschedule();
    widget.studio.preview(null);
  }

  @override
  void dispose() {
    _unschedule();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: widget.left,
      width: widget.width,
      top: 0,
      bottom: 0,
      child: Listener(
        onPointerDown: (event) => _down = event.timeStamp,
        onPointerCancel: (_) => _cancel(),
        child: GestureDetector(
          supportedDevices: _dragDevices,
          dragStartBehavior: DragStartBehavior.down,
          onTapUp: (details) {
            if (widget.placed case final p?) {
              widget.studio.selectPlacement(p);
              final now = _down;
              if (widget.trim != null &&
                  _lastTap != null &&
                  now - _lastTap! <= kDoubleTapTimeout &&
                  (details.globalPosition - _tapPosition).distance <
                      kDoubleTapSlop) {
                _lastTap = null;
                widget.studio.openWaveform();
              } else {
                _lastTap = now;
                _tapPosition = details.globalPosition;
              }
            } else {
              widget.studio.select(widget.item);
            }
            widget.onTap?.call();
          },
          onSecondaryTapUp: widget.onMenu == null
              ? null
              : (details) => widget.onMenu!(details.globalPosition),
          onPanStart: widget.moves ? _start : null,
          onPanCancel: widget.moves ? _cancel : null,
          onPanUpdate: widget.moves ? _update : null,
          onPanEnd: widget.moves ? _end : null,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(child: widget.builder(widget.width)),
              if (widget.trim != null &&
                  widget.width >= 38 &&
                  widget.studio.selected == widget.item)
                for (final edge in [ClipField.cutIn, ClipField.cutOut])
                  Positioned(
                    left: edge == ClipField.cutIn ? 0 : null,
                    right: edge == ClipField.cutOut ? 0 : null,
                    top: 0,
                    bottom: 0,
                    width: 9,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.resizeLeftRight,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        dragStartBehavior: DragStartBehavior.down,
                        onHorizontalDragStart: (d) => _start(d, edge),
                        onHorizontalDragUpdate: _update,
                        onHorizontalDragEnd: _end,
                        onHorizontalDragCancel: _cancel,
                        child: const Center(
                          child: ColoredBox(
                            color: Color(0xCCFFFFFF),
                            child: SizedBox(width: 2, height: 14),
                          ),
                        ),
                      ),
                    ),
                  ),
              if (!widget.moves)
                Positioned(
                  key: const ValueKey("edge"),
                  right: -4,
                  top: 0,
                  bottom: 0,
                  width: 10,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.resizeLeftRight,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      supportedDevices: _dragDevices,
                      dragStartBehavior: DragStartBehavior.down,
                      onHorizontalDragStart: _start,
                      onHorizontalDragCancel: _cancel,
                      onHorizontalDragUpdate: _update,
                      onHorizontalDragEnd: _end,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StageBody extends StatelessWidget {
  const _StageBody({
    required this.name,
    required this.solid,
    required this.fromStudio,
    required this.selected,
  });

  final String name;
  final double solid;
  final bool fromStudio;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    const color = Color(0xFF9488DE);
    return Container(
      margin: const EdgeInsets.only(right: 1),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: selected ? ChromeColors.text : color,
          width: selected ? 2 : 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: CustomPaint(
          painter: _HatchPainter(solid: solid, color: color),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.clip,
                style: 12.0.chrome(weight: fromStudio ? 700 : 550),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HatchPainter extends CustomPainter {
  const _HatchPainter({required this.solid, required this.color});

  final double solid;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Rect.fromLTWH(0, 0, solid, size.height),
      Paint()..color = color.withValues(alpha: 0.45),
    );
    final hold = Rect.fromLTWH(solid, 0, size.width - solid, size.height);
    canvas
      ..drawRect(hold, Paint()..color = color.withValues(alpha: 0.25))
      ..save()
      ..clipRect(hold);
    final line = Paint()
      ..color = color.withValues(alpha: 0.28)
      ..strokeWidth = 1.5;
    final visible = canvas.getLocalClipBounds().intersect(hold);
    final first =
        solid - size.height + ((visible.left - solid) / 8).floor() * 8;
    for (var x = first; x < visible.right; x += 8) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), line);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HatchPainter oldDelegate) =>
      oldDelegate.solid != solid || oldDelegate.color != color;
}

class _Bar extends StatelessWidget {
  const _Bar({
    required this.label,
    required this.color,
    required this.selected,
  });

  final String label;
  final Color color;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(right: 1),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(3),
        border: selected
            ? Border.all(color: ChromeColors.text, width: 2)
            : null,
      ),
      alignment: Alignment.centerLeft,
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.clip,
        style: 11.0.chrome(weight: 550),
      ),
    );
  }
}

class _VoiceBody extends StatelessWidget {
  const _VoiceBody({
    required this.clip,
    required this.sound,
    required this.peaks,
    required this.selected,
  });

  final StudioClip clip;
  final StudioSound sound;
  final Future<List<double>?> peaks;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFF1E8C6E).withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: selected ? ChromeColors.text : const Color(0xFF2FBF95),
          width: selected ? 2 : 1,
        ),
      ),
      child: _Waveform(
        clip: clip,
        sound: sound,
        peaks: peaks,
        color: const Color(0xFF61D8BE),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Align(
            alignment: Alignment.topLeft,
            child: Text(
              sound.name,
              maxLines: 1,
              overflow: TextOverflow.clip,
              style: 11.0.chrome(weight: 550),
            ),
          ),
        ),
      ),
    );
  }
}

class _Waveform extends StatelessWidget {
  const _Waveform({
    required this.clip,
    required this.sound,
    required this.peaks,
    required this.color,
    required this.child,
  });
  final StudioClip clip;
  final StudioSound sound;
  final Future<List<double>?> peaks;
  final Color color;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final length = max(1, sound.length.inMicroseconds);
    return FutureBuilder(
      future: peaks,
      builder: (context, snapshot) => CustomPaint(
        painter: _WavePainter(
          peaks: snapshot.data ?? const [],
          color: color,
          from: clip.fromIn(sound).inMicroseconds / length,
          to: clip.toIn(sound).inMicroseconds / length,
        ),
        child: child,
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  const _WavePainter({
    required this.color,
    required this.peaks,
    required this.from,
    required this.to,
  });

  final Color color;
  final List<double> peaks;
  final double from;
  final double to;

  @override
  void paint(Canvas canvas, Size size) {
    if (peaks.isEmpty || to <= from) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    final middle = size.height / 2;
    final visible = canvas.getLocalClipBounds().intersect(Offset.zero & size);
    for (var x = (visible.left / 2).floor() * 2.0; x < visible.right; x += 2) {
      final at = from + (to - from) * x / size.width;
      final peak =
          peaks[(at * peaks.length).floor().clamp(0, peaks.length - 1)];
      final half = peak * (size.height / 2 - 2);
      canvas.drawLine(
        Offset(x, middle - half),
        Offset(x, middle + half),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_WavePainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.peaks != peaks ||
      oldDelegate.from != from ||
      oldDelegate.to != to;
}

class _SoundTick extends StatelessWidget {
  const _SoundTick({required this.selected, required this.name});

  final bool selected;
  final String name;

  @override
  Widget build(BuildContext context) {
    const color = Color(0xFFF5BE83);
    return Tooltip(
      message: name,
      child: Stack(
        children: [
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                color: color.withValues(alpha: selected ? .35 : .18),
                borderRadius: BorderRadius.circular(4),
              ),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.only(left: 7),
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.clip,
                style: 11.0.chrome(color: color),
              ),
            ),
          ),
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: selected ? 4 : 3,
            child: ColoredBox(color: selected ? ChromeColors.text : color),
          ),
        ],
      ),
    );
  }
}

class _MusicBar extends StatelessWidget {
  const _MusicBar({
    required this.name,
    required this.fade,
    required this.peaks,
    required this.clip,
    required this.sound,
    required this.selected,
  });

  final String name;
  final double? fade;
  final Future<List<double>?> peaks;
  final StudioClip clip;
  final StudioSound sound;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    const color = Color(0xFF6386CF);
    final fade = this.fade;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(3),
        border: selected
            ? Border.all(color: ChromeColors.text, width: 2)
            : null,
        gradient: LinearGradient(
          colors: [
            color.withValues(alpha: 0.7),
            color.withValues(alpha: 0.7),
            color.withValues(alpha: fade == null ? 0.7 : 0.05),
          ],
          stops: [0, fade ?? 1, 1],
        ),
      ),
      child: _Waveform(
        clip: clip,
        sound: sound,
        peaks: peaks,
        color: const Color(0x8898B8FF),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.clip,
              style: 11.0.chrome(weight: 550),
            ),
          ),
        ),
      ),
    );
  }
}

class _RulerPainter extends CustomPainter {
  const _RulerPainter({required this.perSecond, required this.scroll});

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
    final first = (scroll / perSecond / step).floor();
    for (var index = first; ; index++) {
      final seconds = index * step;
      final x = seconds * perSecond - scroll;
      if (x > size.width) break;
      for (var tick = 1; tick < 5; tick++) {
        final minor = x + step * perSecond * tick / 5;
        canvas.drawLine(
          Offset(minor, size.height - 4),
          Offset(minor, size.height),
          line,
        );
      }
      canvas.drawLine(Offset(x, size.height - 8), Offset(x, size.height), line);
      TextPainter(
          text: TextSpan(
            text: step >= 1
                ? _clock(seconds.seconds).split(".").first
                : _clock(seconds.seconds),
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
      oldDelegate.perSecond != perSecond || oldDelegate.scroll != scroll;
}

String _clock(Duration time) {
  final minutes = time.inMinutes.toString().padLeft(2, "0");
  final seconds = (time.inSeconds % 60).toString().padLeft(2, "0");
  final ms = (time.inMilliseconds % 1000).toString().padLeft(3, "0");
  return "$minutes:$seconds.$ms";
}

class _SourceView extends StatefulWidget {
  const _SourceView({
    required this.studio,
    required this.placed,
    required this.peaks,
  });
  final StudioController studio;
  final PlacedClip placed;
  final Future<List<double>?> peaks;
  @override
  State<_SourceView> createState() => _SourceViewState();
}

class _SourceViewState extends State<_SourceView> {
  PlacedClip? _base;
  ClipField? _edge;
  double _origin = 0;
  void _cancel() {
    _base = null;
    widget.studio.preview(null);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.placed;
    final studio = widget.studio;
    const color = Color(0xFFFFBF78);
    final length = max(1, p.sound.length.inMicroseconds);
    return ColoredBox(
      key: const ValueKey("source_view"),
      color: const Color(0xFF14171D),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          children: [
            Row(
              children: [
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFFC4B8FF),
                  ),
                  onPressed: studio.closeWaveform,
                  icon: const Icon(Icons.chevron_left_rounded),
                  label: const Text("Timeline"),
                ),
                Expanded(
                  child: Text(
                    p.sound.name,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: 14.0.chrome(weight: 650),
                  ),
                ),
                Text("Esc", style: 12.0.chrome(color: ChromeColors.muted)),
              ],
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, size) {
                  final width = size.maxWidth;
                  final center = (_edge == null ? null : _base) ?? p;
                  final from =
                      center.from.inMicroseconds +
                      center.played.inMicroseconds / 2 -
                      length * .6;
                  final span = length * 1.2;
                  double x(Duration t) =>
                      (t.inMicroseconds - from) / span * width;
                  final left = x(p.from);
                  final right = x(p.from + p.played);
                  final cursor = x(p.from + studio.playhead - p.start);
                  return Listener(
                    onPointerCancel: (_) => _cancel(),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (d) => studio.seek(
                        p.start +
                            (from + d.localPosition.dx / width * span)
                                .microseconds -
                            p.from,
                        sound: false,
                      ),
                      dragStartBehavior: DragStartBehavior.down,
                      onHorizontalDragStart: (d) {
                        _base = p;
                        _origin = d.globalPosition.dx;
                        final pos = d.localPosition.dx;
                        _edge = (pos - left).abs() <= 10
                            ? ClipField.cutIn
                            : (pos - right).abs() <= 10
                            ? ClipField.cutOut
                            : null;
                      },
                      onHorizontalDragUpdate: (d) {
                        final original = _base;
                        if (original == null) return;
                        final delta =
                            ((d.globalPosition.dx - _origin) / width * span)
                                .microseconds;
                        studio.preview(
                          delta == Duration.zero
                              ? null
                              : studio.sourceEdit(
                                  original,
                                  _edge == null ? -delta : delta,
                                  _edge,
                                ),
                        );
                      },
                      onHorizontalDragEnd: (_) {
                        _base = null;
                        studio.commitPreview();
                      },
                      onHorizontalDragCancel: _cancel,
                      child: Stack(
                        children: [
                          Positioned(
                            left: x(Duration.zero),
                            width: width / 1.2,
                            top: 0,
                            bottom: 0,
                            child: FutureBuilder(
                              future: widget.peaks,
                              builder: (context, snapshot) => CustomPaint(
                                painter: _WavePainter(
                                  color: color,
                                  peaks: snapshot.data ?? const [],
                                  from: 0,
                                  to: 1,
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            left: 0,
                            width: max(0, left),
                            top: 0,
                            bottom: 0,
                            child: const ColoredBox(color: Color(0xAE121622)),
                          ),
                          Positioned(
                            left: right,
                            right: 0,
                            top: 0,
                            bottom: 0,
                            child: const ColoredBox(color: Color(0xAE121622)),
                          ),
                          Positioned(
                            left: left,
                            width: max(0, right - left),
                            top: 0,
                            bottom: 0,
                            child: MouseRegion(
                              cursor: SystemMouseCursors.grab,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  border: Border.all(color: color),
                                ),
                              ),
                            ),
                          ),
                          for (final at in [left, right])
                            Positioned(
                              left: at - 6,
                              width: 12,
                              top: 0,
                              bottom: 0,
                              child: MouseRegion(
                                cursor: SystemMouseCursors.resizeLeftRight,
                                child: ColoredBox(
                                  color: color.withValues(alpha: .28),
                                  child: Center(
                                    child: ColoredBox(
                                      color: color,
                                      child: const SizedBox(
                                        width: 2,
                                        height: 22,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          if (cursor >= left && cursor <= right)
                            Positioned(
                              left: cursor,
                              width: 1,
                              top: 0,
                              bottom: 0,
                              child: const ColoredBox(color: Color(0xFFFA8177)),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Text(
              "Drag edges to trim   ·   Drag inside to slip   ·   ${p.played.inMilliseconds} ms",
              style: 12.0.chrome(color: ChromeColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}
