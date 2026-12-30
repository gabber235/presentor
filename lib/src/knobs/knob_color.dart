import "dart:math";

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/knobs/knob_edit.dart";

/// A colour to pick, to write as `#3A5BFF`, or to take from [swatches], with
/// the pointer or the keys.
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

class _KnobColorState extends State<KnobColor> with HoldsEdit {
  static const _kind = ColorKind();

  bool _open = false;

  /// The colour in hand. It keeps its hue where the colour has none, such as
  /// on the way through white.
  HSVColor? _hand;

  HSVColor get _color => _hand ?? HSVColor.fromColor(edit.value);

  @override
  KnobEdit<Color> get edit => widget.edit;

  void _pick(HSVColor color) {
    hold();
    setState(() => _hand = color);
    edit.change(color.toColor());
  }

  @override
  void didUpdateWidget(KnobColor oldWidget) {
    super.didUpdateWidget(oldWidget);
    final shown = edit.value.toARGB32();
    if (_hand?.toColor().toARGB32() != shown) _hand = null;
  }

  Widget _swatch(
    Color color, {
    required String label,
    required VoidCallback onTap,
    Size size = const Size(22, 22),
    bool chosen = false,
  }) => Semantics(
    button: true,
    label: label,
    child: Material(
      color: color,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: BorderSide(
          color: chosen ? StudioColors.accent : StudioColors.raised,
          width: chosen ? 2 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        customBorder: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(6),
        ),
        focusColor: const Color(0x66FFFFFF),
        child: SizedBox.fromSize(size: size),
      ),
    ),
  );

  Widget _slide(
    String label, {
    required double height,
    required HSVColor Function(double x, double y) at,
    required HSVColor Function(Offset by) move,
    required CustomPainter painter,
  }) => Semantics(
    label: label,
    child: KnobKeys(
      edit,
      move: (_, by) => (_hand = move(by)).toColor(),
      child: LayoutBuilder(
        builder: (context, box) {
          void pick(Offset place) => _pick(
            at(
              (place.dx / box.maxWidth).clamp(0, 1),
              (place.dy / height).clamp(0, 1),
            ),
          );
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanDown: (details) => pick(details.localPosition),
            onPanUpdate: (details) => pick(details.localPosition),
            onPanEnd: (_) => letGo(),
            onPanCancel: letGo,
            child: CustomPaint(
              size: Size(box.maxWidth, height),
              painter: painter,
            ),
          );
        },
      ),
    ),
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
              edit.value,
              label: "Pick a colour",
              onTap: () => setState(() => _open = !_open),
              size: const Size(44, 32),
              chosen: _open,
            ),
            Expanded(
              child: KnobEntry<Color>(
                edit,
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
                _swatch(
                  swatch,
                  label: "${_kind.save(swatch)}",
                  onTap: () => edit.set(swatch),
                ),
            ],
          ),
        if (_open) ...[
          _slide(
            "Shade",
            height: 110,
            at: (x, y) => _color.withSaturation(x).withValue(1 - y),
            move: (by) => _color
                .withSaturation((_color.saturation + by.dx / 100).clamp(0, 1))
                .withValue((_color.value - by.dy / 100).clamp(0, 1)),
            painter: _ShadePainter(color),
          ),
          _slide(
            "Hue",
            height: 14,
            at: (x, _) => _color.withHue(min(x * 360, 359.9)),
            move: (by) => _color.withHue((_color.hue + by.dx - by.dy) % 360),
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
