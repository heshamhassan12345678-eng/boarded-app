import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/painting.dart' show TextPainter, TextSpan, TextStyle;

import 'image_library.dart';
import 'items.dart';
import 'stroke_painter.dart';

/// Paints any board item in page coordinates. Shape outlines are built once per
/// item and cached, like stroke paths.
void paintItem(Canvas canvas, BoardItem item, {ImageLibrary? images}) {
  switch (item) {
    case Stroke():
      paintStroke(canvas, item);
    case ShapeItem():
      _paintShape(canvas, item);
    case LineItem():
      _paintLine(canvas, item);
    case TextItem():
      item.layout.paint(canvas, item.bounds.topLeft);
    case NoteItem():
      _paintNote(canvas, item);
    case ImageItem():
      _paintImage(canvas, item, images);
  }
}

final Expando<Path> _shapePaths = Expando('shape paths');

void _paintShape(Canvas canvas, ShapeItem s) {
  final path = _shapePaths[s] ??= shapePath(
    s.kind,
    s.rect,
    flipX: s.b.dx < s.a.dx,
    flipY: s.b.dy < s.a.dy,
  );
  if (s.filled) {
    canvas.drawPath(path, Paint()..color = s.color.withValues(alpha: 0.22));
  }
  canvas.drawPath(
    path,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s.width
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = s.color,
  );
}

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

void _paintLine(Canvas canvas, LineItem s) {
  final paint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = s.width
    ..strokeCap = StrokeCap.round
    ..color = s.color;
  final c = s.control, len = s.tipLength;
  // Pull the line back under each arrow head so its round end does not poke out.
  Offset back(Offset tip, Offset from) {
    final d = tip - from;
    return d.distance == 0 ? tip : tip - d / d.distance * (len * 0.7);
  }

  final a = s.startTip ? back(s.a, c) : s.a;
  final b = s.endTip ? back(s.b, c) : s.b;
  final path = Path()..moveTo(a.dx, a.dy);
  if (s.curve == 0) {
    path.lineTo(b.dx, b.dy);
  } else {
    path.quadraticBezierTo(c.dx, c.dy, b.dx, b.dy);
  }
  canvas.drawPath(path, paint);
  final fill = Paint()..color = s.color;
  if (s.endTip) canvas.drawPath(_arrowHead(s.b, s.b - c, len), fill);
  if (s.startTip) canvas.drawPath(_arrowHead(s.a, s.a - c, len), fill);
}

Path _arrowHead(Offset tip, Offset direction, double length) {
  final d = direction.distance == 0
      ? const Offset(1, 0)
      : direction / direction.distance;
  final n = Offset(-d.dy, d.dx);
  final base = tip - d * length;
  return Path()..addPolygon([
    tip,
    base + n * (length * 0.55),
    base - n * (length * 0.55),
  ], true);
}

const Color _noteText = Color(0xFF2F2A1F);

void _paintNote(Canvas canvas, NoteItem n) {
  final shape = RRect.fromRectAndRadius(
    n.rect,
    Radius.circular(n.rect.shortestSide * 0.04),
  );
  canvas
    ..drawShadow(
      Path()..addRRect(shape),
      const Color(0xFF000000),
      n.rect.shortestSide * 0.03,
      false,
    )
    ..drawRRect(shape, Paint()..color = n.color);
  if (n.text.isEmpty) return;
  final pad = n.rect.width * 0.07;
  final painter = TextPainter(
    text: TextSpan(
      text: n.text,
      style: TextStyle(
        fontFamily: TextItemStyle.inter,
        fontFamilyFallback: TextItemStyle.fallback,
        fontSize: n.rect.width / 11,
        height: 1.25,
        color: _noteText,
      ),
    ),
    textDirection: textDirectionOf(n.text),
    maxLines: math.max(
      1,
      ((n.rect.height - 2 * pad) / (n.rect.width / 11 * 1.25)).floor(),
    ),
    ellipsis: '…',
  )..layout(maxWidth: n.rect.width - 2 * pad);
  painter.paint(canvas, n.rect.topLeft + Offset(pad, pad));
  painter.dispose();
}

void _paintImage(Canvas canvas, ImageItem item, ImageLibrary? images) {
  final image = images?.imageFor(item.imageId);
  if (image == null) {
    final box = RRect.fromRectAndRadius(item.rect, const Radius.circular(8));
    canvas
      ..drawRRect(box, Paint()..color = const Color(0xFFEDEFF3))
      ..drawRRect(
        box,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = const Color(0xFFC5CAD3),
      );
    return;
  }
  canvas.drawImageRect(
    image,
    Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
    item.rect,
    Paint()..filterQuality = FilterQuality.medium,
  );
}
