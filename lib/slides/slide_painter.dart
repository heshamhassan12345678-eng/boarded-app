import 'dart:math' as math;
import 'dart:ui';

import 'preset_geometry.dart';
import 'slide_images.dart';
import 'slide_model.dart';
import 'slide_text.dart';

/// Draws slide [index] of [deck] at [pxPerEmu] device pixels per EMU, on
/// white, its pictures from [images] (prepared for this size).
void paintSlide(
  Canvas canvas,
  Deck deck,
  int index,
  double pxPerEmu,
  SlideImages images, {
  FontChoice fonts = const FontChoice(),
}) {
  final slide = deck.slides[index];
  final whole = Offset.zero & deck.size;
  canvas
    ..save()
    ..scale(pxPerEmu)
    ..clipRect(whole)
    ..drawRect(whole, Paint()..color = const Color(0xFFFFFFFF));
  final p = _Painter(canvas, images, fonts);
  if (slide.background case final bg?) {
    p.fill(bg, Path()..addRect(whole), whole, PathFill.norm);
  }
  for (final e in slide.elements) {
    p.element(e, pxPerEmu);
  }
  canvas.restore();
}

class _Painter {
  _Painter(this.c, this.images, this.fonts);

  final Canvas c;
  final SlideImages images;
  final FontChoice fonts;

  /// Draws [e] in the current space, where one unit is [px] device pixels.
  void element(SlideElement e, double px) {
    final b = e.box;
    c
      ..save()
      ..translate(b.center.dx, b.center.dy);
    if (e.rotation != 0) c.rotate(e.rotation * math.pi / 180);
    if (e.flipH || e.flipV) c.scale(e.flipH ? -1 : 1, e.flipV ? -1 : 1);
    c.translate(-b.width / 2, -b.height / 2);
    final size = b.size;
    switch (e) {
      case ShapeElement():
        _shape(e, size, px);
      case PictureElement():
        _picture(e, size, px);
      case GroupElement(:final childBox, :final children):
        final sx = childBox.width == 0 ? 1.0 : size.width / childBox.width;
        final sy = childBox.height == 0 ? 1.0 : size.height / childBox.height;
        c
          ..scale(sx, sy)
          ..translate(-childBox.left, -childBox.top);
        final inner = px * math.sqrt((sx * sy).abs());
        for (final child in children) {
          element(child, inner);
        }
      case TableElement():
        _table(e, px);
      case MissingElement(:final label):
        _missing(label, size, px);
    }
    c.restore();
    if (e case ShapeElement(text: final text?)) {
      // Text turns with its shape but is never mirrored.
      c
        ..save()
        ..translate(b.center.dx, b.center.dy);
      final turn = e.rotation + (e.flipV ? 180 : 0);
      if (turn != 0) c.rotate(turn * math.pi / 180);
      c.translate(-b.width / 2, -b.height / 2);
      paintText(c, text, Offset.zero & size, px, fonts);
      c.restore();
    }
  }

  void _shape(ShapeElement e, Size size, double px) {
    final parts = geometryPaths(e.geometry, size);
    final rect = Offset.zero & size;
    if (e.fill is! NoFill) {
      for (final (path, filled, _, mode) in parts) {
        if (filled) fill(e.fill, path, rect, mode);
      }
    }
    final outline = e.outline;
    if (outline != null) {
      for (final (path, _, stroked, _) in parts) {
        if (stroked) stroke(outline, path, px);
      }
    }
  }

  /// A table in its box: cells filled, then their borders, then their text.
  void _table(TableElement t, double px) {
    final xs = [0.0], ys = [0.0];
    for (final w in t.columnsEmu) {
      xs.add(xs.last + w);
    }
    for (final h in t.rowsEmu) {
      ys.add(ys.last + h);
    }
    Rect rectOf(TableCell cell) {
      int clampTo(int i, List<double> edges) => i.clamp(0, edges.length - 1);
      return Rect.fromLTRB(
        xs[clampTo(cell.column, xs)],
        ys[clampTo(cell.row, ys)],
        xs[clampTo(cell.column + cell.columnSpan, xs)],
        ys[clampTo(cell.row + cell.rowSpan, ys)],
      );
    }

    for (final cell in t.cells) {
      final r = rectOf(cell);
      fill(cell.fill, Path()..addRect(r), r, PathFill.norm);
    }
    for (final cell in t.cells) {
      final r = rectOf(cell);
      for (final (side, from, to) in [
        (cell.left, r.topLeft, r.bottomLeft),
        (cell.right, r.topRight, r.bottomRight),
        (cell.top, r.topLeft, r.topRight),
        (cell.bottom, r.bottomLeft, r.bottomRight),
      ]) {
        if (side == null) continue;
        stroke(
          side,
          Path()
            ..moveTo(from.dx, from.dy)
            ..lineTo(to.dx, to.dy),
          px,
        );
      }
    }
    for (final cell in t.cells) {
      final text = cell.text;
      if (text == null) continue;
      paintText(
        c,
        TextBody(
          props: BodyProps(
            insetsEmu: cell.insetsEmu,
            anchor: cell.anchor,
            fontScale: text.props.fontScale,
          ),
          paragraphs: text.paragraphs,
        ),
        rectOf(cell),
        px,
        fonts,
      );
    }
  }

  void _picture(PictureElement e, Size size, double px) {
    final rect = Offset.zero & size;
    final image = images.of(e.image);
    if (image != null) {
      c
        ..save()
        ..clipPath(geometryPath(e.geometry, size));
      _image(image, e.crop, rect);
      c.restore();
    }
    if (e.outline case final outline?) {
      stroke(outline, geometryPath(e.geometry, size), px);
    }
  }

  void _image(Image image, Rect? crop, Rect into) {
    final w = image.width.toDouble(), h = image.height.toDouble();
    final cut = crop ?? const Rect.fromLTRB(0, 0, 1, 1);
    c.drawImageRect(
      image,
      Rect.fromLTRB(cut.left * w, cut.top * h, cut.right * w, cut.bottom * h),
      into,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  void _missing(String label, Size size, double px) {
    final rect = Offset.zero & size;
    c.drawRect(rect, Paint()..color = const Color(0xFFEDEDED));
    stroke(
      Outline(
        widthEmu: 1 / px,
        fill: const SolidFill(Color(0xFF9E9E9E)),
        dash: DashStyle.dash,
      ),
      Path()..addRect(rect),
      px,
    );
    paintLabel(c, label, rect, px);
  }

  /// Fills [path] (lying in [rect]) with [f], made lighter or darker as the
  /// path's [mode] asks.
  void fill(Fill f, Path path, Rect rect, PathFill mode) {
    switch (f) {
      case NoFill():
        return;
      case SolidFill(:final color):
        c.drawPath(path, Paint()..color = _shade(color, mode));
      case GradientFill(:final stops, :final angle, :final radial):
        final colours = [for (final (_, s) in stops) _shade(s, mode)];
        final at = [for (final (p, _) in stops) p.clamp(0.0, 1.0)];
        if (colours.length == 1) {
          c.drawPath(path, Paint()..color = colours.single);
          return;
        }
        final Shader shader;
        if (radial) {
          shader = Gradient.radial(
            rect.center,
            rect.size.longestSide / 2 * math.sqrt2,
            colours,
            at,
          );
        } else {
          final a = angle * math.pi / 180;
          final d = Offset(math.cos(a), math.sin(a));
          final half =
              ((rect.width * d.dx).abs() + (rect.height * d.dy).abs()) / 2;
          shader = Gradient.linear(
            rect.center - d * half,
            rect.center + d * half,
            colours,
            at,
          );
        }
        c.drawPath(path, Paint()..shader = shader);
      case PictureFill(:final image, :final crop):
        final decoded = images.of(image);
        if (decoded == null) return;
        c
          ..save()
          ..clipPath(path);
        _image(decoded, crop, rect);
        c.restore();
    }
  }

  /// Strokes [path] with [o]: width (at least a device pixel), dashes, ends.
  void stroke(Outline o, Path path, double px) {
    final colour = switch (o.fill) {
      SolidFill(:final color) => color,
      GradientFill(:final stops) => stops.first.$2,
      PictureFill() => const Color(0xFF808080),
      NoFill() => null,
    };
    if (colour == null) return;
    final width = math.max(o.widthEmu, 1 / px);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = colour
      ..strokeCap = switch (o.cap) {
        LineCap.round => StrokeCap.round,
        LineCap.square => StrokeCap.square,
        LineCap.flat => StrokeCap.butt,
      }
      ..strokeJoin = StrokeJoin.round;
    final pattern = _dashes[o.dash];
    c.drawPath(pattern == null ? path : _dashed(path, pattern, width), paint);
    if (o.head == LineEnd.none && o.tail == LineEnd.none) return;
    for (final metric in path.computeMetrics()) {
      if (metric.isClosed || metric.length == 0) continue;
      if (o.head != LineEnd.none) {
        final t = metric.getTangentForOffset(0)!;
        _end(o.head, o.headSize, t.position, -t.vector, width, colour);
      }
      if (o.tail != LineEnd.none) {
        final t = metric.getTangentForOffset(metric.length)!;
        _end(o.tail, o.tailSize, t.position, t.vector, width, colour);
      }
    }
  }

  /// An arrow head at [tip], pointing along [dir].
  void _end(
    LineEnd kind,
    (double, double) size,
    Offset tip,
    Offset dir,
    double width,
    Color colour,
  ) {
    final d = dir / math.max(dir.distance, 1e-9);
    final n = Offset(-d.dy, d.dx);
    final across = size.$1 * width / 2, along = size.$2 * width;
    final back = tip - d * along;
    final solid = Paint()..color = colour;
    switch (kind) {
      case LineEnd.triangle || LineEnd.stealth:
        final path = Path()
          ..moveTo(tip.dx, tip.dy)
          ..lineTo(back.dx + n.dx * across, back.dy + n.dy * across);
        if (kind == LineEnd.stealth) {
          final notch = tip - d * along * 0.6;
          path.lineTo(notch.dx, notch.dy);
        }
        path
          ..lineTo(back.dx - n.dx * across, back.dy - n.dy * across)
          ..close();
        c.drawPath(path, solid);
      case LineEnd.arrow:
        c.drawPath(
          Path()
            ..moveTo(back.dx + n.dx * across, back.dy + n.dy * across)
            ..lineTo(tip.dx, tip.dy)
            ..lineTo(back.dx - n.dx * across, back.dy - n.dy * across),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = width
            ..color = colour
            ..strokeJoin = StrokeJoin.miter,
        );
      case LineEnd.oval:
        c.drawOval(
          Rect.fromCenter(center: tip, width: along, height: across * 2),
          solid,
        );
      case LineEnd.diamond:
        final mid = tip - d * along / 2;
        c.drawPath(
          Path()
            ..moveTo(tip.dx, tip.dy)
            ..lineTo(mid.dx + n.dx * across, mid.dy + n.dy * across)
            ..lineTo(back.dx, back.dy)
            ..lineTo(mid.dx - n.dx * across, mid.dy - n.dy * across)
            ..close(),
          solid,
        );
      case LineEnd.none:
    }
  }
}

/// DrawingML's dashes, in line widths: on, off, on, off...
const _dashes = <DashStyle, List<double>>{
  DashStyle.dot: [1, 3],
  DashStyle.dash: [4, 3],
  DashStyle.lgDash: [8, 3],
  DashStyle.dashDot: [4, 3, 1, 3],
  DashStyle.lgDashDot: [8, 3, 1, 3],
  DashStyle.lgDashDotDot: [8, 3, 1, 3, 1, 3],
  DashStyle.sysDash: [3, 1],
  DashStyle.sysDot: [1, 1],
  DashStyle.sysDashDot: [3, 1, 1, 1],
  DashStyle.sysDashDotDot: [3, 1, 1, 1, 1, 1],
};

Path _dashed(Path path, List<double> pattern, double width) {
  final out = Path();
  for (final metric in path.computeMetrics()) {
    var at = 0.0, i = 0;
    while (at < metric.length) {
      final len = pattern[i % pattern.length] * width;
      if (i.isEven) out.addPath(metric.extractPath(at, at + len), Offset.zero);
      at += len;
      i++;
    }
  }
  return out;
}

Color _shade(Color c, PathFill mode) => switch (mode) {
  PathFill.darken => _scale(c, 0.6),
  PathFill.darkenLess => _scale(c, 0.8),
  PathFill.lighten => _lift(c, 0.4),
  PathFill.lightenLess => _lift(c, 0.2),
  _ => c,
};

Color _scale(Color c, double k) =>
    Color.from(alpha: c.a, red: c.r * k, green: c.g * k, blue: c.b * k);

Color _lift(Color c, double k) => Color.from(
  alpha: c.a,
  red: c.r + (1 - c.r) * k,
  green: c.g + (1 - c.g) * k,
  blue: c.b + (1 - c.b) * k,
);
