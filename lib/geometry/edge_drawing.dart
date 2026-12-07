import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'geometry_tool.dart';

const double _degree = math.pi / 180;

/// [radians] clicked into the nearest multiple of 30° or 45° when within 2° of
/// it, like a real tool settling against a guide; otherwise unchanged.
double snapAngle(double radians) {
  final degrees = radians / _degree;
  var best = degrees;
  var gap = 2.0 + 1e-9;
  for (final step in const [30.0, 45.0]) {
    final nearest = (degrees / step).roundToDouble() * step;
    final d = (nearest - degrees).abs();
    if (d <= gap) {
      gap = d;
      best = nearest;
    }
  }
  return best * _degree;
}

double _dot(Offset a, Offset b) => a.dx * b.dx + a.dy * b.dy;

/// The straight line drawn along [e] of tool [t] by a pen that went down at
/// [startPage] and is now at [nowPage] (page coordinates): both projected
/// onto the edge, kept within its ends, and moved outwards by half [inkWidth]
/// so the ink lies against the edge. Null when it is shorter than [minLength]
/// (page units).
(Offset, Offset)? lineAlong(
  StraightEdge e,
  GeometryTool t,
  double unitsPerCm,
  Offset startPage,
  Offset nowPage,
  double inkWidth, {
  double minLength = 1,
}) {
  final a = toPage(t, e.a, unitsPerCm), b = toPage(t, e.b, unitsPerCm);
  final length = (b - a).distance;
  final along = (b - a) / length;
  double at(Offset p) => _dot(p - a, along).clamp(0.0, length);
  final s0 = at(startPage), s1 = at(nowPage);
  if ((s1 - s0).abs() < minLength) return null;
  final shift = turnToPage(t, e.outward) * (inkWidth / 2);
  return (a + along * s0 + shift, a + along * s1 + shift);
}

/// Points on the circle around [centre] with [radius], from angle [from] to
/// [to] (radians, either way round), a point every degree or closer, both ends
/// included.
List<Offset> arcAlong(Offset centre, double radius, double from, double to) {
  final steps = math.max(1, ((to - from).abs() / _degree - 1e-9).ceil());
  return [
    for (var i = 0; i <= steps; i++)
      () {
        final a = from + (to - from) * i / steps;
        return centre + Offset(math.cos(a), math.sin(a)) * radius;
      }(),
  ];
}

/// How far [page] is from edge [e] of tool [t], in page units: positive
/// outside the tool, negative inside.
double edgeDistance(
  ToolEdge e,
  GeometryTool t,
  double unitsPerCm,
  Offset page,
) => switch (e) {
  StraightEdge() => _dot(
    page - toPage(t, e.a, unitsPerCm),
    turnToPage(t, e.outward),
  ),
  ArcEdge() =>
    (page - toPage(t, e.centre, unitsPerCm)).distance - e.radius * unitsPerCm,
};
