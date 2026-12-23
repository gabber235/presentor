import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:starlink/queue/queue_director.dart";
import "package:starlink/queue/tap.dart";

/// Width of the picture in slots: the entrance, the rail, the head and
/// the link.
double _span(int capacity) => capacity + 8.0;

/// Slots from the left edge to the front slot's center.
double _front(int capacity) => capacity + 2.9;

/// Packet tiles fill this much of a slot.
const _tileFill = 0.78;

const _marks = [
  TileShape.quarter,
  TileShape.circle,
  TileShape.half,
  TileShape.ring,
  TileShape.diamond,
  TileShape.square,
];

/// The ink of a packet's number and mark on its [fill]: white where it
/// reads at 3:1 or better, a deep ink on light fills such as yellow.
Color packetInk(Color fill) {
  final light = fill.computeLuminance();
  return 1.05 / (light + 0.05) >= 3 ? Colors.white : const Color(0xFF14142B);
}

/// Where things sit in a [QueueView] whose slots are [pitch] apart, for
/// pictures that line up with it.
@immutable
class QueueLayout {
  const QueueLayout(this.capacity, this.pitch);

  final int capacity;
  final double pitch;

  /// The width of the whole picture: the entrance, the rail, the head and
  /// the link.
  double get width => _span(capacity) * pitch;
  double get height => width / _aspect;

  /// The height of the rail's middle line.
  double get centerY => height * 0.42;

  /// The side of a packet tile.
  double get tile => pitch * _tileFill;

  /// The horizontal center of [slot]; 0 is the front, next to the head.
  double x(double slot) => (_front(capacity) - slot) * pitch;

  /// The rail, swollen by [pressure] from 0 to 1.
  Rect rail({double pressure = 0, double? centerY}) {
    final middle = centerY ?? this.centerY;
    final height = pitch * 1.02 * (1 + 0.07 * pressure);
    return Rect.fromLTRB(
      x(capacity - 0.5 + 0.08),
      middle - height / 2,
      x(-0.5 - 0.06),
      middle + height / 2,
    );
  }

  /// The corner radius of [rail].
  Radius get railRadius => Radius.circular(pitch * 0.24);

  /// The left edge of the transmitter head, where it takes packets in.
  double get headLeft => x(headSlot);

  /// How much of a rail that goes on past its last slot shows at [slot]
  /// (see [QueueStage.continues]): all of it up to its last few slots,
  /// fading out to nothing at its far end.
  double tailFade(double slot) =>
      ((capacity - 0.5 - slot) / _tailSlots).clamp(0.0, 1.0);
}

/// The slots over which a rail that goes on fades out.
const _tailSlots = 4.0;

/// The rail of a [QueueView] for pictures painted on one canvas, such as
/// scene 6's queue card, so the two match as one turns into the other.
extension QueueRailCanvas on Canvas {
  /// The rail of [layout], swollen by [pressure], in [rail], with its slot
  /// dividers in [divider], in the layout's own units. A rail that
  /// [continues] fades out towards its far end (see
  /// [QueueLayout.tailFade]). A rail shown only right of [from] ends there,
  /// rounded as at its own end, so a picture cut short shows a shorter
  /// rail, not a longer one sliced off.
  void drawQueueRail(
    QueueLayout layout, {
    required Color rail,
    required Color divider,
    double pressure = 0,
    double? centerY,
    bool continues = false,
    double? from,
  }) {
    final whole = layout.rail(pressure: pressure, centerY: centerY);
    final box = from != null && from > whole.left
        ? Rect.fromLTRB(
            math.min(from, whole.right),
            whole.top,
            whole.right,
            whole.bottom,
          )
        : whole;
    if (continues) saveLayer(box, Paint());
    drawRRect(
      RRect.fromRectAndRadius(box, layout.railRadius),
      Paint()..color = rail,
    );
    final line = Paint()
      ..color = divider
      ..strokeWidth = layout.pitch * 0.03
      ..strokeCap = StrokeCap.round;
    for (var slot = 0; slot < layout.capacity - 1; slot++) {
      final x = layout.x(slot + 0.5);
      // No divider stands in the rounded end.
      if (x <= box.left + layout.railRadius.x) continue;
      drawLine(
        Offset(x, box.top + box.height * 0.22),
        Offset(x, box.bottom - box.height * 0.22),
        line,
      );
    }
    if (!continues) return;
    final far = layout.capacity - 0.5;
    drawRect(
      box,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader =
            LinearGradient(
              colors: [Colors.white.withValues(alpha: 0), Colors.white],
            ).createShader(
              Rect.fromLTRB(
                layout.x(far),
                box.top,
                layout.x(far - _tailSlots),
                box.bottom,
              ),
            ),
    );
    restore();
  }
}

/// Width over height of a [QueueView].
const _aspect = 3.2;

/// The queue: a rail of slots, packet tiles on it, the transmitter that
/// picks packets off the front and the link their dots leave along.
///
/// With a [tap], the link also shows how much bandwidth the queue gets
/// (see `tap.dart`); without one it looks as in scene 7.
class QueueView extends ConsumerWidget {
  const QueueView(
    this.stage, {
    this.tap,
    this.colours = PacketColours.numbered,
    this.railFrom,
    super.key,
  });

  final QueueStage stage;
  final Tap? tap;

  /// Where the rail ends on the left, in the picture's own pixels, for a
  /// picture cut short of its rail's own end; `null` for the whole rail.
  final double? railFrom;

  /// How the packets are coloured, by their flows.
  final PacketColours colours;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The picture holds the slots the rail shows; a queue that goes on
    // fades out past them.
    final capacity = stage.shown;
    final pressure = ref.watch(stage.railPressure);
    final labels = ref.watch(stage.waitLabels);
    final clock = ref.watch(stage.stopwatch);
    final slide = context.slide;
    final sending = [
      for (final transmission in stage.transmissions)
        if (ref.watch(transmission.packet) case final packet)
          (
            packet,
            ref.watch(transmission.progress),
            packet == 0
                ? null
                : colours.of(
                    slide,
                    flow: ref.watch(transmission.flow),
                    packet: packet,
                  ),
          ),
    ];
    final tap = switch (this.tap) {
      final tap? => ref.watchTap(tap),
      null => null,
    };
    return AspectRatio(
      aspectRatio: _span(capacity) / _aspect,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final layout = QueueLayout(
            capacity,
            constraints.maxWidth / _span(capacity),
          );
          final pitch = layout.pitch;
          final centerY = layout.centerY;
          final left = layout.x;
          final picture = Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _QueuePainter(
                    name: stage.name,
                    capacity: capacity,
                    continues: stage.continues,
                    pitch: pitch,
                    centerY: centerY,
                    pressure: pressure,
                    sending: sending,
                    look: _Look.of(context),
                    tap: tap,
                    railFrom: railFrom,
                  ),
                ),
              ),
              for (final sprite in stage.sprites)
                _PacketTile(
                  sprite: sprite,
                  colours: colours,
                  numbered: stage.numbered,
                  pitch: pitch,
                  centerY: centerY,
                  left: left,
                  fade: stage.continues ? layout.tailFade : (_) => 1,
                  labels: labels,
                  clock: clock,
                ),
              Positioned.fill(
                child: CustomPaint(
                  painter: _HeadPainter(
                    left: left(headSlot),
                    pitch: pitch,
                    centerY: centerY,
                    sending: sending,
                    look: _Look.of(context),
                  ),
                ),
              ),
              for (final pickup in stage.pickupLabels)
                _PickupLabel(
                  label: pickup,
                  pitch: pitch,
                  centerY: centerY,
                  left: left,
                  labels: labels,
                ),
              if (tap != null)
                Positioned.fill(
                  child: TapLabels(
                    tap: tap,
                    exit: left(headSlot) + pitch * 1.35,
                    centerY: centerY,
                    pitch: pitch,
                  ),
                ),
            ],
          );
          // A broken connection dims the whole picture.
          final down = tap?.down ?? 0;
          if (down <= 0) return picture;
          return Opacity(opacity: 1 - 0.7 * down, child: picture);
        },
      ),
    );
  }
}

class _PacketTile extends ConsumerWidget {
  const _PacketTile({
    required this.sprite,
    required this.colours,
    required this.numbered,
    required this.pitch,
    required this.centerY,
    required this.left,
    required this.fade,
    required this.labels,
    required this.clock,
  });

  final PacketSprite sprite;
  final PacketColours colours;
  final bool numbered;
  final double pitch;
  final double centerY;
  final double Function(double slot) left;

  /// How much of a tile at a slot shows, for a rail that fades out.
  final double Function(double slot) fade;
  final double labels;
  final double clock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final packet = ref.watch(sprite.packet);
    final slot = ref.watch(sprite.x);
    final opacity = ref.watch(sprite.opacity).clamp(0.0, 1.0) * fade(slot);
    if (packet == 0 || opacity <= 0) return const SizedBox.shrink();

    final slide = context.slide;
    final side = pitch * _tileFill;
    final x = left(slot);
    final y = centerY + ref.watch(sprite.y) * pitch;
    final tint = colours.of(
      slide,
      flow: ref.watch(sprite.flow),
      packet: packet,
    );
    final fall = ref.watch(sprite.grey);
    final color = Color.lerp(tint, slide.muted, numbered ? fall : fall * .55)!;
    final waited = clock - ref.watch(sprite.since);
    final delay = slot.clamp(0.0, 7.0) * .075;
    final label =
        Curves.easeOut.transform(((labels - delay) / .475).clamp(0.0, 1.0)) *
        ref.watch(sprite.label).clamp(0.0, 1.0);

    // A tile in the head's rows that has passed the head's back rides into
    // the head: only what is still in front of it is drawn, in a box that
    // ends at the back.
    final back = left(headSlot) - pitch * _headBack;
    final entering =
        (y - centerY).abs() + side / 2 <= pitch * _headHalf &&
        x + side / 2 > back;
    final picture = Opacity(
      opacity: opacity,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (!numbered && fall > 0 && y > centerY + side)
            Positioned(
              bottom: side * .8,
              left: side * .42,
              width: side * .18,
              height: y - centerY - side,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      tint.withValues(alpha: 0),
                      tint.withValues(alpha: .64),
                    ],
                  ),
                ),
              ),
            ),
          Transform.rotate(
            angle: ref.watch(sprite.turn),
            child: Transform.scale(
              scaleX:
                  ref.watch(sprite.stretchX) * (numbered ? 1 : 1 + .25 * fall),
              scaleY:
                  ref.watch(sprite.stretchY) * (numbered ? 1 : 1 + .25 * fall),
              child: _Tile(
                packet: packet,
                color: color,
                side: side,
                numbered: numbered,
              ),
            ),
          ),
          if (label > 0)
            Positioned(
              left: -side,
              right: -side,
              bottom: side * _labelHeight,
              child: Opacity(
                opacity: label,
                child: _WaitText(seconds: waited, side: side),
              ),
            ),
        ],
      ),
    );
    return Positioned(
      left: x - side / 2,
      top: y - side / 2,
      width: entering ? (back - (x - side / 2)).clamp(0.0, side) : side,
      height: side,
      child: entering
          ? ClipRect(
              child: OverflowBox(
                alignment: Alignment.topLeft,
                minWidth: side,
                maxWidth: side,
                child: picture,
              ),
            )
          : picture,
    );
  }
}

/// How high a waiting time label sits, in tile sides from the tile's
/// bottom: clear of the rail, which is a little taller than a tile.
const _labelHeight = 1.5;

class _PickupLabel extends ConsumerWidget {
  const _PickupLabel({
    required this.label,
    required this.pitch,
    required this.centerY,
    required this.left,
    required this.labels,
  });

  final PickupLabel label;
  final double pitch;
  final double centerY;
  final double Function(double slot) left;
  final double labels;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final opacity = labels * ref.watch(label.opacity).clamp(0.0, 1.0);
    if (opacity <= 0) return const SizedBox.shrink();
    final side = pitch * _tileFill;
    final bottom = centerY + side / 2 - side * _labelHeight;
    return Positioned(
      left: left(ref.watch(label.x)) - side * 1.5,
      width: side * 3,
      top: bottom - side - ref.watch(label.lift) * pitch,
      height: side,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Opacity(
          opacity: opacity,
          child: _WaitText(seconds: ref.watch(label.seconds), side: side),
        ),
      ),
    );
  }
}

class _WaitText extends StatelessWidget {
  const _WaitText({required this.seconds, required this.side});

  final double seconds;
  final double side;

  @override
  Widget build(BuildContext context) {
    final slide = context.slide;
    return Text(
      "${seconds.toStringAsFixed(1)} s",
      textAlign: TextAlign.center,
      style: slide.caption.copyWith(
        fontSize: side * 0.3,
        fontWeight: FontWeight.w700,
        color: slide.title.color,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.packet,
    required this.color,
    required this.side,
    this.numbered = true,
  });

  final int packet;
  final bool numbered;
  final Color color;
  final double side;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(side * 0.22),
    ),
    child: Stack(
      children: [
        Positioned(
          left: side * 0.12,
          top: side * 0.12,
          child: Tile(
            shape: _marks[packet % _marks.length],
            color: packetInk(color).withValues(alpha: 0.55),
            size: side * 0.32,
          ),
        ),
        if (numbered)
          Positioned(
            right: side * 0.12,
            bottom: side * 0.06,
            child: Text(
              "$packet",
              style: context.slide.code.copyWith(
                fontSize: side * 0.46,
                fontWeight: FontWeight.w700,
                color: packetInk(color),
                height: 1.2,
              ),
            ),
          ),
      ],
    ),
  );
}

@immutable
class _Look {
  const _Look({
    required this.rail,
    required this.divider,
    required this.link,
    required this.head,
    required this.headShade,
    required this.packets,
  });

  factory _Look.of(BuildContext context) {
    final slide = context.slide;
    final scheme = Theme.of(context).colorScheme;
    return _Look(
      rail: scheme.onSurface.withValues(alpha: 0.06),
      divider: scheme.onSurface.withValues(alpha: 0.12),
      link: scheme.outlineVariant,
      head: slide.shape(1),
      headShade: Color.lerp(slide.shape(1), Colors.white, 0.55)!,
      packets: slide.shapes,
    );
  }

  final Color rail;
  final Color divider;
  final Color link;
  final Color head;
  final Color headShade;
  final List<Color> packets;

  Color packet(int id) => packets[(id - 1) % packets.length];

  @override
  bool operator ==(Object other) =>
      other is _Look && other.rail == rail && other.head == head;

  @override
  int get hashCode => Object.hash(rail, head);
}

/// The dots one sent packet becomes on the link.
const _dots = 5;

/// The rail, the link and the dots travelling along it.
class _QueuePainter extends CustomPainter {
  _QueuePainter({
    required this.name,
    required this.capacity,
    required this.continues,
    required this.pitch,
    required this.centerY,
    required this.pressure,
    required this.sending,
    required this.look,
    this.tap,
    this.railFrom,
  });

  /// The name of the queue's stage, which names its rail for layout checks
  /// ("far_ul rail"), so they can tell it from the rails beside it.
  final String name;

  final int capacity;
  final bool continues;
  final double pitch;
  final double centerY;
  final double pressure;
  final List<(int, double, Color?)> sending;
  final _Look look;
  final TapState? tap;
  final double? railFrom;

  double _left(double slot) => (_front(capacity) - slot) * pitch;

  @override
  void paint(Canvas canvas, Size size) {
    final exit = _left(headSlot) + pitch * 1.35;
    if (tap case final tap?) {
      canvas.drawTapBand(
        tap,
        from: _left(headSlot),
        to: size.width,
        centerY: centerY,
        pitch: pitch,
        color: look.packets.first.withValues(alpha: 0.15),
      );
    }
    final dash = Paint()
      ..color = look.link
      ..strokeWidth = pitch * 0.08
      ..strokeCap = StrokeCap.round;
    for (var x = exit + pitch * 0.25; x < size.width; x += pitch * 0.22) {
      canvas.drawLine(Offset(x, centerY), Offset(x + 0.01, centerY), dash);
    }

    canvas
      ..inspectAs("$name rail")
      ..drawQueueRail(
        QueueLayout(capacity, pitch),
        rail: look.rail,
        divider: look.divider,
        pressure: pressure,
        centerY: centerY,
        continues: continues,
        from: railFrom,
      );

    final dot = pitch * 0.17 * (tap?.dotScale ?? 1);
    final spacing = pitch * 0.6;
    final train = size.width - exit + dot + (_dots - 1) * spacing;
    for (final (packet, progress, tint) in sending) {
      if (packet == 0 || progress <= 0 || progress >= 1) continue;
      for (var bit = 0; bit < _dots; bit++) {
        final along = progress * train - bit * spacing;
        if (along <= 0) continue;
        final pop = (along / (pitch * 0.25)).clamp(0.0, 1.0);
        final x = exit + along;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(x, centerY),
              width: dot,
              height: dot * pop,
            ),
            Radius.circular(dot * 0.3),
          ),
          Paint()..color = tint ?? look.packet(packet),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_QueuePainter old) =>
      old.pressure != pressure ||
      old.pitch != pitch ||
      old.railFrom != railFrom ||
      old.look != look ||
      old.tap != tap ||
      !_sameSending(old.sending, sending);
}

/// How far the head's flat back lies behind where it takes packets in,
/// and half its height, in slot pitches.
const _headBack = 0.7;
const _headHalf = 0.56;

/// The transmitter: flat where the rail ends, a round nose towards the
/// link, and signal arcs that light up one after another while it sends.
class _HeadPainter extends CustomPainter {
  _HeadPainter({
    required this.left,
    required this.pitch,
    required this.centerY,
    required this.sending,
    required this.look,
  });

  /// The center of the head, where it takes packets in.
  final double left;
  final double pitch;
  final double centerY;
  final List<(int, double, Color?)> sending;
  final _Look look;

  @override
  void paint(Canvas canvas, Size size) {
    final half = pitch * _headHalf;
    final flat = left - pitch * _headBack;
    final nose = left + pitch * 0.1;
    final body = Path()
      ..moveTo(flat + pitch * 0.14, centerY - half)
      ..lineTo(nose, centerY - half)
      ..arcToPoint(Offset(nose, centerY + half), radius: Radius.circular(half))
      ..lineTo(flat + pitch * 0.14, centerY + half)
      ..arcToPoint(
        Offset(flat, centerY + half - pitch * 0.14),
        radius: Radius.circular(pitch * 0.14),
      )
      ..lineTo(flat, centerY - half + pitch * 0.14)
      ..arcToPoint(
        Offset(flat + pitch * 0.14, centerY - half),
        radius: Radius.circular(pitch * 0.14),
      )
      ..close();
    canvas
      ..drawPath(body, Paint()..color = look.head)
      ..drawCircle(
        Offset(nose, centerY),
        pitch * 0.15,
        Paint()..color = Colors.white.withValues(alpha: 0.6),
      );

    final active = sending
        .where((entry) => entry.$1 != 0 && entry.$2 > 0 && entry.$2 < 1)
        .map((entry) => entry.$2)
        .fold<double?>(null, (a, b) => a == null ? b : math.max(a, b));
    for (var arc = 0; arc < 3; arc++) {
      final radius = half + pitch * (0.2 + arc * 0.2);
      final lit = active != null && (active * 14).floor() % 3 >= arc;
      final color = active == null
          ? look.headShade.withValues(alpha: 0.0)
          : lit
          ? look.head
          : look.headShade;
      canvas.drawArc(
        Rect.fromCircle(center: Offset(nose, centerY), radius: radius),
        -0.55,
        1.1,
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = pitch * 0.075
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_HeadPainter old) =>
      old.left != left ||
      old.pitch != pitch ||
      old.look != look ||
      !_sameSending(old.sending, sending);
}

bool _sameSending(
  List<(int, double, Color?)> a,
  List<(int, double, Color?)> b,
) {
  if (a.length != b.length) return false;
  for (var index = 0; index < a.length; index++) {
    if (a[index] != b[index]) return false;
  }
  return true;
}

/// Scene 7's transmitter head for pictures painted on one canvas, such as
/// scene 6's queue card.
extension TransmitterHeadCanvas on Canvas {
  /// The head, idle, its intake centred at [at], sized for slots [pitch]
  /// apart, in [color].
  void drawTransmitterHead(Offset at, double pitch, Color color) =>
      _HeadPainter(
        left: at.dx,
        pitch: pitch,
        centerY: at.dy,
        sending: const [],
        look: _Look(
          rail: Colors.transparent,
          divider: Colors.transparent,
          link: Colors.transparent,
          head: color,
          headShade: Color.lerp(color, Colors.white, 0.55)!,
          packets: const [],
        ),
      ).paint(this, Size.zero);
}
