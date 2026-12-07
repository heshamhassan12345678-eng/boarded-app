import 'dart:math' as math;
import 'dart:ui' show Offset;

/// Shortest distance from [p] to the segment [a]–[b].
double distanceToSegment(Offset p, Offset a, Offset b) {
  final abx = b.dx - a.dx, aby = b.dy - a.dy;
  final len2 = abx * abx + aby * aby;
  if (len2 == 0) return (p - a).distance;
  final t = (((p.dx - a.dx) * abx + (p.dy - a.dy) * aby) / len2).clamp(
    0.0,
    1.0,
  );
  return (p - Offset(a.dx + abx * t, a.dy + aby * t)).distance;
}

double _cross(Offset o, Offset a, Offset b) =>
    (a.dx - o.dx) * (b.dy - o.dy) - (a.dy - o.dy) * (b.dx - o.dx);

bool _properlyCross(Offset a1, Offset a2, Offset b1, Offset b2) {
  final d1 = _cross(b1, b2, a1), d2 = _cross(b1, b2, a2);
  final d3 = _cross(a1, a2, b1), d4 = _cross(a1, a2, b2);
  return ((d1 > 0 && d2 < 0) || (d1 < 0 && d2 > 0)) &&
      ((d3 > 0 && d4 < 0) || (d3 < 0 && d4 > 0));
}

/// Shortest distance between the segments [a1]–[a2] and [b1]–[b2]; 0 when they cross.
double segmentDistance(Offset a1, Offset a2, Offset b1, Offset b2) {
  if (_properlyCross(a1, a2, b1, b2)) return 0;
  return [
    distanceToSegment(a1, b1, b2),
    distanceToSegment(a2, b1, b2),
    distanceToSegment(b1, a1, a2),
    distanceToSegment(b2, a1, a2),
  ].reduce(math.min);
}

/// Even-odd test: is [p] inside the closed [polygon]?
bool pointInPolygon(Offset p, List<Offset> polygon) {
  var inside = false;
  for (var i = 0, j = polygon.length - 1; i < polygon.length; j = i++) {
    final a = polygon[i], b = polygon[j];
    if ((a.dy > p.dy) != (b.dy > p.dy) &&
        p.dx < (b.dx - a.dx) * (p.dy - a.dy) / (b.dy - a.dy) + a.dx) {
      inside = !inside;
    }
  }
  return inside;
}

/// Ramer–Douglas–Peucker: indices of the points to keep so the line stays within
/// [epsilon] of the original. Always keeps the first and last point.
List<int> simplifyIndices(List<Offset> points, double epsilon) {
  if (points.length < 3) return [for (var i = 0; i < points.length; i++) i];
  final keep = List<bool>.filled(points.length, false)
    ..[0] = true
    ..[points.length - 1] = true;
  final stack = <(int, int)>[(0, points.length - 1)];
  while (stack.isNotEmpty) {
    final (start, end) = stack.removeLast();
    var worst = -1.0, index = -1;
    for (var i = start + 1; i < end; i++) {
      final d = distanceToSegment(points[i], points[start], points[end]);
      if (d > worst) {
        worst = d;
        index = i;
      }
    }
    if (index != -1 && worst > epsilon) {
      keep[index] = true;
      stack
        ..add((start, index))
        ..add((index, end));
    }
  }
  return [
    for (var i = 0; i < points.length; i++)
      if (keep[i]) i,
  ];
}

/// [simplifyIndices] for a line drawn as a smooth curve through its points
/// (see `centreLinePieces`): the curve turns at a point over half of each side
/// next to it, so a corner whose neighbours were dropped is rounded over half
/// of each long side (a square drawn with a mouse became a blob). Where that
/// would move the curve more than [epsilon], the points drawn next to the
/// corner are kept too, so it turns where it did while drawing.
List<int> simplifyForCurve(List<Offset> points, double epsilon) {
  final kept = simplifyIndices(points, epsilon);
  if (kept.length < 3) return kept;
  final keep = <int>{...kept};
  for (var j = 1; j < kept.length - 1; j++) {
    final i = kept[j];
    final a = points[kept[j - 1]], p = points[i], b = points[kept[j + 1]];
    // Where the curve passes the corner: halfway along its piece.
    final q = (a + p * 6 + b) / 8;
    final off = math.min(
      distanceToSegment(q, a, p),
      distanceToSegment(q, p, b),
    );
    if (off > epsilon) {
      keep
        ..add(i - 1)
        ..add(i + 1);
    }
  }
  return keep.toList()..sort();
}

/// Points along the polyline no further than [spacing] apart, with values from
/// [values] (one per point) interpolated alongside. The original points are kept;
/// [originals], when given, gets one entry per point returned: true for the
/// original ones.
(List<Offset>, List<double>?) densify(
  List<Offset> points,
  List<double>? values,
  double spacing, {
  List<bool>? originals,
}) {
  if (points.length < 2) {
    originals?.addAll(List.filled(points.length, true));
    return (points, values);
  }
  final outPoints = <Offset>[points.first];
  final outValues = values == null ? null : <double>[values.first];
  originals?.add(true);
  for (var i = 1; i < points.length; i++) {
    final a = points[i - 1], b = points[i];
    final steps = math.max(1, ((b - a).distance / spacing).ceil());
    for (var s = 1; s <= steps; s++) {
      final t = s / steps;
      outPoints.add(Offset.lerp(a, b, t)!);
      outValues?.add(values![i - 1] + (values[i] - values[i - 1]) * t);
      originals?.add(s == steps);
    }
  }
  return (outPoints, outValues);
}

/// Which points of the run [start, end) of a densified line a cut piece keeps
/// (indices from [start]): its two new ends and the line's own points between
/// them, so the rest of the line looks as it did. The points densify added are
/// dropped.
List<int> keptOfRun(List<bool> originals, int start, int end) => [
  for (var k = start; k < end; k++)
    if (k == start || k == end - 1 || originals[k]) k - start,
];
