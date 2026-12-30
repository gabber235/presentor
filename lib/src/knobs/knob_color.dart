import "dart:math";

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A colour to pick, to write as `#3A5BFF`, or to take from [swatches].
class KnobColor extends StatefulWidget {
  /// Creates the control of [edit].
  const KnobColor(this.edit, {this.swatches = const [], super.key});

  /// The colour to change.
  final KnobEdit<Color> edit;

  /// Colours to pick with one press.
  final List<Color> swatches;

  @override
  State<KnobColor> createState() => _KnobColorState();
}

class _KnobColorState extends State<KnobColor> {
  static const _kind = ColorKind();

  bool _open = false;

  /// The colour in hand. It keeps its hue where the colour has none, such as
  /// on the way through white.
  HSVColor? _hand;

  HSVColor get _color => _hand ?? HSVColor.fromColor(widget.edit.value);

  void _pick(HSVColor color) {
    setState(() => _hand = color);
    widget.edit.change(color.toColor());
  }

  void _picked() => widget.edit.done();

  @override
  void didUpdateWidget(KnobColor oldWidget) {
    super.didUpdateWidget(oldWidget);
    final shown = widget.edit.value.toARGB32();
    if (_hand?.toColor().toARGB32() != shown) _hand = null;
  }

  Widget _swatch(Color color, VoidCallback onTap, {bool open = false}) =>
      Semantics(
        button: true,
        label: "${_kind.save(color)}",
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              width: open ? 44 : 22,
              height: open ? 32 : 22,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: open && _open ? KnobLook.accent : KnobLook.raised,
                  width: open && _open ? 2 : 1,
                ),
              ),
            ),
          ),
        ),
      );

  Widget _slide({
    required double height,
    required void Function(double x, double y) onPick,
    required CustomPainter painter,
  }) => LayoutBuilder(
    builder: (context, box) {
      void pick(Offset at) => onPick(
        (at.dx / box.maxWidth).clamp(0, 1),
        (at.dy / height).clamp(0, 1),
      );
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanDown: (details) => pick(details.localPosition),
        onPanUpdate: (details) => pick(details.localPosition),
        onPanEnd: (_) => _picked(),
        onPanCancel: _picked,
        child: CustomPaint(size: Size(box.maxWidth, height), painter: painter),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final color = _color;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            _swatch(
              widget.edit.value,
              () => setState(() => _open = !_open),
              open: true,
            ),
            Expanded(
              child: KnobEntry<Color>(
                widget.edit,
                show: (color) => "${_kind.save(color)}",
                read: _kind.load,
              ),
            ),
          ],
        ),
        if (widget.swatches.isNotEmpty)
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final swatch in widget.swatches)
                _swatch(swatch, () => widget.edit.set(swatch)),
            ],
          ),
        if (_open) ...[
          _slide(
            height: 110,
            onPick: (x, y) => _pick(color.withSaturation(x).withValue(1 - y)),
            painter: _ShadePainter(color),
          ),
          _slide(
            height: 14,
            onPick: (x, _) => _pick(color.withHue(min(x * 360, 359.9))),
            painter: _HuePainter(color.hue),
          ),
        ],
      ],
    );
  }
}

/// Every shade of one hue: paler to the left, darker to the bottom.
class _ShadePainter extends CustomPainter {
  const _ShadePainter(this.color);

  final HSVColor color;

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    canvas
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(box, const Radius.circular(6)))
      ..drawRect(
        box,
        Paint()
          ..shader = LinearGradient(
            colors: [
              const Color(0xFFFFFFFF),
              HSVColor.fromAHSV(1, color.hue, 1, 1).toColor(),
            ],
          ).createShader(box),
      )
      ..drawRect(
        box,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x00000000), Color(0xFF000000)],
          ).createShader(box),
      )
      ..restore()
      .._ring(
        Offset(color.saturation * size.width, (1 - color.value) * size.height),
        color.toColor(),
      );
  }

  @override
  bool shouldRepaint(_ShadePainter old) => old.color != color;
}

class _HuePainter extends CustomPainter {
  const _HuePainter(this.hue);

  final double hue;

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(box, const Radius.circular(6)),
        Paint()
          ..shader = LinearGradient(
            colors: [
              for (var step = 0; step <= 6; step++)
                HSVColor.fromAHSV(1, step * 60 % 360, 1, 1).toColor(),
            ],
          ).createShader(box),
      )
      .._ring(
        Offset(hue / 360 * size.width, size.height / 2),
        HSVColor.fromAHSV(1, hue, 1, 1).toColor(),
      );
  }

  @override
  bool shouldRepaint(_HuePainter old) => old.hue != hue;
}

extension on Canvas {
  void _ring(Offset at, Color color) {
    drawCircle(at, 7.5, Paint()..color = const Color(0x66000000));
    drawCircle(at, 6.5, Paint()..color = const Color(0xFFFFFFFF));
    drawCircle(at, 4.5, Paint()..color = color);
  }
}
