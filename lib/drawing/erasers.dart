import 'dart:math' as math;
import 'dart:ui' show Offset, Rect;

import 'geometry.dart';
import 'stroke.dart';

// The three erasers from the concept. Each returns the new item list, or the very
// same list when nothing changed, so a gesture can tell whether it did anything.

/// Part eraser: removes every whole stroke (or shape) the eraser touches while it
/// moves from [from] to [to].
List<Stroke> eraseWhole(
  List<Stroke> items,
  Offset from,
  Offset to,
  double radius,
) {
  List<Stroke>? out;
  for (var i = 0; i < items.length; i++) {
    final s = items[i];
    if (_touches(s, from, to, radius)) {
      out ??= items.sublist(0, i);
    } else {
      out?.add(s);
    }
  }
  return out ?? items;
}

bool _touches(Stroke s, Offset from, Offset to, double radius) {
  final reach = radius + s.width / 2;
  if (!Rect.fromPoints(from, to).inflate(radius).overlaps(s.bounds)) {
    return false;
  }
  final p = s.points;
  if (p.length == 1) return distanceToSegment(p.first, from, to) <= reach;
  for (var i = 1; i < p.length; i++) {
    if (segmentDistance(p[i - 1], p[i], from, to) <= reach) return true;
  }
  return false;
}

/// Lasso eraser: removes strokes with at least [share] of their length inside the loop.
List<Stroke> eraseInside(
  List<Stroke> items,
  List<Offset> lasso, {
  double share = 0.6,
}) {
  if (lasso.length < 3) return items;
  var box = Rect.fromPoints(lasso.first, lasso.first);
  for (final p in lasso) {
    box = box.expandToInclude(Rect.fromPoints(p, p));
  }
  List<Stroke>? out;
  for (var i = 0; i < items.length; i++) {
    final s = items[i];
    if (box.overlaps(s.bounds) && _shareInside(s, lasso) >= share) {
      out ??= items.sublist(0, i);
    } else {
      out?.add(s);
    }
  }
  return out ?? items;
}

double _shareInside(Stroke s, List<Offset> lasso) {
  // Sample along the length so a long straight line counts by length, not by its two ends.
  final (samples, _) = densify(s.points, null, math.max(1.0, s.width / 2));
  final inside = samples.where((p) => pointInPolygon(p, lasso)).length;
  return inside / samples.length;
}

/// Pixel eraser: cuts strokes where the eraser rubs as it moves from [from] to [to].
/// What is left of a stroke stays as one or more strokes with the same look.
List<Stroke> eraseAlong(
  List<Stroke> items,
  Offset from,
  Offset to,
  double radius,
) {
  List<Stroke>? out;
  for (var i = 0; i < items.length; i++) {
    final s = items[i];
    final pieces = _cut(s, from, to, radius);
    if (pieces == null) {
      out?.add(s);
    } else {
      (out ??= items.sublist(0, i)).addAll(pieces);
    }
  }
  return out ?? items;
}

/// The pieces left of [s], or null when the eraser did not reach it.
List<Stroke>? _cut(Stroke s, Offset from, Offset to, double radius) {
  final reach = radius + s.width / 2;
  if (!Rect.fromPoints(from, to).inflate(radius).overlaps(s.bounds)) {
    return null;
  }
  if (s.points.length == 1) {
    return distanceToSegment(s.points.first, from, to) <= reach
        ? const []
        : null;
  }
  final (points, pressures) = densify(
    s.points,
    s.pressures,
    math.min(1.0, radius / 2),
  );
  final erased = [
    for (final p in points) distanceToSegment(p, from, to) <= reach,
  ];
  if (!erased.contains(true)) return null;

  final pieces = <Stroke>[];
  var start = -1;
  for (var i = 0; i <= points.length; i++) {
    final keep = i < points.length && !erased[i];
    if (keep && start < 0) start = i;
    if (!keep && start >= 0) {
      if (i - start >= 2) {
        final runPoints = points.sublist(start, i);
        final runPressures = pressures?.sublist(start, i);
        // Drop the extra points densify added along straight parts.
        final kept = simplifyIndices(runPoints, 0.2);
        pieces.add(
          s.withPoints(
            [for (final k in kept) runPoints[k]],
            runPressures == null
                ? null
                : [for (final k in kept) runPressures[k]],
          ),
        );
      }
      start = -1;
    }
  }
  return pieces;
}
