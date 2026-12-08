import 'dart:math' as math;
import 'dart:ui' show Offset, Rect;

import 'geometry.dart';
import 'items.dart';
import 'lasso_cut.dart';

// The three erasers from the concept. Each returns the new item list, or the very
// same list when nothing changed, so a gesture can tell whether it did anything.

/// Part eraser: removes every whole item (stroke, shape, text, note, picture) the
/// eraser touches while it moves from [from] to [to].
List<BoardItem> eraseWhole(
  List<BoardItem> items,
  Offset from,
  Offset to,
  double radius,
) {
  List<BoardItem>? out;
  for (var i = 0; i < items.length; i++) {
    final s = items[i];
    if (s.touchedBy(from, to, radius)) {
      out ??= items.sublist(0, i);
    } else {
      out?.add(s);
    }
  }
  return out ?? items;
}

/// Lasso eraser: erases what lies inside the loop, exactly as the select
/// tool's lasso would choose it ([cutWithLoop]): lines and shapes crossing the
/// loop keep their outside part; text, notes and pictures go when at least
/// [share] of them is inside. The very same list when nothing is inside.
List<BoardItem> eraseInside(
  List<BoardItem> items,
  List<Offset> lasso, {
  double share = 0.6,
}) {
  final cut = cutWithLoop(items, lasso, share: share);
  if (cut.chosen.isEmpty) return items;
  final gone = Set<BoardItem>.identity()..addAll(cut.chosen);
  return [
    for (final item in cut.items)
      if (!gone.contains(item)) item,
  ];
}

/// Pixel eraser: rubs out what is drawn (pen and highlighter lines, shapes,
/// lines and arrows) where the eraser passes from [from] to [to]. Ink strokes are
/// cut into pieces; shapes and lines keep the rubbed track as a [Cut], so they
/// stay shapes. Something rubbed away completely goes. Text, notes and pictures
/// are left alone (the part eraser removes them).
List<BoardItem> eraseAlong(
  List<BoardItem> items,
  Offset from,
  Offset to,
  double radius,
) {
  List<BoardItem>? out;
  for (var i = 0; i < items.length; i++) {
    final s = items[i];
    final pieces = switch (s) {
      Stroke() => _cut(s, from, to, radius),
      ShapeItem() || LineItem() => _rub(s, from, to, radius),
      _ => null,
    };
    if (pieces == null) {
      out?.add(s);
    } else {
      (out ??= items.sublist(0, i)).addAll(pieces);
    }
  }
  return out ?? items;
}

/// [item] with the eraser's track added (empty when nothing is left), or null when
/// the eraser did not touch anything visible.
List<BoardItem>? _rub(BoardItem item, Offset from, Offset to, double radius) {
  if (!item.touchedBy(from, to, radius)) return null;
  final (cuts, width) = switch (item) {
    ShapeItem() => (item.cuts, item.width),
    LineItem() => (item.cuts, item.width),
    _ => throw ArgumentError('not a shape or line'),
  };
  // Cut through the whole width of the line, as for ink.
  final reach = radius + width / 2;
  final last = cuts.lastOrNull;
  final next =
      last != null &&
          last.kind == CutKind.track &&
          last.radius == reach &&
          last.points.last == from
      ? [...cuts.sublist(0, cuts.length - 1), last.extendedTo(to)]
      : [
          ...cuts,
          Cut.track(from == to ? [from] : [from, to], reach),
        ];
  final rubbed = switch (item) {
    ShapeItem() => item.withCuts(next),
    LineItem() => item.withCuts(next),
    _ => item,
  };
  final left = switch (rubbed) {
    ShapeItem() => rubbed.visibleSamples,
    LineItem() => rubbed.visibleSamples,
    _ => const <Offset>[],
  };
  return left.isEmpty ? const [] : [rubbed];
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
  final originals = <bool>[];
  final (points, pressures) = densify(
    s.points,
    s.pressures,
    math.min(1.0, radius / 2),
    originals: originals,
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
        final kept = keptOfRun(originals, start, i);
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
