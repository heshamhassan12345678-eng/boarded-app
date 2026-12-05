import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/painting.dart' show TextPainter, TextSpan, TextStyle;

import 'image_library.dart';
import 'items.dart';
import 'stroke_painter.dart';

/// Paints any board item in page coordinates. Shape outlines are built once per
/// item and cached, like stroke paths.
void paintItem(Canvas canvas, BoardItem item, {ImageLibrary? images}) {
  final (cuts, whole) = switch (item) {
    ShapeItem() => (item.cuts, item.wholeBounds),
    LineItem() => (item.cuts, item.wholeBounds),
    _ => (const <Cut>[], Rect.zero),
  };
  if (cuts.isEmpty) {
    _paintWhole(canvas, item, images);
    return;
  }
  // Paint the whole item on its own layer, then clear the parts that are gone.
  final layer = whole.inflate(2);
  canvas.saveLayer(layer, Paint());
  _paintWhole(canvas, item, images);
  final clear = Paint()..blendMode = BlendMode.clear;
  for (final cut in cuts) {
    switch (cut.kind) {
      case CutKind.track when cut.points.length == 1:
        canvas.drawCircle(cut.points.first, cut.radius, clear);
      case CutKind.track:
        canvas.drawPath(
          Path()..addPolygon(cut.points, false),
          Paint()
            ..blendMode = BlendMode.clear
            ..style = PaintingStyle.stroke
            ..strokeWidth = cut.radius * 2
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      case CutKind.inside:
        canvas.drawPath(
          Path()
            ..fillType = PathFillType.evenOdd
            ..addPolygon(cut.points, true),
          clear,
        );
      case CutKind.outside:
        canvas.drawPath(
          Path()
            ..fillType = PathFillType.evenOdd
            ..addRect(layer)
            ..addPolygon(cut.points, true),
          clear,
        );
    }
  }
  canvas.restore();
}

void _paintWhole(Canvas canvas, BoardItem item, ImageLibrary? images) {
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

void _paintShape(Canvas canvas, ShapeItem s) {
  final path = s.path;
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
