import "dart:math";
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter/services.dart";
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor/recovery.dart";
import "package:presentor/takes.dart";

import "geometry.dart";

part "count.dart";
part "desk.dart";
part "diagonal.dart";
part "door.dart";
part "fit.dart";
part "fold.dart";
part "hinge.dart";
part "length.dart";
part "nest.dart";
part "paper.dart";
part "poster.dart";
part "square.dart";
part "ticket.dart";

final _lift = Signal.constant(0.0, debugLabel: "corner");
final _order = Signal.constant(0.0, debugLabel: "order");

final foldInHalfDeck = Deck(
  title: "Fold it in half",
  designSize: null,
  credit: false,
  builder: (_, child) => TakeSignals(
    saved: [
      SavedSignal("corner", _lift),
      SavedSignal("fill", _crop),
      SavedSignal("hinge", _angle),
      SavedSignal("creased", _creased),
      SavedSignal("alignment", _align),
      SavedSignal("compass", _swing),
      SavedSignal("ratio", _ratio),
      SavedSignal("sheet", _picked),
      SavedSignal("height", _rise),
      SavedSignal("pairs", _pairs),
      SavedSignal("requested", _requested),
      SavedSignal("ticket", _chosen),
      SavedSignal("lift", _pick),
      SavedSignal("compare", _compare),
    ],
    child: child,
  ),
  slides: [
    _Page("poster", _poster, (ref) sync* {
      yield ref.stage("bloom", (ref) sync* {
        ref.say("We've made a poster for a flower show.");
        yield _lift(.75, 520.ms, curve: Curves.easeOut);
        yield _lift(0, 480.ms, curve: Curves.easeInOut);
      });
      yield ref.stage("ticket", (ref) sync* {
        ref.say(
          "Now we need a ticket. Can we keep every petal and still fit the name?",
        );
        yield _order(1, 770.ms, curve: Curves.easeInOutCubic);
      });
    }),
    const _Page("square", _square, _trySquare),
    const _Page("paper", _fold, _startAgain),
    const _Page("fit", _fit, _checkFit),
    const _Page("diagonal", _diagonal, _measure),
    const _Page("test", _length, _testLength),
    const _Page("inside", _nest, _openPoster),
    const _Page("ticket", _ticket, _ticketScript),
    const _Page("house", _count, _fill),
    const _Page("door", _door, _give),
  ],
);

class _Page extends Slide {
  const _Page(this.id, this.compose, this.actions);

  @override
  final String id;
  final void Function(_Table) compose;
  final ScriptGenerator actions;

  @override
  bool get hasFooter => false;

  @override
  Iterable<Script> script(AnimationRef ref) => actions(ref);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => ConsumerBuilder(
      builder: (context, ref) {
        final table = _Table(context, ref, box.biggest);
        compose(table);
        return table.build();
      },
    ),
  );
}

class _Table {
  _Table(BuildContext context, this.ref, Size view)
    : show = context
          .findAncestorWidgetOfExactType<PresentationData>()
          ?.presentor,
      scale = view.shortestSide / 1080,
      size = view / (view.shortestSide / 1080);

  final WidgetRef ref;
  final Presentor? show;
  final double scale;
  final Size size;
  final layers = <Widget>[];
  Color stock = _cream;

  double get w => size.width;
  double get h => size.height;
  bool get tall => w < h;
  Offset at(double x, double y) => Offset(w * x, h * y);
  Offset get centre => at(.5, .5);
  double get printWidth => tall ? min(852, h * .398) : min(646, w * .408);
  Offset get printCentre => tall ? at(.5, .647) : at(.714, .49);
  Offset get heading => tall ? at(.5, .175) : at(.24, .5);

  void next() {
    final live = show;
    if (live == null) return;
    final before = live.position.value;
    live.nextStage();
    if (live.reducesMotion && live.position.value == before) live.nextStage();
  }

  void move(Signal<double> signal, double end, [int ms = 320]) {
    show?.scripts.play(
      signal(end, ms.ms, curve: Curves.easeInOut).keyed(signal.debugLabel!),
    );
  }

  void draw(void Function(Canvas) paint) {
    layers.add(IgnorePointer(child: CustomPaint(painter: _Art(scale, paint))));
  }

  void control(
    Rect area,
    String label,
    VoidCallback tap, {
    void Function(Offset)? drag,
    VoidCallback? release,
    VoidCallback? hold,
    void Function(Offset)? point,
    void Function(bool)? focus,
    void Function(int)? adjust,
  }) {
    final rect = Rect.fromCenter(
      center: area.center * scale,
      width: max(48, area.width * scale),
      height: max(48, area.height * scale),
    );
    layers.add(
      Positioned.fromRect(
        rect: rect,
        child: _Control(
          label: label,
          tap: tap,
          drag: drag == null ? null : (p) => drag((rect.topLeft + p) / scale),
          release: release,
          hold: hold,
          point: point == null
              ? null
              : (p) => point((rect.topLeft + p) / scale),
          focus: focus,
          adjust: adjust,
        ),
      ),
    );
  }

  Widget build() => ColoredBox(
    color: stock,
    child: Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(child: CustomPaint(painter: _Desk(this))),
        ...layers,
      ],
    ),
  );
}

class _Art extends CustomPainter {
  const _Art(this.scale, this.picture);
  final double scale;
  final void Function(Canvas) picture;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(scale);
    picture(canvas);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Art oldDelegate) => true;
}

class _Control extends StatefulWidget {
  const _Control({
    required this.label,
    required this.tap,
    this.drag,
    this.release,
    this.hold,
    this.point,
    this.focus,
    this.adjust,
  });
  final String label;
  final VoidCallback tap;
  final ValueChanged<Offset>? drag;
  final VoidCallback? release;
  final VoidCallback? hold;
  final ValueChanged<Offset>? point;
  final ValueChanged<bool>? focus;
  final ValueChanged<int>? adjust;

  @override
  State<_Control> createState() => _ControlState();
}

class _ControlState extends State<_Control> {
  bool focused = false;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: widget.label,
    button: true,
    onTap: widget.tap,
    onIncrease: widget.adjust == null ? null : () => widget.adjust!(1),
    onDecrease: widget.adjust == null ? null : () => widget.adjust!(-1),
    child: FocusableActionDetector(
      mouseCursor: SystemMouseCursors.click,
      onShowFocusHighlight: (value) => setState(() => focused = value),
      onFocusChange: widget.focus,
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.arrowUp): _Adjust(1),
        SingleActivator(LogicalKeyboardKey.arrowDown): _Adjust(-1),
      },
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.tap();
            return null;
          },
        ),
        if (widget.adjust != null)
          _Adjust: CallbackAction<_Adjust>(
            onInvoke: (action) {
              widget.adjust!(action.direction);
              return null;
            },
          ),
      },
      child: GestureDetector(
        excludeFromSemantics: true,
        behavior: HitTestBehavior.opaque,
        onTap: widget.point == null ? widget.tap : null,
        onTapUp: widget.point == null
            ? null
            : (event) => widget.point!(event.localPosition),
        onLongPress: widget.hold,
        onPanStart: widget.drag == null
            ? null
            : (d) => widget.drag!(d.localPosition),
        onPanUpdate: widget.drag == null
            ? null
            : (d) => widget.drag!(d.localPosition),
        onPanEnd: widget.drag == null ? null : (_) => widget.release?.call(),
        onPanCancel: widget.release,
        child: focused
            ? DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(width: 3, color: _blue),
                ),
              )
            : null,
      ),
    ),
  );
}

class _Adjust extends Intent {
  const _Adjust(this.direction);
  final int direction;
}
