/// The video call that stutters on board in scene 13.
library;

import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A fake video call: a remote person in a rounded window, a self view, a
/// call bar and a timer. The picture runs at a frame rate that falls as the
/// link is [frozen], so it stutters and then stops, while the timer, which
/// follows [clock], keeps running.
class VideoCallWindow extends StatelessWidget {
  const VideoCallWindow({
    required this.videoTime,
    required this.frozen,
    required this.clock,
    super.key,
  });

  /// Seconds of video that have played; the picture animates from it.
  final double videoTime;

  /// 0 when the link is fine, 1 when it is lost.
  final double frozen;

  /// Seconds the call has lasted, shown as the timer, which runs on while
  /// the picture freezes.
  final double clock;

  static const _size = Size(520, 360);
  static const _barHeight = 64.0;
  static const _fullFps = 24.0;
  static const _green = Color(0xFF2EAD5B);

  /// The video time of the frame on screen: [videoTime] snapped down to the
  /// frame rate the link allows, which is the full rate when [frozen] is 0
  /// and none when it is 1 (the last frame stays).
  double get _frameTime {
    final fps = _fullFps * (1 - frozen);
    return fps < 0.5 ? videoTime : (videoTime * fps).floor() / fps;
  }

  @override
  Widget build(BuildContext context) {
    final slide = context.slide;
    final dim = Curves.easeInOut.transform(
      ((frozen - 0.45) / 0.45).clamp(0, 1),
    );
    final status = Curves.easeOut.transform(
      ((frozen - 0.3) / 0.25).clamp(0, 1),
    );
    final minutes = clock ~/ 60;
    final seconds = (clock % 60).floor().toString().padLeft(2, "0");
    return SlideCard(
      width: _size.width,
      height: _size.height,
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Column(
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColorFiltered(
                    colorFilter: _saturation(1 - 0.75 * dim),
                    child: CustomPaint(
                      painter: _PersonPainter(
                        time: _frameTime,
                        background: Color.alphaBlend(
                          slide.shape(0).withValues(alpha: 0.22),
                          slide.surface,
                        ),
                        shirt: slide.shape(3),
                        skin: slide.shape(1),
                        hair: slide.shape(4),
                        ink: slide.ink,
                      ),
                    ),
                  ),
                  ColoredBox(
                    color: slide.surface.withValues(alpha: 0.38 * dim),
                  ),
                  Positioned(
                    left: 16,
                    top: 16,
                    child: Stack(
                      children: [
                        Opacity(
                          opacity: (1 - status * 2).clamp(0, 1),
                          child: _Pill(
                            leading: Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: _green,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: _green.withValues(alpha: 0.45),
                                    blurRadius: 6,
                                    spreadRadius: 2,
                                  ),
                                ],
                              ),
                            ),
                            label: "live",
                          ),
                        ),
                        if (status > 0.5)
                          Opacity(
                            opacity: (status * 2 - 1).clamp(0, 1),
                            child: _Pill(
                              leading: CustomPaint(
                                size: const Size.square(18),
                                painter: _SpinnerPainter(
                                  turn: clock * 1.2,
                                  color: slide.shape(4),
                                ),
                              ),
                              label: "Reconnecting…",
                            ),
                          ),
                      ],
                    ),
                  ),
                  Positioned(
                    right: 16,
                    top: 16,
                    child: _Pill(
                      leading: CustomPaint(
                        size: const Size(26, 20),
                        painter: _BarsPainter(
                          strength: 1 - frozen,
                          color: Color.lerp(
                            _green,
                            slide.shape(4),
                            (frozen * 1.6).clamp(0, 1),
                          )!,
                          off: slide.muted.withValues(alpha: 0.35),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 16,
                    bottom: 16,
                    child: _SelfView(time: videoTime * (1 - frozen)),
                  ),
                ],
              ),
            ),
            Container(
              height: _barHeight,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              color: slide.surface,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      "$minutes:$seconds",
                      style: slide.body.copyWith(
                        fontSize: 24,
                        fontWeight: FontWeight.w600,
                        color: slide.muted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 14,
                    children: [
                      _RoundButton(
                        icon: Icons.mic_rounded,
                        fill: slide.tintOf(slide.shape(0)),
                        color: slide.ink,
                      ),
                      _RoundButton(
                        icon: Icons.videocam_rounded,
                        fill: slide.tintOf(slide.shape(0)),
                        color: slide.ink,
                      ),
                      const _RoundButton(
                        icon: Icons.call_end_rounded,
                        fill: Color(0xFFE5484D),
                        color: Colors.white,
                        wide: true,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A colour matrix that keeps [amount] (0..1) of the colour.
ColorFilter _saturation(double amount) {
  final s = amount;
  const r = 0.2126;
  const g = 0.7152;
  const b = 0.0722;
  return ColorFilter.matrix([
    r + (1 - r) * s, g - g * s, b - b * s, 0, 0, //
    r - r * s, g + (1 - g) * s, b - b * s, 0, 0, //
    r - r * s, g - g * s, b + (1 - b) * s, 0, 0, //
    0, 0, 0, 1, 0,
  ]);
}

class _Pill extends StatelessWidget {
  const _Pill({required this.leading, this.label});

  final Widget leading;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final slide = context.slide;
    return Container(
      height: 36,
      padding: EdgeInsets.symmetric(horizontal: label == null ? 12 : 14),
      decoration: BoxDecoration(
        color: slide.surface.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 10,
        children: [
          leading,
          if (label != null)
            Text(
              label!,
              style: slide.body.copyWith(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: slide.ink,
              ),
            ),
        ],
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.fill,
    required this.color,
    this.wide = false,
  });

  final IconData icon;
  final Color fill;
  final Color color;
  final bool wide;

  @override
  Widget build(BuildContext context) => Container(
    width: wide ? 64 : 44,
    height: 44,
    decoration: BoxDecoration(
      color: fill,
      borderRadius: BorderRadius.circular(22),
    ),
    child: Icon(icon, size: 30, color: color),
  );
}

/// The small tile with yourself in it, a calmer copy of the remote person.
class _SelfView extends StatelessWidget {
  const _SelfView({required this.time});

  final double time;

  @override
  Widget build(BuildContext context) {
    final slide = context.slide;
    return Container(
      width: 124,
      height: 90,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: slide.surface, width: 3),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: CustomPaint(
          painter: _PersonPainter(
            time: time,
            background: Color.alphaBlend(
              slide.shape(2).withValues(alpha: 0.35),
              slide.surface,
            ),
            shirt: slide.shape(0),
            skin: slide.shape(1),
            hair: slide.shape(3),
            ink: slide.ink,
            talking: false,
          ),
        ),
      ),
    );
  }
}

/// A flat person made of rounded shapes, drawn for a frame at [time]: a head
/// bob, a talking mouth (unless [talking] is off) and blinks.
class _PersonPainter extends CustomPainter {
  const _PersonPainter({
    required this.time,
    required this.background,
    required this.shirt,
    required this.skin,
    required this.hair,
    required this.ink,
    this.talking = true,
  });

  final double time;
  final Color background;
  final Color shirt;
  final Color skin;
  final Color hair;
  final Color ink;
  final bool talking;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.height / 296;
    canvas.drawRect(Offset.zero & size, Paint()..color = background);
    canvas.save();
    canvas.translate(size.width * 0.5, 0);
    canvas.scale(unit);

    final bob = math.sin(time * 2.1) * 4 + math.sin(time * 0.9) * 2;
    final sway = math.sin(time * 1.3) * 0.035;
    final blink = (time % 3.1) < 0.14;
    final speech = talking
        ? (math.sin(time * 11) * 0.5 + 0.5) *
              (math.sin(time * 1.7) * 0.5 + 0.5).clamp(0.15, 1)
        : 0.0;
    final fill = Paint();

    // Shoulders, with a neck and collar that move less than the head.
    fill.color = shirt;
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        const Rect.fromLTWH(-150, 214, 300, 140),
        topLeft: const Radius.circular(90),
        topRight: const Radius.circular(90),
      ),
      fill,
    );
    fill.color = skin;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(0, 206 + bob * 0.3),
          width: 50,
          height: 56,
        ),
        const Radius.circular(22),
      ),
      fill,
    );
    fill.color = Color.lerp(shirt, ink, 0.12)!;
    canvas.drawArc(
      Rect.fromCenter(center: const Offset(0, 222), width: 76, height: 50),
      0,
      math.pi,
      true,
      fill,
    );

    // Head.
    canvas.save();
    canvas.translate(0, 134 + bob);
    canvas.rotate(sway);
    fill.color = hair;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: const Offset(0, -6), width: 128, height: 134),
        const Radius.circular(62),
      ),
      fill,
    );
    fill.color = skin;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: const Offset(0, 8), width: 110, height: 118),
        const Radius.circular(52),
      ),
      fill,
    );
    // Fringe.
    fill.color = hair;
    canvas.drawPath(
      Path()
        ..moveTo(-58, -14)
        ..quadraticBezierTo(-20, -62, 56, -30)
        ..quadraticBezierTo(58, -16, 56, -8)
        ..quadraticBezierTo(8, -34, -58, -2)
        ..close(),
      fill,
    );
    // Eyes.
    fill.color = ink;
    for (final x in const [-22.0, 22.0]) {
      if (blink) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(x, 10), width: 18, height: 4),
            const Radius.circular(2),
          ),
          fill,
        );
      } else {
        canvas.drawOval(
          Rect.fromCenter(center: Offset(x, 10), width: 13, height: 17),
          fill,
        );
      }
    }
    // Cheeks and mouth.
    fill.color = hair.withValues(alpha: 0.35);
    for (final x in const [-38.0, 38.0]) {
      canvas.drawCircle(Offset(x, 30), 9, fill);
    }
    fill.color = ink;
    final open = 4 + speech * 15;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: const Offset(0, 40),
          width: 26 - speech * 4,
          height: open,
        ),
        Radius.circular(open / 2),
      ),
      fill,
    );
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PersonPainter old) =>
      old.time != time ||
      old.background != background ||
      old.shirt != shirt ||
      old.skin != skin ||
      old.hair != hair ||
      old.ink != ink;
}

/// Four signal bars of which the left ones, as far as [strength] reaches,
/// are lit in [color] and the rest in [off].
class _BarsPainter extends CustomPainter {
  const _BarsPainter({
    required this.strength,
    required this.color,
    required this.off,
  });

  final double strength;
  final Color color;
  final Color off;

  @override
  void paint(Canvas canvas, Size size) {
    const bars = 4;
    final width = size.width / (bars * 2 - 1);
    final lit = (strength * bars + 0.2).floor().clamp(0, bars);
    for (var i = 0; i < bars; i++) {
      final height = size.height * (i + 1) / bars;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(i * width * 2, size.height - height, width, height),
          Radius.circular(width / 2),
        ),
        Paint()..color = i < lit ? color : off,
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.strength != strength || old.color != color || old.off != off;
}

/// An open ring turned by [turn] revolutions.
class _SpinnerPainter extends CustomPainter {
  const _SpinnerPainter({required this.turn, required this.color});

  final double turn;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawArc(
      (Offset.zero & size).deflate(2),
      turn * 2 * math.pi,
      math.pi * 1.4,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_SpinnerPainter old) =>
      old.turn != turn || old.color != color;
}
