import 'dart:math' as math;
import 'dart:ui' show Offset, Rect;

import 'geometry.dart';
import 'items.dart';

/// The select tool's lasso: what lies inside [loop] is chosen.
///
/// Pen and highlighter lines, shapes, lines and arrows that cross the loop are cut
/// at it, so only their inside part is chosen (ink is split into strokes; shapes and
/// lines become two items with a [Cut] each). Text, notes and pictures are never
/// cut: they are chosen whole when at least [share] of them is inside.
/// [items] comes back as the very same list when nothing had to be cut.
({List<BoardItem> items, List<BoardItem> chosen}) cutWithLoop(
  List<BoardItem> items,
  List<Offset> loop, {
  double share = 0.6,
}) {
  if (loop.length < 3) return (items: items, chosen: const []);
  var box = Rect.fromPoints(loop.first, loop.first);
  for (final p in loop) {
    box = box.expandToInclude(Rect.fromPoints(p, p));
  }
  List<BoardItem>? out;
  final chosen = <BoardItem>[];
  for (var i = 0; i < items.length; i++) {
    final item = items[i];
    List<BoardItem>? replaced;
    if (box.overlaps(item.bounds)) {
      switch (item) {
        case Stroke():
          final split = _split(item, loop);
          if (split == null) {
            // all outside
          } else if (split.all.isEmpty) {
            chosen.add(item); // all inside
          } else {
            replaced = split.all;
            chosen.addAll(split.inside);
          }
        case ShapeItem() || LineItem():
          final samples = switch (item) {
            ShapeItem() => item.visibleSamples,
            LineItem() => item.visibleSamples,
            _ => const <Offset>[],
          };
          final inside = samples.where((p) => pointInPolygon(p, loop)).length;
          if (inside == 0) {
            // all outside
          } else if (inside == samples.length) {
            chosen.add(item);
          } else {
            final (inPart, outPart) = switch (item) {
              ShapeItem() => (
                item.withCut(Cut.outside(loop)),
                item.withCut(Cut.inside(loop)),
              ),
              LineItem() => (
                item.withCut(Cut.outside(loop)),
                item.withCut(Cut.inside(loop)),
              ),
              _ => (item, item),
            };
            replaced = [outPart, inPart];
            chosen.add(inPart);
          }
        default:
          if (item.shareInside(loop) >= share) chosen.add(item);
      }
    }
    if (replaced != null) {
      (out ??= items.sublist(0, i)).addAll(replaced);
    } else {
      out?.add(item);
    }
  }
  return (items: out ?? items, chosen: chosen);
}

/// [s] cut at the loop: every piece in order, and the ones inside. Null when it is
/// all outside; no pieces when it is all inside.
({List<Stroke> all, List<Stroke> inside})? _split(Stroke s, List<Offset> loop) {
  if (s.points.length == 1) {
    return pointInPolygon(s.points.first, loop)
        ? (all: const [], inside: const [])
        : null;
  }
  final (points, pressures) = densify(
    s.points,
    s.pressures,
    math.max(0.5, math.min(1.0, s.width / 4)),
  );
  final inside = [for (final p in points) pointInPolygon(p, loop)];
  if (!inside.contains(true)) return null;
  if (!inside.contains(false)) return (all: const [], inside: const []);

  final all = <Stroke>[], chosen = <Stroke>[];
  var start = 0;
  for (var i = 1; i <= points.length; i++) {
    if (i < points.length && inside[i] == inside[start]) continue;
    if (i - start >= 2) {
      final run = points.sublist(start, i);
      final runPressures = pressures?.sublist(start, i);
      // Drop the extra points densify added along straight parts.
      final kept = simplifyIndices(run, 0.2);
      final piece = s.withPoints([
        for (final k in kept) run[k],
      ], runPressures == null ? null : [for (final k in kept) runPressures[k]]);
      all.add(piece);
      if (inside[start]) chosen.add(piece);
    }
    start = i;
  }
  return (all: all, inside: chosen);
}
