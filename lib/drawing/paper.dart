import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import '../board/page_background.dart';

/// Paints [bg] over [visible] (page units) on a canvas already moved and
/// zoomed to the page; [scale] is screen pixels per page unit and [dpr] device
/// pixels per screen pixel. The paper is fixed to the page, so it moves and
/// zooms with the ink, but lines stay one screen pixel thin at any zoom.
///
/// Only lines that cross [visible] are drawn, each family in one call. Lines
/// closer than [skipBelow] screen pixels are not drawn (zoomed far out they
/// would be a grey blur and cost time); up to twice that they fade in.
void paintPaper(
  Canvas canvas,
  Rect visible,
  double scale,
  PageBackground bg, {
  double dpr = 1,
}) {
  canvas.drawRect(visible, Paint()..color = bg.colour);
  if (bg.style == PaperStyle.plain || visible.isEmpty || scale <= 0) return;
  final paper = _Paper(canvas, visible, scale, dpr, bg.lineColourShown);
  final s = bg.size;
  switch (bg.style) {
    case PaperStyle.plain:
      break;
    case PaperStyle.lines:
      paper.lines(across: true, period: s);
    case PaperStyle.squares:
      paper
        ..lines(across: true, period: s)
        ..lines(across: false, period: s);
    case PaperStyle.dots:
      paper.dots(s);
    case PaperStyle.graph:
      // Small squares a fifth of the size, lighter; every fifth line strong.
      final small = s / 5;
      bool strong(int k) => k % 5 == 0;
      for (final across in const [true, false]) {
        paper
          ..lines(across: across, period: small, shade: 0.45, skip: strong)
          ..lines(across: across, period: s);
      }
    case PaperStyle.handwriting:
      // School ruling: four lines [s] apart (top, middle, base, bottom), then a
      // gap of two lines. The base line is thicker; the outer two are lighter.
      final period = s * 5;
      paper
        ..lines(across: true, period: period, spacing: s, shade: 0.55)
        ..lines(across: true, period: period, offset: s, spacing: s)
        ..lines(
          across: true,
          period: period,
          offset: 2 * s,
          spacing: s,
          width: 1.6,
        )
        ..lines(
          across: true,
          period: period,
          offset: 3 * s,
          spacing: s,
          shade: 0.55,
        );
    case PaperStyle.isometric:
      // Equilateral triangles of side [s]: upright lines and lines at ±30°.
      final apart = s * math.sqrt(3) / 2;
      final slope = 1 / math.sqrt(3);
      paper
        ..lines(across: false, period: apart)
        ..slanted(slope, s, apart)
        ..slanted(-slope, s, apart);
  }
}

/// Lines closer than this many screen pixels are skipped.
const double skipBelow = 4;

/// How strongly lines [apart] screen pixels apart are drawn: 0 below
/// [skipBelow], rising to 1 at twice that.
double paperFade(double apart) =>
    ((apart - skipBelow) / skipBelow).clamp(0.0, 1.0);

class _Paper {
  _Paper(this.canvas, this.visible, this.scale, this.dpr, this.colour);

  final Canvas canvas;
  final Rect visible;
  final double scale, dpr;
  final Color colour;

  Paint? _paint(double apart, double shade, double width) {
    final fade = paperFade(apart * scale);
    if (fade == 0) return null;
    return Paint()
      ..color = colour.withValues(alpha: colour.a * shade * fade)
      ..strokeWidth = width / scale
      ..strokeCap = StrokeCap.butt;
  }

  /// Straight lines across (or up and down) at `offset + k * period`, [spacing]
  /// apart from their nearest neighbours (for the fade), [width] screen pixels
  /// thick. Each lands on whole device pixels, so it is crisp, not a blur.
  void lines({
    required bool across,
    required double period,
    double offset = 0,
    double? spacing,
    double shade = 1,
    double width = 1,
    bool Function(int k)? skip,
  }) {
    final devicePixels = math.max(1, (width * dpr).round());
    final paint = _paint(spacing ?? period, shade, devicePixels / dpr);
    if (paint == null) return;
    // Snapped to whole pixels, so smoothing the edges changes nothing (and
    // costs time).
    paint.isAntiAlias = false;
    final low = across ? visible.top : visible.left;
    final high = across ? visible.bottom : visible.right;
    final first = ((low - offset) / period).ceil();
    final last = ((high - offset) / period).floor();
    if (last < first) return;
    final points = Float32List((last - first + 1) * 4);
    final toDevice = scale * dpr;
    var n = 0;
    for (var k = first; k <= last; k++) {
      if (skip != null && skip(k)) continue;
      // Odd widths centre on a pixel, even widths on the line between two.
      final at = (offset + k * period - low) * toDevice;
      final snapped = devicePixels.isOdd
          ? at.floorToDouble() + 0.5
          : at.roundToDouble();
      final v = low + snapped / toDevice;
      if (across) {
        points
          ..[n++] = visible.left
          ..[n++] = v
          ..[n++] = visible.right
          ..[n++] = v;
      } else {
        points
          ..[n++] = v
          ..[n++] = visible.top
          ..[n++] = v
          ..[n++] = visible.bottom;
      }
    }
    if (n == 0) return;
    canvas.drawRawPoints(
      PointMode.lines,
      Float32List.sublistView(points, 0, n),
      paint,
    );
  }

  /// Lines `y = slope * x + k * period`, [apart] from each other.
  void slanted(double slope, double period, double apart) {
    final paint = _paint(apart, 1, 1);
    if (paint == null) return;
    final v = visible;
    final ends = [
      v.top - slope * v.left,
      v.top - slope * v.right,
      v.bottom - slope * v.left,
      v.bottom - slope * v.right,
    ];
    final first = (ends.reduce(math.min) / period).ceil();
    final last = (ends.reduce(math.max) / period).floor();
    if (last < first) return;
    final points = Float32List((last - first + 1) * 4);
    var n = 0;
    for (var k = first; k <= last; k++) {
      final c = k * period;
      points
        ..[n++] = v.left
        ..[n++] = slope * v.left + c
        ..[n++] = v.right
        ..[n++] = slope * v.right + c;
    }
    canvas.drawRawPoints(PointMode.lines, points, paint);
  }

  /// Round dots 4 screen pixels across where squares [period] apart would cross.
  void dots(double period) {
    final paint = _paint(period, 1, 4);
    if (paint == null) return;
    paint.strokeCap = StrokeCap.round;
    final v = visible;
    final x0 = (v.left / period).ceil(), x1 = (v.right / period).floor();
    final y0 = (v.top / period).ceil(), y1 = (v.bottom / period).floor();
    if (x1 < x0 || y1 < y0) return;
    final points = Float32List((x1 - x0 + 1) * (y1 - y0 + 1) * 2);
    var n = 0;
    for (var j = y0; j <= y1; j++) {
      for (var i = x0; i <= x1; i++) {
        points
          ..[n++] = i * period
          ..[n++] = j * period;
      }
    }
    canvas.drawRawPoints(PointMode.points, points, paint);
  }
}
