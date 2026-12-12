import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:starlink/burst/rail_zoom.dart";
import "package:starlink/queue/queue_actor.dart";
import "package:starlink/queue/queue_state.dart";

/// What became of one packet of the burst, as its cell in the burst row
/// shows it.
enum BurstCell {
  /// Not sent yet.
  waiting,

  /// In the queue.
  queued,

  /// Pushed off the front.
  dropped,

  /// Reached the receiver.
  received,
}

/// A burst of [packets] packets laid out in sending order under the queue
/// they are sent into, one cell per packet: an actor that stands in
/// [parent], the card [queue] stands in, and follows that queue's place.
///
/// The row ends right under the rail's front, so the survivors line up
/// beneath the rail; a scene lets the rail's outline drop onto them with
/// [fit], where it fits exactly, which shows that where they start gives
/// the queue size ([size]).
///
/// What each cell shows is read from the queue ([cells]), so the row is
/// right at any moment of any scene, also after a jump.
class BurstRow extends Actor {
  BurstRow(
    super.name,
    this.queue, {
    required this.packets,
    required Actor parent,
  }) : _fill = Place.fill.inside(parent),
       fit = Signal.constant(0.0, debugLabel: "$name fit"),
       size = Signal.constant(0.0, debugLabel: "$name size") {
    cells = Signal.derived(
      (signals) => [for (var id = 1; id <= packets; id++) _cell(signals, id)],
      initialValue: List.filled(packets, BurstCell.waiting),
      debugLabel: "$name cells",
    );
  }

  /// The box of the parent it was made in, which it fills.
  final Place _fill;

  @override
  Place box(DerivedSignals signals) => _fill;

  /// The queue the burst is sent into.
  final QueueActor queue;

  /// The packets in the burst, numbered from the first the queue ever got.
  final int packets;

  /// How far the rail's outline has dropped onto the survivors in the row.
  final Signal<double> fit;

  /// How visible the queue size over the fitted outline is.
  final Signal<double> size;

  /// What became of every packet, in sending order. A packet counts as
  /// received once its dots have left along the link.
  late final Signal<List<BurstCell>> cells;

  BurstCell _cell(DerivedSignals signals, int id) {
    final stage = queue.stage;
    switch (signals.read(stage.queue).fateOf(id)) {
      case Fate.waiting:
        return BurstCell.waiting;
      case Fate.queued:
        return BurstCell.queued;
      case Fate.dropped:
        return BurstCell.dropped;
      case Fate.sent:
        final leaving =
            stage.sprites.any((tile) => signals.read(tile.packet) == id) ||
            stage.transmissions.any(
              (transmission) =>
                  signals.read(transmission.packet) == id &&
                  signals.read(transmission.progress) < 1,
            );
        return leaving ? BurstCell.queued : BurstCell.received;
    }
  }

  /// The row is drawn on the card, not a part of it with a box of its own.
  @override
  String? get partName => null;

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) {
      final slide = context.slide;
      final cells = ref.watch(this.cells);
      return CustomPaint(
        painter: _RowPainter(
          place: ref.watch(queue.place),
          capacity: queue.stage.capacity,
          cells: cells,
          fit: ref.watch(fit),
          size: ref.watch(size),
          unit: queue.stage.unit,
          colors: [
            for (var id = 1; id <= cells.length; id++) slide.shape(id - 1),
          ],
          empty: Theme.of(
            context,
          ).colorScheme.onSurface.withValues(alpha: 0.06),
          muted: slide.muted,
          outline: slide.shape(0),
          caption: slide.caption,
        ),
      );
    },
  );
}

class _RowPainter extends CustomPainter {
  _RowPainter({
    required this.place,
    required this.capacity,
    required this.cells,
    required this.fit,
    required this.size,
    required this.unit,
    required this.colors,
    required this.empty,
    required this.muted,
    required this.outline,
    required this.caption,
  });

  final RailPlace place;
  final int capacity;
  final List<BurstCell> cells;
  final double fit;
  final double size;
  final int unit;
  final List<Color> colors;
  final Color empty;
  final Color muted;
  final Color outline;
  final TextStyle caption;

  /// The center of the cell for the packet at [index] in sending order:
  /// the last one sits under the front slot.
  double _cellX(int index) => place.slotX(cells.length - 1.0 - index);

  double get _rowY => place.head.dy + place.pitch * 3;

  @override
  void paint(Canvas canvas, Size size) {
    final side = place.pitch * 0.78;
    final radius = Radius.circular(side * 0.22);
    for (final (index, cell) in cells.indexed) {
      final color = switch (cell) {
        BurstCell.waiting => empty,
        BurstCell.queued => colors[index].withValues(alpha: 0.3),
        BurstCell.dropped => muted.withValues(alpha: 0.35),
        BurstCell.received => colors[index],
      };
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(_cellX(index), _rowY),
            width: side,
            height: side,
          ),
          radius,
        ),
        Paint()..color = color,
      );
    }
    final ends = caption.copyWith(fontSize: 20, color: muted);
    _text(canvas, "#1", ends, Offset(_cellX(0), _rowY + side + 4));
    _text(
      canvas,
      "#${groupedThousands(cells.length * unit)}",
      ends,
      Offset(_cellX(cells.length - 1), _rowY + side + 4),
    );

    if (fit <= 0) return;
    final rail = railOutline(
      place,
      capacity,
      centerY: place.head.dy + (_rowY - place.head.dy) * fit,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rail, Radius.circular(place.pitch * 0.24)),
      Paint()
        ..color = outline.withValues(alpha: fit.clamp(0.0, 1.0))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
    if (this.size <= 0) return;
    _text(
      canvas,
      groupedThousands(capacity * unit),
      caption.copyWith(
        fontSize: 30,
        fontWeight: FontWeight.w700,
        color: outline.withValues(alpha: this.size.clamp(0.0, 1.0)),
      ),
      Offset(rail.center.dx, rail.top - 24),
    );
  }

  void _text(Canvas canvas, String text, TextStyle style, Offset center) =>
      canvas.drawText(text, style, center, anchor: Alignment.center);

  @override
  bool shouldRepaint(_RowPainter old) =>
      old.cells != cells ||
      old.fit != fit ||
      old.size != size ||
      old.place != place;
}

/// The outline of the rail of a queue of [capacity] slots standing at
/// [place], its middle line at [centerY], as `QueueView` draws the rail.
Rect railOutline(RailPlace place, int capacity, {required double centerY}) {
  final height = place.pitch * 1.02;
  return Rect.fromLTRB(
    place.railLeft(capacity),
    centerY - height / 2,
    place.slotX(-0.5 - 0.06),
    centerY + height / 2,
  );
}

/// [value] with a comma between every group of three digits.
String groupedThousands(int value) {
  final digits = "$value";
  final grouped = StringBuffer();
  for (var index = 0; index < digits.length; index++) {
    if (index > 0 && (digits.length - index) % 3 == 0) grouped.write(",");
    grouped.write(digits[index]);
  }
  return "$grouped";
}
