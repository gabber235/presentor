import "dart:math";
import "dart:ui";

/// A point on the moving paper and its position on the table.
class Camera {
  const Camera(this.anchor, this.position, this.scale);
  final Offset anchor;
  final Offset position;
  final double scale;

  Offset project(Offset p) => position + (p - anchor) * scale;
  Offset world(Offset p) => anchor + (p - position) / scale;
  Rect view(Size size) => world(Offset.zero) & (size / scale);
  Rect projectRect(Rect r) => project(r.topLeft) & (r.size * scale);

  Camera towards(Camera end, double t) => Camera(
    end.anchor,
    Offset.lerp(project(end.anchor), end.position, t)!,
    scale * pow(end.scale / scale, t),
  );
}

/// The ideal fold is independent of the rounding used at the paper mill.
extension Fold on double {
  double get foldedRatio => 2 / this;

  double get snapped => (this - sqrt2).abs() <= .045 ? sqrt2 : this;

  double get projection => cos(this * pi);
  double get rise => sin(this * pi);
}

/// A0 through A8, in order, with each cut turning a quarter turn.
List<Rect> nest(Rect poster, {required bool portrait}) {
  final sheets = [poster];
  for (var i = 0; i < 8; i++) {
    final r = sheets.last;
    sheets.add(switch ((i + (portrait ? 1 : 0)) % 4) {
      0 => Rect.fromLTRB(r.center.dx, r.top, r.right, r.bottom),
      1 => Rect.fromLTRB(r.left, r.center.dy, r.right, r.bottom),
      2 => Rect.fromLTRB(r.left, r.top, r.center.dx, r.bottom),
      _ => Rect.fromLTRB(r.left, r.top, r.right, r.center.dy),
    });
  }
  return sheets;
}

/// Common cuts leave the spare millimetres around the outside of the block.
class Run {
  const Run(this.pairs);
  final int pairs;
  static const poster = Rect.fromLTWH(-4.5, -2.5, 841, 1189);
  static const ticket = Size(52, 74);
  int get across => 1 << ((pairs + 1) ~/ 2);
  int get down => 1 << (pairs ~/ 2);
  int get count => across * down;
  Rect get block =>
      Rect.fromLTWH(0, 0, ticket.width * across, ticket.height * down);
  Rect cell(int index) =>
      Offset(index % across * ticket.width, index ~/ across * ticket.height) &
      ticket;
  int indexAt(Offset p) =>
      (p.dy / ticket.height).floor().clamp(0, down - 1) * across +
      (p.dx / ticket.width).floor().clamp(0, across - 1);
}
