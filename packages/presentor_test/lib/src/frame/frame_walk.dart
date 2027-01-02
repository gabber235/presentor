import "dart:math";

import "package:flutter/rendering.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/src/frame/gradient_strength.dart";
import "package:presentor_test/src/frame/ink.dart";
import "package:presentor_test/src/frame/recording_canvas.dart";
import "package:presentor_test/src/frame/shape.dart";

/// Goes through everything a slide laid out and collects what is visible.
class FrameWalk {
  /// A walk through what is under [root], whose corner is the canvas's own.
  FrameWalk(this.root);

  /// The box whose size is the canvas.
  final RenderBox root;

  /// The visible shapes found so far, from the bottom up.
  final shapes = <Shape>[];

  /// The colour of the topmost fill of the whole canvas so far.
  Color? background;

  /// Collects the shapes of [object] and of everything in it that shows
  /// inside [clip], each cut off by the [regions] around it.
  void visit(
    RenderObject object, {
    required double opacity,
    required Rect clip,
    required List<Shape> regions,
    required int? page,
  }) {
    if (object is RenderOffstage && object.offstage) return;
    final alpha = opacity * _ownOpacity(object);
    if (alpha < invisible) return;
    // The room of a slot draws nothing of its own, and the view it lays
    // out to measure is never painted. It draws the actors that stand in
    // it in the page's paint order, right here in the picture, as faded
    // and cut as the page around it; every other actor is drawn by its
    // world, and seen there.
    if (object is RenderSlotBox) {
      object.visitPainted(
        (view, presence) => visit(
          view,
          opacity: alpha * presence,
          clip: clip,
          regions: regions,
          page: page,
        ),
      );
      return;
    }
    var inside = regions;
    var bounds = clip;
    final inLine = <Shape>[];

    if (object is RenderBox && object.hasSize) {
      final transform = object.getTransformTo(root);
      Rect onCanvas(Rect local) => MatrixUtils.transformRect(transform, local);
      final box = onCanvas(Offset.zero & object.size);

      if (object.clips) bounds = bounds.intersect(box);
      if (bounds.isEmpty) return;

      /// Adds the shape of [kind] at [rect] to the frame when it is seen,
      /// and returns it either way.
      Shape add(
        ShapeKind kind,
        Rect rect, {
        String? label,
        bool solid = false,
        Color? color,
        double Function(Rect area)? strength,
        double? fontSize,
        EdgeInsets? overflow,
        bool Function(Offset point)? outline,
        List<Shape> holds = const [],
        bool isBorder = false,
      }) {
        final cut = rect.intersect(bounds);
        final shape = Shape(
          kind: kind,
          bounds: cut,
          drawn: rect,
          source: object.runtimeType.toString(),
          label: label,
          solid: solid,
          color: color,
          fontSize: fontSize,
          opacity: alpha,
          strength: strength,
          outline: outline,
          holds: holds,
          regions: inside,
          isBorder: isBorder,
          page: page,
          overflow: overflow,
        );
        if (cut.width <= 0 || cut.height <= 0) return shape;
        // A fill of the whole canvas is the slide's background; a see
        // through one, such as a layer that dims the slide, tints the
        // background below it.
        if (solid &&
            color != null &&
            kind == ShapeKind.box &&
            cut == Offset.zero & root.size) {
          final seen = color.withValues(alpha: color.a * alpha);
          if (seen.a >= 1) {
            background = seen;
            return shape;
          }
          if (background case final below?) {
            background = Color.alphaBlend(seen, below);
            return shape;
          }
        }
        shapes.add(shape);
        return shape;
      }

      /// Adds the text of [paragraph], which reads as [text] on the slide.
      void addText(
        RenderParagraph paragraph,
        String text, {
        List<Shape> holds = const [],
      }) {
        final lines = paragraph.inkLines;
        if (text.trim().isEmpty || lines.isEmpty) return;
        final onto = paragraph.getTransformTo(root);
        final back = Matrix4.tryInvert(onto);
        add(
          _isIcon(text) ? ShapeKind.icon : ShapeKind.text,
          MatrixUtils.transformRect(onto, lines.around),
          label: text,
          solid: true,
          outline: back == null
              ? null
              : (point) => lines.hold(MatrixUtils.transformPoint(back, point)),
          holds: holds,
          color: paragraph.text.styled((style) => style.color),
          fontSize: switch (paragraph.fontSize) {
            final size? => size * onto.getMaxScaleOnAxis(),
            null => null,
          },
        );
      }

      /// How opaque a fill of [color] and [gradient] over this box is in a part
      /// of the canvas.
      double Function(Rect)? strengthOf(
        Color? color,
        Gradient? gradient,
        DecorationImage? image,
      ) {
        if (image != null) return null;
        if (gradient == null) return (_) => color?.a ?? 1;
        return (area) {
          final back = Matrix4.tryInvert(transform);
          if (back == null) return 1;
          return gradient.strengthIn(
            MatrixUtils.transformRect(back, area),
            of: Offset.zero & object.size,
          );
        };
      }

      switch (object) {
        case RenderLiveStandIn(:final label):
          add(ShapeKind.image, box, label: label, solid: true);
        case RenderCover(
          covers: true,
          :final standInWords,
          :final standInFills,
        ):
          if (standInWords case (:final paragraph, :final words)) {
            addText(paragraph, words);
          }
          if (standInFills) add(ShapeKind.image, box, solid: true);
        case RenderInspect(:final name, :final isBorder):
          inside = [
            ...regions,
            add(ShapeKind.region, box, label: name, isBorder: isBorder),
          ];
        case RenderParagraph():
          addText(object, object.text.toPlainText(), holds: inLine);
        case RenderDecoratedBox(:final BoxDecoration decoration):
          final plain = decoration.gradient == null && decoration.image == null;
          final filled = (decoration.color?.a ?? 0) > invisible || !plain;
          if (filled) {
            add(
              ShapeKind.box,
              box,
              solid: true,
              color: plain ? decoration.color : null,
              strength: strengthOf(
                decoration.color,
                decoration.gradient,
                decoration.image,
              ),
            );
          } else if (decoration.border != null) {
            add(ShapeKind.outline, box);
          }
        case RenderDecoratedBox(:final ShapeDecoration decoration):
          final plain = decoration.gradient == null && decoration.image == null;
          final filled = (decoration.color?.a ?? 0) > invisible || !plain;
          if (filled) {
            add(
              ShapeKind.box,
              box,
              solid: true,
              color: plain ? decoration.color : null,
              strength: strengthOf(
                decoration.color,
                decoration.gradient,
                decoration.image,
              ),
            );
          } else if (decoration.shape case OutlinedBorder(
            :final side,
          ) when side.style != BorderStyle.none) {
            add(ShapeKind.outline, box);
          }
        case RenderImage(:final image?):
          if (image.width > 0) add(ShapeKind.image, box, solid: true);
        case RenderPhysicalModel(:final color) ||
            RenderPhysicalShape(:final color):
          if (color.a > invisible) {
            add(ShapeKind.box, box, solid: true, color: color);
          }
        case RenderCustomPaint():
          for (final painter in [object.painter, object.foregroundPainter]) {
            if (painter == null) continue;
            final recorder = RecordingCanvas(
              transform: transform,
              clip: bounds,
              opacity: alpha,
              source: painter.runtimeType.toString(),
              regions: inside,
              page: page,
              shapes: shapes,
            );
            painter.paint(recorder, object.size);
          }
        case ShapePainting():
          object.paintShapes(
            RecordingCanvas(
              transform: transform,
              clip: bounds,
              opacity: alpha,
              source: object.runtimeType.toString(),
              regions: inside,
              page: page,
              shapes: shapes,
            ),
          );
        case DebugOverflowIndicatorMixin():
          if (object.overflow case final overflow?) {
            add(ShapeKind.overflow, box, overflow: overflow);
          }
        default:
          // Flutter keeps the render object of ColoredBox, which Container
          // uses for its colour, private, so it is found by its type name.
          if (object.runtimeType.toString() == "_RenderColoredBox") {
            final color = (object as dynamic).color as Color;
            if (color.a > invisible) {
              add(ShapeKind.box, box, solid: true, color: color);
            }
          }
      }
    }

    // What a stand-in for live content draws is never seen live.
    if (object is RenderLiveStandIn) return;
    if (object case RenderCover(covers: true)) return;
    // A world paints only the actors that show, each as present as it is.
    // What the page of a slide draws is on that page; every other actor
    // stands over the pages, on none of them.
    if (object is RenderWorld) {
      object.visitPainted(
        (view, presence) => visit(
          view,
          opacity: alpha * presence,
          clip: bounds,
          regions: inside,
          page: switch (view.parentData) {
            WorldParentData(actor: SlidePage(:final index)) => index,
            _ => null,
          },
        ),
      );
      return;
    }
    final before = shapes.length;
    // A parent may leave children out, such as an indexed stack that paints
    // only the child it shows, and cut each child to a part of its own, such
    // as a wipe between two pages.
    object.visitChildren((child) {
      if (!object.paintsChild(child)) return;
      final cut = object.describeApproximatePaintClip(child);
      final clip = switch (cut) {
        final cut? when object is RenderBox && object.hasSize =>
          bounds.intersect(
            MatrixUtils.transformRect(object.getTransformTo(root), cut),
          ),
        _ => bounds,
      };
      if (clip.isEmpty) return;
      visit(child, opacity: alpha, clip: clip, regions: inside, page: page);
    });
    if (object is RenderParagraph) inLine.addAll(shapes.skip(before));
  }

  static double _ownOpacity(RenderObject object) => switch (object) {
    RenderOpacity(:final opacity) => opacity,
    RenderAnimatedOpacity(:final opacity) => opacity.value,
    // A wash covers what the box draws with the page: it shows as far as
    // the wash leaves it.
    RenderWashed(:final wash) => 1 - wash.clamp(0.0, 1.0),
    _ => 1,
  };

  /// Whether [text] is a single glyph of an icon font, which use the
  /// private use area of Unicode.
  static bool _isIcon(String text) {
    final runes = text.runes.toList();
    return runes.length == 1 &&
        runes.single >= 0xE000 &&
        runes.single <= 0xF8FF;
  }
}

extension on RenderBox {
  /// Whether it cuts what its children paint to its own box, the way it
  /// paints itself.
  bool get clips => switch (this) {
    RenderClipRect(:final clipBehavior) ||
    RenderClipRRect(:final clipBehavior) ||
    RenderClipOval(:final clipBehavior) ||
    RenderClipPath(:final clipBehavior) ||
    RenderClipRSuperellipse(:final clipBehavior) ||
    RenderPhysicalModel(:final clipBehavior) ||
    RenderPhysicalShape(:final clipBehavior) ||
    RenderFlow(:final clipBehavior) ||
    // A viewport clips only once its content overflows it, and what it
    // would cut is scrolled out of it, so it counts as always clipping.
    RenderViewportBase(:final clipBehavior) ||
    RenderListWheelViewport(:final clipBehavior) => clipBehavior != Clip.none,
    // These clip only once what is in them overflows them.
    RenderFlex(:final clipBehavior, :final direction) =>
      clipBehavior != Clip.none && _overflows(along: direction),
    RenderStack(:final clipBehavior) ||
    RenderWrap(:final clipBehavior) ||
    RenderFittedBox(:final clipBehavior) ||
    RenderAnimatedSize(:final clipBehavior) ||
    RenderConstraintsTransformBox(
      :final clipBehavior,
    ) => clipBehavior != Clip.none && _overflows(),
    _ => false,
  };

  /// Whether a child reaches outside this box, [along] one axis only when
  /// given, as a [RenderFlex] counts only its main axis.
  bool _overflows({Axis? along}) {
    final reach = _reach(along: along);
    return [
      reach.left,
      reach.top,
      reach.right,
      reach.bottom,
    ].any((side) => side > 0.5);
  }

  /// How far its children reach past each edge of this box, [along] one
  /// axis only when given.
  EdgeInsets _reach({Axis? along}) {
    final horizontal = along != Axis.vertical;
    final vertical = along != Axis.horizontal;
    var reach = EdgeInsets.zero;
    visitChildren((child) {
      if (child is! RenderBox || !child.hasSize) return;
      final rect = MatrixUtils.transformRect(
        child.getTransformTo(this),
        Offset.zero & child.size,
      );
      reach = EdgeInsets.fromLTRB(
        horizontal ? max(reach.left, -rect.left) : 0,
        vertical ? max(reach.top, -rect.top) : 0,
        horizontal ? max(reach.right, rect.right - size.width) : 0,
        vertical ? max(reach.bottom, rect.bottom - size.height) : 0,
      );
    });
    return reach;
  }

  /// How far its content reaches past each edge of its box where Flutter
  /// marks it as overflowing with yellow and black stripes
  /// ([DebugOverflowIndicatorMixin]), or `null` when it does not.
  ///
  /// Whether it overflows is Flutter's own judgement, which it shows in
  /// [toStringShort] outside release builds; how far is measured from the
  /// children, along the main axis only for a [RenderFlex], as Flutter
  /// counts it. A [RenderConstraintsTransformBox] marks an overflow only
  /// when it does not clip it.
  EdgeInsets? get overflow {
    if (this is! DebugOverflowIndicatorMixin) return null;
    if (this case RenderConstraintsTransformBox(
      :final clipBehavior,
    ) when clipBehavior != Clip.none) {
      return null;
    }
    if (!toStringShort().endsWith(" OVERFLOWING")) return null;
    return _reach(
      along: switch (this) {
        RenderFlex(:final direction) => direction,
        _ => null,
      },
    );
  }
}

extension on RenderParagraph {
  /// The size of its text before the canvas scales it.
  double? get fontSize => switch (text.styled((style) => style.fontSize)) {
    final size? => textScaler.scale(size),
    null => null,
  };

  /// The areas the glyphs of its text cover, in its own coordinates, one per
  /// word and line: as wide as the word, and from the baseline as high and low
  /// as glyphs reach.
  ///
  /// White space is left out of the width: the space a line wraps at hangs
  /// past the paragraph, but shows nothing there.
  List<Ink> get inkLines {
    final plain = text.toPlainText();
    final pieces = [
      for (final word in RegExp(r"\S+").allMatches(plain))
        for (final box in getBoxesForSelection(
          TextSelection(baseOffset: word.start, extentOffset: word.end),
        ))
          (box: box.toRect(), descends: descends(word.group(0)!)),
    ];
    if (pieces.isEmpty) return const [];
    final em = fontSize;
    final baseline = getDryBaseline(constraints, TextBaseline.alphabetic);
    if (em == null || baseline == null) {
      return [for (final (:box, descends: _) in pieces) (area: box, body: box)];
    }
    // Every line sits as far below the top of its box as the first.
    final drop = baseline - pieces.first.box.top;
    return [
      for (final (:box, :descends) in pieces)
        inkIn(box.left, box.right, box.top + drop, em, descends: descends),
    ];
  }
}

extension on InlineSpan {
  /// The first [value] the styles of this span and the spans in it give.
  T? styled<T>(T? Function(TextStyle style) value) {
    if (style case final style? when value(style) != null) return value(style);
    T? found;
    visitDirectChildren((child) {
      found = child.styled(value);
      return found == null;
    });
    return found;
  }
}
