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
  final outline = s.path, inner = s.inner;
  if (s.filled) canvas.drawPath(outline, Paint()..color = s.fill!);
  final pen = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = s.width
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round
    ..color = s.color;
  canvas.drawPath(styledPath(outline, s.line, s.width), pen);
  if (inner != null) canvas.drawPath(styledPath(inner, s.line, s.width), pen);
}

final Expando<Map<(LineStyle, double), Path>> _styled = Expando('dashes');

/// [path] cut into dashes or dots for [style] ([width] sets their size); solid
/// paths come back as they are. Results are kept per path.
Path styledPath(Path path, LineStyle style, double width) {
  if (style == LineStyle.solid) return path;
  final cache = _styled[path] ??= {};
  return cache[(style, width)] ??= () {
    final dash = style == LineStyle.dashed ? math.max(6.0, width * 3) : 0.01;
    final gap = style == LineStyle.dashed
        ? math.max(5.0, width * 2.2)
        : math.max(4.0, width * 2.4);
    final out = Path();
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += dash + gap) {
        out.addPath(
          metric.extractPath(d, math.min(d + dash, metric.length)),
          Offset.zero,
        );
      }
    }
    return out;
  }();
}

void _paintLine(Canvas canvas, LineItem s) {
  final pen = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = s.width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = s.color;
  final len = s.tipLength;
  // Pull the line back under each tip so its round end does not poke out.
  final a = s.a - s.startDirection * _pullBack(s.start, len);
  final b = s.b - s.endDirection * _pullBack(s.end, len);
  final path = Path()..moveTo(a.dx, a.dy);
  if (s.elbow) {
    _elbowTo(path, a, b, s.a, s.b);
  } else if (s.curve == 0) {
    path.lineTo(b.dx, b.dy);
  } else {
    final c = s.control;
    path.quadraticBezierTo(c.dx, c.dy, b.dx, b.dy);
  }
  canvas.drawPath(styledPath(path, s.line, s.width), pen);
  _paintTip(canvas, s.end, s.b, s.endDirection, len, s);
  _paintTip(canvas, s.start, s.a, s.startDirection, len, s);
}

double _pullBack(TipStyle tip, double len) => switch (tip) {
  TipStyle.triangle => len * 0.7,
  TipStyle.diamond => len * 0.9,
  TipStyle.dot => len * 0.3,
  _ => 0,
};

/// Across to halfway, down, and across again, with rounded corners. [from] and
/// [to] are the line's real ends ([a] and [b] may be pulled back under tips).
void _elbowTo(Path path, Offset a, Offset b, Offset from, Offset to) {
  final x = (from.dx + to.dx) / 2;
  final dy = to.dy - from.dy;
  final r = math.min(16.0, math.min((x - from.dx).abs(), dy.abs() / 2));
  if (r < 0.5) {
    path
      ..lineTo(x, a.dy)
      ..lineTo(x, b.dy)
      ..lineTo(b.dx, b.dy);
    return;
  }
  final sx1 = (x - from.dx).sign, sy = dy.sign, sx2 = (to.dx - x).sign;
  path
    ..lineTo(x - sx1 * r, a.dy)
    ..quadraticBezierTo(x, a.dy, x, a.dy + sy * r)
    ..lineTo(x, b.dy - sy * r)
    ..quadraticBezierTo(x, b.dy, x + sx2 * r, b.dy)
    ..lineTo(b.dx, b.dy);
}

/// The [tip] at [at], pointing along [d] (a unit vector out of the line).
void _paintTip(
  Canvas canvas,
  TipStyle tip,
  Offset at,
  Offset d,
  double len,
  LineItem s,
) {
  final n = Offset(-d.dy, d.dx);
  final fill = Paint()..color = s.color;
  final pen = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = s.width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = s.color;
  switch (tip) {
    case TipStyle.none:
      return;
    case TipStyle.open:
      canvas.drawPath(
        Path()..addPolygon([
          at - d * len + n * (len * 0.5),
          at,
          at - d * len - n * (len * 0.5),
        ], false),
        pen,
      );
    case TipStyle.triangle:
      final base = at - d * len;
      canvas.drawPath(
        Path()..addPolygon([
          at,
          base + n * (len * 0.55),
          base - n * (len * 0.55),
        ], true),
        fill,
      );
    case TipStyle.dot:
      canvas.drawCircle(at, len * 0.32, fill);
    case TipStyle.diamond:
      canvas.drawPath(
        Path()..addPolygon([
          at,
          at - d * (len * 0.5) + n * (len * 0.36),
          at - d * len,
          at - d * (len * 0.5) - n * (len * 0.36),
        ], true),
        fill,
      );
    case TipStyle.bar:
      canvas.drawLine(at + n * (len * 0.5), at - n * (len * 0.5), pen);
  }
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
