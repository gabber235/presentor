part of "studio_timeline_view.dart";

class _StageBody extends StatelessWidget {
  const _StageBody({
    required this.name,
    required this.solid,
    required this.fromStudio,
    required this.selected,
    required this.speed,
  });

  final String name;

  /// How fast its motion plays, shown beside the name where it is not as
  /// written.
  final double speed;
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
                speed == 1 ? name : "$name  ${speedText(speed)}",
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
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
        overflow: TextOverflow.ellipsis,
        style: 11.0.chrome(weight: 550),
      ),
    );
  }
}

/// A clip on an audio track: its name on a strip of its own, and below it
/// the wave it plays, shaped by its fades.
/// A note on the timeline: a bar as long as what it is about, with its
/// number and as much of its words as fit.
class _NoteFlag extends StatelessWidget {
  const _NoteFlag({
    required this.id,
    required this.text,
    required this.words,
    required this.part,
    required this.color,
    required this.inset,
    required this.selected,
  });

  final String id;
  final String text;

  /// All the note says, for the card shown while the mouse is on it.
  final String words;

  /// Whether it covers a part of the talk. Else it is on one moment and runs
  /// out behind its words.
  final bool part;
  final Color color;

  /// How much of it lies left of the tracks, so its number stays in sight.
  final double inset;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final fill = Color.alphaBlend(
      color.withValues(alpha: selected ? .42 : .2),
      const Color(0xFF14171D),
    );
    return Tooltip(
      richMessage: WidgetSpan(child: _NoteCard(id, words, color)),
      waitDuration: 250.ms,
      preferBelow: false,
      verticalOffset: 16,
      padding: EdgeInsets.zero,
      decoration: const BoxDecoration(),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Container(
          clipBehavior: Clip.antiAlias,
          alignment: Alignment.centerLeft,
          padding: EdgeInsets.only(left: inset + 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(5),
            gradient: LinearGradient(
              colors: [
                fill,
                fill.withValues(alpha: part ? 1 : 0),
              ],
              stops: const [.25, 1],
            ),
          ),
          foregroundDecoration: selected && part
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: color, width: 1.5),
                )
              : null,
          child: _FadedEnd(
            child: (wordy) => Text.rich(
              TextSpan(
                text: id,
                style: 12.0.chrome(color: color, weight: 700),
                children: [
                  if (wordy)
                    TextSpan(
                      text: "  $text",
                      style: 12.0.chrome(
                        weight: 450,
                        color: selected
                            ? ChromeColors.text
                            : const Color(0xFFD3D7DF),
                      ),
                    ),
                ],
              ),
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.clip,
            ),
          ),
        ),
      ),
    );
  }
}

/// Lets what runs past the end of its room fade away. Where there is no room
/// for words, [child] is told so and nothing fades.
class _FadedEnd extends StatelessWidget {
  const _FadedEnd({required this.child});

  static const _length = 36.0;

  final Widget Function(bool wordy) child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, room) {
      final width = room.maxWidth;
      if (width < 2 * _length) return child(false);
      return ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (_) => LinearGradient(
          colors: const [Color(0xFFFFFFFF), Color(0x00FFFFFF)],
          stops: [1 - _length / width, 1],
        ).createShader(Offset.zero & Size(width, 1)),
        child: child(true),
      );
    },
  );
}

/// A whole note on a card, on as many lines as it takes.
class _NoteCard extends StatelessWidget {
  const _NoteCard(this.id, this.words, this.color);

  final String id;
  final String words;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(maxWidth: 340),
    padding: const EdgeInsets.fromLTRB(12, 10, 14, 11),
    decoration: BoxDecoration(
      color: const Color(0xFF262A34),
      borderRadius: BorderRadius.circular(9),
      border: Border.all(color: const Color(0xFF414754)),
      boxShadow: const [
        BoxShadow(
          color: Color(0x66000000),
          blurRadius: 18,
          offset: Offset(0, 6),
        ),
      ],
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(id, style: 13.0.chrome(color: color, weight: 700, height: 1.45)),
        const SizedBox(width: 9),
        Flexible(
          child: Text(words, style: 13.0.chrome(weight: 450, height: 1.45)),
        ),
      ],
    ),
  );
}

class _ClipBody extends StatelessWidget {
  const _ClipBody({
    required this.placed,
    required this.ink,
    required this.fill,
    required this.tint,
    required this.inset,
    required this.peaks,
    required this.selected,
    required this.named,
    this.outline,
  });

  /// The colour of the selected note that is about it, or null.
  final Color? outline;

  /// How tall the strip with the name is.
  static const head = 17.0;

  final PlacedClip placed;
  final Color ink;
  final Color fill;
  final Color tint;

  /// How much of it lies left of the tracks, so its name stays in sight.
  final double inset;
  final Future<List<double>?> peaks;
  final bool selected;
  final bool named;

  String get _name => switch (placed.kind) {
    final kind? => "${kind.name}: ${placed.sound.name}",
    null => placed.sound.name,
  };

  @override
  Widget build(BuildContext context) {
    final sound = placed.sound;
    final length = max(1, sound.length.inMicroseconds);
    final from = placed.clip.fromIn(sound).inMicroseconds;
    final heard = (placed.end - placed.start).inMicroseconds * placed.speed;
    return Tooltip(
      message: _name,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(4),
        ),
        foregroundDecoration: selected || outline != null
            ? BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                  color: outline ?? ChromeColors.text,
                  width: 1.5,
                ),
              )
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: head,
              child: !named
                  ? null
                  : Padding(
                      padding: EdgeInsets.only(left: inset + 7, right: 4),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          placed.kind == null ? audioTitle(_name) : _name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: 12.0.chrome(
                            color: tint,
                            weight: 600,
                            height: 1.15,
                          ),
                        ),
                      ),
                    ),
            ),
            Expanded(
              child: FutureBuilder(
                future: peaks,
                builder: (context, snapshot) => CustomPaint(
                  painter: StudioWavePainter(
                    peaks: snapshot.data ?? const [],
                    color: ink,
                    strokeWidth: 1.3,
                    from: from / length,
                    to: (from + heard) / length,
                    fading: placed,
                    round: placed.loops
                        ? placed.clip.toIn(sound).inMicroseconds / length
                        : null,
                  ),
                  foregroundPainter: _FadePainter(placed),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Draws the line of every fade of a clip over its wave, and darkens what
/// each takes away. A pick that starts before its moment gets a line where
/// it lands on it.
class _FadePainter extends CustomPainter {
  _FadePainter(PlacedClip placed)
    : fades = placed.fades,
      lead = placed.lead,
      plays = placed.end - placed.start;

  final List<ClipFade> fades;
  final Duration lead;
  final Duration plays;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / max(1, plays.inMicroseconds);
    final shade = Paint()..color = const Color(0x800A0C10);
    final line = Paint()
      ..color = ChromeColors.text
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..isAntiAlias = true;
    for (final fade in fades) {
      final points = [
        for (var step = 0; step <= 24; step++)
          Offset(
            (fade.after.inMicroseconds +
                    fade.length.inMicroseconds * step / 24) *
                scale,
            size.height *
                (1 -
                    StudioWavePainter.lifted(
                      fade.from + (fade.to - fade.from) * step / 24,
                    )),
          ),
      ];
      final curve = Path()..addPolygon(points, false);
      canvas
        ..drawPath(
          Path.from(curve)
            ..lineTo(points.last.dx, 0)
            ..lineTo(points.first.dx, 0)
            ..close(),
          shade,
        )
        ..drawPath(curve, line);
    }
    if (lead <= Duration.zero) return;
    final lands = lead.inMicroseconds * scale;
    canvas.drawLine(Offset(lands, 0), Offset(lands, size.height), line);
  }

  @override
  bool shouldRepaint(_FadePainter oldDelegate) =>
      oldDelegate.plays != plays ||
      oldDelegate.lead != lead ||
      !listEquals(oldDelegate.fades, fades);
}

/// Draws the dashed outline of a sound that has nothing to play.
/// A sound the talk's code plays: a strip with its name, drawn hatched since
/// it is not changed here, and dashed when nothing of it can play.
class _CodeSoundBody extends StatelessWidget {
  const _CodeSoundBody({
    required this.sound,
    required this.track,
    required this.inset,
    required this.selected,
  });

  final CodeSound sound;
  final _Track track;

  /// How much of it lies left of what the timeline shows.
  final double inset;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final gain = sound.tracks.length == 1 ? sound.tracks.single.track.gain : 0;
    final name = Padding(
      padding: EdgeInsets.only(left: inset + 6, right: 6),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.code_rounded, size: 14, color: track.tint),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                [
                  sound.name,
                  if (sound.isSilent) "not found",
                  if (gain != 0) StudioValue.decibels.show(gain.toDouble()),
                ].join("  "),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: 12.0.chrome(weight: 550),
              ),
            ),
          ],
        ),
      ),
    );
    if (sound.isSilent) {
      return CustomPaint(
        painter: _DashPainter(track.tint, faint: !selected),
        child: name,
      );
    }
    return Container(
      margin: const EdgeInsets.only(right: 1),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: selected ? ChromeColors.text : track.ink,
          width: selected ? 2 : 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: CustomPaint(
          painter: _HatchPainter(solid: 0, color: track.ink),
          child: name,
        ),
      ),
    );
  }
}

class _DashPainter extends CustomPainter {
  const _DashPainter(this.color, {required this.faint});

  final Color color;
  final bool faint;

  @override
  void paint(Canvas canvas, Size size) {
    final outline = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(.75),
      const Radius.circular(4),
    );
    final line = Paint()
      ..color = faint ? ChromeColors.muted.withValues(alpha: .6) : color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawRRect(outline, Paint()..color = color.withValues(alpha: .07));
    for (final edge in (Path()..addRRect(outline)).computeMetrics()) {
      for (var at = 0.0; at < edge.length; at += 8) {
        canvas.drawPath(edge.extractPath(at, at + 4.5), line);
      }
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) =>
      old.color != color || old.faint != faint;
}
