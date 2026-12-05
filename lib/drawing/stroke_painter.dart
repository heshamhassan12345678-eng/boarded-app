import 'dart:math' as math;
import 'dart:ui';

import '../tools/palette.dart';
import 'stroke.dart';

// How strokes look. Each stroke's Path is built once and cached (strokes are
// immutable), so redrawing a page only replays paths.

final Expando<Path> _paths = Expando<Path>('stroke paths');

/// Paints [s] in page coordinates.
void paintStroke(Canvas canvas, Stroke s) {
  final paint = Paint()
    ..isAntiAlias = true
    ..color = s.kind == StrokeKind.highlighter
        ? s.color.withValues(alpha: highlighterOpacity)
        : s.color;
  if (s.points.length == 1) {
    final w = _widthAt(s, 0);
    canvas.drawCircle(s.points.first, w / 2, paint);
    return;
  }
  final path = _paths[s] ??= _hasPressure(s)
      ? _outline(s)
      : _centreLine(s.points);
  if (_hasPressure(s)) {
    canvas.drawPath(path, paint..style = PaintingStyle.fill);
  } else {
    canvas.drawPath(
      path,
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = s.width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }
}

bool _hasPressure(Stroke s) => s.pressures != null && s.kind == StrokeKind.pen;

/// Pen width at point [i]: from 35% (feather touch) to 125% (pressing hard) of the
/// chosen width; 80% at the usual middle pressure.
double _widthAt(Stroke s, int i) =>
    _hasPressure(s) ? s.width * (0.35 + 0.9 * s.pressures![i]) : s.width;

/// A smooth line through the points: quadratic curves through the mid-points.
Path _centreLine(List<Offset> p) {
  final path = Path()..moveTo(p.first.dx, p.first.dy);
  if (p.length == 2) return path..lineTo(p.last.dx, p.last.dy);
  for (var i = 1; i < p.length - 1; i++) {
    final mid = Offset.lerp(p[i], p[i + 1], 0.5)!;
    path.quadraticBezierTo(p[i].dx, p[i].dy, mid.dx, mid.dy);
  }
  return path..lineTo(p.last.dx, p.last.dy);
}

/// The outline of a stylus stroke whose width follows the pressure, as one filled shape.
Path _outline(Stroke s) {
  // Points along the same smooth curve as _centreLine, with smoothed pressure.
  final raw = s.points;
  final pts = <Offset>[], ws = <double>[];
  void add(Offset p, double w) {
    if (pts.isNotEmpty && (p - pts.last).distance < 0.3) return;
    pts.add(p);
    ws.add(w);
  }

  double smooth(int i) {
    final a = _widthAt(s, math.max(i - 1, 0)), b = _widthAt(s, i);
    final c = _widthAt(s, math.min(i + 1, raw.length - 1));
    return (a + 2 * b + c) / 4;
  }

  add(raw.first, smooth(0));
  var from = raw.first;
  for (var i = 1; i < raw.length; i++) {
    final isLast = i == raw.length - 1;
    final to = isLast ? raw[i] : Offset.lerp(raw[i], raw[i + 1], 0.5)!;
    final control = isLast ? Offset.lerp(from, to, 0.5)! : raw[i];
    final w0 = smooth(i - 1), w1 = smooth(i);
    const steps = 6;
    for (var k = 1; k <= steps; k++) {
      final t = k / steps, u = 1 - t;
      add(
        from * (u * u) + control * (2 * u * t) + to * (t * t),
        w0 + (w1 - w0) * t,
      );
    }
    from = to;
  }
  if (pts.length < 2) {
    return Path()
      ..addOval(Rect.fromCircle(center: pts.first, radius: ws.first / 2));
  }

  final left = <Offset>[], right = <Offset>[];
  for (var i = 0; i < pts.length; i++) {
    final a = pts[math.max(i - 1, 0)], b = pts[math.min(i + 1, pts.length - 1)];
    var t = b - a;
    t = t.distance == 0 ? const Offset(1, 0) : t / t.distance;
    final n = Offset(-t.dy, t.dx) * (ws[i] / 2);
    left.add(pts[i] + n);
    right.add(pts[i] - n);
  }
  final path = Path()..moveTo(left.first.dx, left.first.dy);
  for (final p in left.skip(1)) {
    path.lineTo(p.dx, p.dy);
  }
  // Round end cap, then back along the other side, then the round start cap.
  path.arcToPoint(
    right.last,
    radius: Radius.circular(ws.last / 2),
    clockwise: false,
  );
  for (final p in right.reversed.skip(1)) {
    path.lineTo(p.dx, p.dy);
  }
  path
    ..arcToPoint(
      left.first,
      radius: Radius.circular(ws.first / 2),
      clockwise: false,
    )
    ..close();
  return path;
}
