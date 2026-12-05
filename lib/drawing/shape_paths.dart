import 'dart:math' as math;
import 'dart:ui';

import 'items.dart';

final Expando<Path> _paths = Expando('shape paths');

/// The outline of [s] as drawn, made once per shape.
Path pathOfShape(ShapeItem s) => _paths[s] ??= shapePath(
  s.kind,
  s.rect,
  flipX: s.b.dx < s.a.dx,
  flipY: s.b.dy < s.a.dy,
);

/// The outline of a [kind] filling [r]. Shapes that are not symmetric (block arrow,
/// right triangle, speech bubble...) are mirrored to follow the drag direction.
Path shapePath(
  ShapeKind kind,
  Rect r, {
  bool flipX = false,
  bool flipY = false,
}) {
  final l = r.left, t = r.top, w = r.width, h = r.height;
  Offset p(double x, double y) =>
      Offset(l + w * (flipX ? 1 - x : x), t + h * (flipY ? 1 - y : y));
  Path poly(List<Offset> pts) => Path()..addPolygon(pts, true);
  List<Offset> regular(int n, double start) => [
    for (var i = 0; i < n; i++)
      p(
        0.5 + 0.5 * math.cos(start + 2 * math.pi * i / n),
        0.5 + 0.5 * math.sin(start + 2 * math.pi * i / n),
      ),
  ];
  switch (kind) {
    case ShapeKind.rectangle:
      return Path()..addRect(r);
    case ShapeKind.roundedRectangle:
      return Path()..addRRect(
        RRect.fromRectAndRadius(r, Radius.circular(math.min(w, h) * 0.18)),
      );
    case ShapeKind.ellipse:
      return Path()..addOval(r);
    case ShapeKind.diamond:
      return poly([p(0.5, 0), p(1, 0.5), p(0.5, 1), p(0, 0.5)]);
    case ShapeKind.parallelogram:
      return poly([p(0.22, 0), p(1, 0), p(0.78, 1), p(0, 1)]);
    case ShapeKind.triangle:
      return poly([p(0.5, 0), p(1, 1), p(0, 1)]);
    case ShapeKind.rightTriangle:
      return poly([p(0, 0), p(1, 1), p(0, 1)]);
    case ShapeKind.trapezoid:
      return poly([p(0.22, 0), p(0.78, 0), p(1, 1), p(0, 1)]);
    case ShapeKind.pentagon:
      return poly(regular(5, -math.pi / 2));
    case ShapeKind.hexagon:
      return poly(regular(6, 0));
    case ShapeKind.octagon:
      return poly(regular(8, math.pi / 8));
    case ShapeKind.star:
      return poly([
        for (var i = 0; i < 10; i++)
          p(
            0.5 +
                (i.isEven ? 0.5 : 0.21) *
                    math.cos(-math.pi / 2 + math.pi * i / 5),
            0.53 +
                (i.isEven ? 0.5 : 0.21) *
                    math.sin(-math.pi / 2 + math.pi * i / 5),
          ),
      ]);
    case ShapeKind.cross:
      const a = 1 / 3, b = 2 / 3;
      return poly([
        p(a, 0), p(b, 0), p(b, a), p(1, a), p(1, b), p(b, b), //
        p(b, 1), p(a, 1), p(a, b), p(0, b), p(0, a), p(a, a),
      ]);
    case ShapeKind.blockArrow:
      return poly([
        p(0, 0.3),
        p(0.6, 0.3),
        p(0.6, 0),
        p(1, 0.5),
        p(0.6, 1),
        p(0.6, 0.7),
        p(0, 0.7),
      ]);
    case ShapeKind.heart:
      final top = p(0.5, 0.28), bottom = p(0.5, 0.98);
      return Path()
        ..moveTo(top.dx, top.dy)
        ..cubicTo(
          p(0.5, 0.06).dx,
          p(0.5, 0.06).dy,
          p(0.12, -0.02).dx,
          p(0.12, -0.02).dy,
          p(0.04, 0.24).dx,
          p(0.04, 0.24).dy,
        )
        ..cubicTo(
          p(-0.03, 0.47).dx,
          p(-0.03, 0.47).dy,
          p(0.22, 0.72).dx,
          p(0.22, 0.72).dy,
          bottom.dx,
          bottom.dy,
        )
        ..cubicTo(
          p(0.78, 0.72).dx,
          p(0.78, 0.72).dy,
          p(1.03, 0.47).dx,
          p(1.03, 0.47).dy,
          p(0.96, 0.24).dx,
          p(0.96, 0.24).dy,
        )
        ..cubicTo(
          p(0.88, -0.02).dx,
          p(0.88, -0.02).dy,
          p(0.5, 0.06).dx,
          p(0.5, 0.06).dy,
          top.dx,
          top.dy,
        )
        ..close();
    case ShapeKind.cloud:
      var cloud = Path()
        ..addOval(
          Rect.fromLTRB(l + w * 0.12, t + h * 0.3, l + w * 0.88, t + h * 0.9),
        );
      for (final (x, y, rx, ry) in const [
        (0.24, 0.62, 0.22, 0.27),
        (0.42, 0.38, 0.22, 0.3),
        (0.64, 0.36, 0.2, 0.27),
        (0.8, 0.6, 0.2, 0.26),
        (0.55, 0.72, 0.24, 0.26),
      ]) {
        final c = p(x, y);
        cloud = Path.combine(
          PathOperation.union,
          cloud,
          Path()..addOval(
            Rect.fromCenter(center: c, width: w * rx * 2, height: h * ry * 2),
          ),
        );
      }
      return cloud;
    case ShapeKind.speechBubble:
      final body = Path()
        ..addRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(l, t, l + w, t + h * 0.78),
            Radius.circular(math.min(w, h) * 0.16),
          ),
        );
      final tail = poly([p(0.2, 0.7), p(0.42, 0.7), p(0.14, 1)]);
      if (flipY) {
        body.reset();
        body.addRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(l, t + h * 0.22, l + w, t + h),
            Radius.circular(math.min(w, h) * 0.16),
          ),
        );
      }
      return Path.combine(PathOperation.union, body, tail);
  }
}
