import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'items.dart';

final Expando<Path> _paths = Expando('shape paths');
final Expando<List<Path?>> _inners = Expando('inner shape lines');

/// The outline of [s] as drawn, made once per shape.
Path pathOfShape(ShapeItem s) => _paths[s] ??= shapePath(
  s.kind,
  s.rect,
  flipX: s.b.dx < s.a.dx,
  flipY: s.b.dy < s.a.dy,
);

/// The lines drawn inside [s] (null when it has none), made once per shape.
Path? innerOfShape(ShapeItem s) => (_inners[s] ??= [
  shapeInner(s.kind, s.rect, flipX: s.b.dx < s.a.dx, flipY: s.b.dy < s.a.dy),
]).first;

/// Maps the unit square onto [r], mirrored when asked.
Float64List _unitTo(Rect r, bool flipX, bool flipY) {
  final sx = flipX ? -r.width : r.width, sy = flipY ? -r.height : r.height;
  final tx = r.left + (flipX ? r.width : 0),
      ty = r.top + (flipY ? r.height : 0);
  return Float64List.fromList([
    sx, 0, 0, 0, //
    0, sy, 0, 0,
    0, 0, 1, 0,
    tx, ty, 0, 1,
  ]);
}

/// The lines inside a [kind] filling [r] (a database's rim, a table's grid...),
/// stroked like the outline but never filled; null for shapes without any.
Path? shapeInner(
  ShapeKind kind,
  Rect r, {
  bool flipX = false,
  bool flipY = false,
}) {
  final unit = _UnitShapes(r.width, r.height).inner(kind);
  return unit?.transform(_unitTo(r, flipX, flipY));
}

/// The outline of a [kind] filling [r]. Shapes that are not symmetric (block arrow,
/// right triangle, speech bubble...) are mirrored to follow the drag direction.
Path shapePath(
  ShapeKind kind,
  Rect r, {
  bool flipX = false,
  bool flipY = false,
}) {
  final l = r.left, t = r.top, w = r.width, h = r.height;
  Offset p(double x, double y) =>
      Offset(l + w * (flipX ? 1 - x : x), t + h * (flipY ? 1 - y : y));
  Path poly(List<Offset> pts) => Path()..addPolygon(pts, true);
  List<Offset> regular(int n, double start) => [
    for (var i = 0; i < n; i++)
      p(
        0.5 + 0.5 * math.cos(start + 2 * math.pi * i / n),
        0.5 + 0.5 * math.sin(start + 2 * math.pi * i / n),
      ),
  ];
  final unit = _UnitShapes(w, h).outline(kind);
  if (unit != null) return unit.transform(_unitTo(r, flipX, flipY));
  switch (kind) {
    case ShapeKind.rectangle:
      return Path()..addRect(r);
    case ShapeKind.roundedRectangle:
      return Path()..addRRect(
        RRect.fromRectAndRadius(r, Radius.circular(math.min(w, h) * 0.18)),
      );
    case ShapeKind.ellipse:
      return Path()..addOval(r);
    case ShapeKind.diamond:
      return poly([p(0.5, 0), p(1, 0.5), p(0.5, 1), p(0, 0.5)]);
    case ShapeKind.parallelogram:
      return poly([p(0.22, 0), p(1, 0), p(0.78, 1), p(0, 1)]);
    case ShapeKind.triangle:
      return poly([p(0.5, 0), p(1, 1), p(0, 1)]);
    case ShapeKind.rightTriangle:
      return poly([p(0, 0), p(1, 1), p(0, 1)]);
    case ShapeKind.trapezoid:
      return poly([p(0.22, 0), p(0.78, 0), p(1, 1), p(0, 1)]);
    case ShapeKind.pentagon:
      return poly(regular(5, -math.pi / 2));
    case ShapeKind.hexagon:
      return poly(regular(6, 0));
    case ShapeKind.octagon:
      return poly(regular(8, math.pi / 8));
    case ShapeKind.star:
      return poly([
        for (var i = 0; i < 10; i++)
          p(
            0.5 +
                (i.isEven ? 0.5 : 0.21) *
                    math.cos(-math.pi / 2 + math.pi * i / 5),
            0.53 +
                (i.isEven ? 0.5 : 0.21) *
                    math.sin(-math.pi / 2 + math.pi * i / 5),
          ),
      ]);
    case ShapeKind.cross:
      const a = 1 / 3, b = 2 / 3;
      return poly([
        p(a, 0), p(b, 0), p(b, a), p(1, a), p(1, b), p(b, b), //
        p(b, 1), p(a, 1), p(a, b), p(0, b), p(0, a), p(a, a),
      ]);
    case ShapeKind.blockArrow:
      return poly([
        p(0, 0.3),
        p(0.6, 0.3),
        p(0.6, 0),
        p(1, 0.5),
        p(0.6, 1),
        p(0.6, 0.7),
        p(0, 0.7),
      ]);
    case ShapeKind.heart:
      final top = p(0.5, 0.28), bottom = p(0.5, 0.98);
      return Path()
        ..moveTo(top.dx, top.dy)
        ..cubicTo(
          p(0.5, 0.06).dx,
          p(0.5, 0.06).dy,
          p(0.12, -0.02).dx,
          p(0.12, -0.02).dy,
          p(0.04, 0.24).dx,
          p(0.04, 0.24).dy,
        )
        ..cubicTo(
          p(-0.03, 0.47).dx,
          p(-0.03, 0.47).dy,
          p(0.22, 0.72).dx,
          p(0.22, 0.72).dy,
          bottom.dx,
          bottom.dy,
        )
        ..cubicTo(
          p(0.78, 0.72).dx,
          p(0.78, 0.72).dy,
          p(1.03, 0.47).dx,
          p(1.03, 0.47).dy,
          p(0.96, 0.24).dx,
          p(0.96, 0.24).dy,
        )
        ..cubicTo(
          p(0.88, -0.02).dx,
          p(0.88, -0.02).dy,
          p(0.5, 0.06).dx,
          p(0.5, 0.06).dy,
          top.dx,
          top.dy,
        )
        ..close();
    case ShapeKind.cloud:
      var cloud = Path()
        ..addOval(
          Rect.fromLTRB(l + w * 0.12, t + h * 0.3, l + w * 0.88, t + h * 0.9),
        );
      for (final (x, y, rx, ry) in const [
        (0.24, 0.62, 0.22, 0.27),
        (0.42, 0.38, 0.22, 0.3),
        (0.64, 0.36, 0.2, 0.27),
        (0.8, 0.6, 0.2, 0.26),
        (0.55, 0.72, 0.24, 0.26),
      ]) {
        final c = p(x, y);
        cloud = Path.combine(
          PathOperation.union,
          cloud,
          Path()..addOval(
            Rect.fromCenter(center: c, width: w * rx * 2, height: h * ry * 2),
          ),
        );
      }
      return cloud;
    case ShapeKind.speechBubble:
      final body = Path()
        ..addRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(l, t, l + w, t + h * 0.78),
            Radius.circular(math.min(w, h) * 0.16),
          ),
        );
      final tail = poly([p(0.2, 0.7), p(0.42, 0.7), p(0.14, 1)]);
      if (flipY) {
        body.reset();
        body.addRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(l, t + h * 0.22, l + w, t + h),
            Radius.circular(math.min(w, h) * 0.16),
          ),
        );
      }
      return Path.combine(PathOperation.union, body, tail);
    default:
      throw StateError('no outline for $kind');
  }
}

/// The newer shapes, drawn in the unit square (0..1 both ways) and then stretched
/// onto the shape's box. Sizes that must stay round when stretched (corner radii,
/// dots) are given in real units and converted with [_rx] and [_ry].
class _UnitShapes {
  _UnitShapes(this.w, this.h);

  final double w, h;

  double get _short => math.max(1e-6, math.min(w, h));
  double _rx(double units) => units / math.max(1e-6, w);
  double _ry(double units) => units / math.max(1e-6, h);
  Radius get _corner =>
      Radius.elliptical(_rx(_short * 0.12), _ry(_short * 0.12));

  static Path _poly(List<(double, double)> pts, {bool close = true}) =>
      Path()..addPolygon([for (final (x, y) in pts) Offset(x, y)], close);

  static Path _lines(List<List<(double, double)>> lines) {
    final p = Path();
    for (final l in lines) {
      p.addPath(_poly(l, close: false), Offset.zero);
    }
    return p;
  }

  Path _rounded(Rect r) =>
      Path()..addRRect(RRect.fromRectAndRadius(r, _corner));

  Path _union(List<Path> parts) =>
      parts.reduce((a, b) => Path.combine(PathOperation.union, a, b));

  /// A circle of [radius] units around a unit-square point.
  Path _dot(double x, double y, double radius) => Path()
    ..addOval(
      Rect.fromCenter(
        center: Offset(x, y),
        width: 2 * _rx(radius),
        height: 2 * _ry(radius),
      ),
    );

  /// A page with a wavy bottom edge, filling [r].
  static Path _document(Rect r) {
    Offset p(double x, double y) =>
        Offset(r.left + r.width * x, r.top + r.height * y);
    final c1 = p(0.72, 0.66), c2 = p(0.48, 1.06), e = p(0, 0.88);
    return Path()
      ..moveTo(p(0, 0).dx, p(0, 0).dy)
      ..lineTo(p(1, 0).dx, p(1, 0).dy)
      ..lineTo(p(1, 0.84).dx, p(1, 0.84).dy)
      ..cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, e.dx, e.dy)
      ..close();
  }

  /// The tab in a frame's top-left corner.
  static Path _frameTab({required bool angled}) {
    final p = Path()
      ..moveTo(0, 0.3)
      ..lineTo(0.24, 0.3);
    if (angled) {
      p
        ..lineTo(0.34, 0.12)
        ..lineTo(0.34, 0);
    } else {
      p
        ..cubicTo(0.3, 0.3, 0.33, 0.25, 0.33, 0.16)
        ..lineTo(0.33, 0);
    }
    return p;
  }

  static Path _brace() => Path()
    ..moveTo(0.78, 0)
    ..cubicTo(0.48, 0, 0.46, 0.06, 0.46, 0.2)
    ..lineTo(0.46, 0.38)
    ..cubicTo(0.46, 0.46, 0.4, 0.5, 0.2, 0.5)
    ..cubicTo(0.4, 0.5, 0.46, 0.54, 0.46, 0.62)
    ..lineTo(0.46, 0.8)
    ..cubicTo(0.46, 0.94, 0.48, 1, 0.78, 1);

  Path _tailed(Path body, List<(double, double)> tail) =>
      Path.combine(PathOperation.union, body, _poly(tail));

  Path? outline(ShapeKind kind) => switch (kind) {
    // Basic shapes
    ShapeKind.doubleArrow => _poly([
      (0, 0.5), (0.28, 0), (0.28, 0.27), (0.72, 0.27), (0.72, 0), //
      (1, 0.5), (0.72, 1), (0.72, 0.73), (0.28, 0.73), (0.28, 1),
    ]),
    ShapeKind.leftArrow => _poly([
      (1, 0.3), (0.4, 0.3), (0.4, 0), (0, 0.5), (0.4, 1), (0.4, 0.7), //
      (1, 0.7),
    ]),
    ShapeKind.decagon => _poly([
      for (var i = 0; i < 10; i++)
        (
          0.5 + 0.5 * math.cos(-math.pi / 2 + 2 * math.pi * i / 10),
          0.5 + 0.5 * math.sin(-math.pi / 2 + 2 * math.pi * i / 10),
        ),
    ]),
    ShapeKind.cube => _poly([
      (0, 0.25), (0.25, 0), (1, 0), (1, 0.75), (0.75, 1), (0, 1), //
    ]),
    ShapeKind.leftBrace => _brace(),
    ShapeKind.rightBrace => _brace().transform(
      Float64List.fromList([-1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 1, 0, 0, 1]),
    ),
    // Flowchart
    ShapeKind.cylinder =>
      Path()
        ..moveTo(0, 0.12)
        ..lineTo(0, 0.88)
        ..arcTo(const Rect.fromLTRB(0, 0.76, 1, 1), math.pi, -math.pi, false)
        ..lineTo(1, 0.12)
        ..arcTo(const Rect.fromLTRB(0, 0, 1, 0.24), 0, -math.pi, false)
        ..close(),
    ShapeKind.delay =>
      Path()
        ..moveTo(0, 0)
        ..lineTo(0.5, 0)
        ..arcTo(const Rect.fromLTRB(0, 0, 1, 1), -math.pi / 2, math.pi, false)
        ..lineTo(0, 1)
        ..close(),
    ShapeKind.storedData =>
      Path()
        ..moveTo(0.15, 0)
        ..lineTo(1, 0)
        ..quadraticBezierTo(0.84, 0.5, 1, 1)
        ..lineTo(0.15, 1)
        ..quadraticBezierTo(-0.05, 0.5, 0.15, 0)
        ..close(),
    ShapeKind.document => _document(const Rect.fromLTRB(0, 0, 1, 1)),
    ShapeKind.manualInput => _poly([(0, 0.28), (1, 0), (1, 1), (0, 1)]),
    ShapeKind.merge => _poly([(0, 0), (1, 0), (0.5, 1)]),
    ShapeKind.multipleDocuments => _union([
      _document(const Rect.fromLTRB(0.12, 0, 1, 0.86)),
      _document(const Rect.fromLTRB(0, 0.14, 0.88, 1)),
    ]),
    ShapeKind.offPage => _poly([
      (0, 0),
      (1, 0),
      (1, 0.62),
      (0.5, 1),
      (0, 0.62),
    ]),
    ShapeKind.predefinedProcess ||
    ShapeKind.tableRows ||
    ShapeKind.tableColumns => Path()..addRect(const Rect.fromLTRB(0, 0, 1, 1)),
    ShapeKind.terminator =>
      Path()..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTRB(0, 0, 1, 1),
          Radius.elliptical(_rx(_short / 2), _ry(_short / 2)),
        ),
      ),
    ShapeKind.orJunction || ShapeKind.summingJunction =>
      Path()..addOval(const Rect.fromLTRB(0, 0, 1, 1)),
    ShapeKind.manualOperation => _poly([(0, 0), (1, 0), (0.8, 1), (0.2, 1)]),
    ShapeKind.card => _poly([(0.22, 0), (1, 0), (1, 1), (0, 1), (0, 0.28)]),
    ShapeKind.directAccess =>
      Path()
        ..moveTo(0.12, 0)
        ..lineTo(0.88, 0)
        ..arcTo(
          const Rect.fromLTRB(0.76, 0, 1, 1),
          -math.pi / 2,
          math.pi,
          false,
        )
        ..lineTo(0.12, 1)
        ..arcTo(const Rect.fromLTRB(0, 0, 0.24, 1), math.pi / 2, math.pi, false)
        ..close(),
    ShapeKind.internalStorage ||
    ShapeKind.quadrant ||
    ShapeKind.swimlane ||
    ShapeKind.frame ||
    ShapeKind.frameAngled ||
    ShapeKind.fragment => _rounded(const Rect.fromLTRB(0, 0, 1, 1)),
    ShapeKind.display =>
      Path()
        ..moveTo(0, 0.5)
        ..lineTo(0.18, 0)
        ..lineTo(0.82, 0)
        ..arcTo(
          const Rect.fromLTRB(0.64, 0, 1, 1),
          -math.pi / 2,
          math.pi,
          false,
        )
        ..lineTo(0.18, 1)
        ..close(),
    ShapeKind.loopLimit => _poly([
      (0.2, 0), (0.8, 0), (1, 0.28), (1, 1), (0, 1), (0, 0.28), //
    ]),
    ShapeKind.collate => _poly([
      (0, 0),
      (1, 0),
      (0.5, 0.5),
    ])..addPath(_poly([(0.5, 0.5), (1, 1), (0, 1)]), Offset.zero),
    // Callouts
    ShapeKind.rectangleCallout => _tailed(
      Path()..addRect(const Rect.fromLTRB(0, 0, 1, 0.76)),
      [(0.16, 0.75), (0.36, 0.75), (0.12, 1)],
    ),
    ShapeKind.ovalCallout => _tailed(
      Path()..addOval(const Rect.fromLTRB(0, 0, 1, 0.8)),
      [(0.6, 0.72), (0.8, 0.62), (0.8, 1)],
    ),
    ShapeKind.cloudCallout => _tailed(
      shapePath(ShapeKind.cloud, const Rect.fromLTRB(0, 0, 1, 0.82)),
      [(0.3, 0.7), (0.48, 0.72), (0.28, 1)],
    ),
    ShapeKind.burstCallout => _tailed(
      _poly([
        for (var i = 0; i < 24; i++)
          (
            0.5 +
                (i.isEven ? 0.5 : 0.36) *
                    math.cos(-math.pi / 2 + 2 * math.pi * i / 24),
            0.42 +
                (i.isEven ? 0.42 : 0.3) *
                    math.sin(-math.pi / 2 + 2 * math.pi * i / 24),
          ),
      ]),
      [(0.46, 0.76), (0.62, 0.74), (0.66, 1)],
    ),
    // Equations
    ShapeKind.minus => _poly([(0, 0.36), (1, 0.36), (1, 0.64), (0, 0.64)]),
    ShapeKind.multiply => _poly([
      (0, 0.17), (0.17, 0), (0.5, 0.33), (0.83, 0), (1, 0.17), //
      (0.67, 0.5), (1, 0.83), (0.83, 1), (0.5, 0.67), (0.17, 1),
      (0, 0.83), (0.33, 0.5),
    ]),
    ShapeKind.divide =>
      _poly([(0, 0.4), (1, 0.4), (1, 0.6), (0, 0.6)])
        ..addPath(_dot(0.5, 0.14, _short * 0.12), Offset.zero)
        ..addPath(_dot(0.5, 0.86, _short * 0.12), Offset.zero),
    ShapeKind.equals => _poly([
      (0, 0.2),
      (1, 0.2),
      (1, 0.42),
      (0, 0.42),
    ])..addPath(_poly([(0, 0.58), (1, 0.58), (1, 0.8), (0, 0.8)]), Offset.zero),
    ShapeKind.notEqual => _union([
      _poly([(0, 0.2), (1, 0.2), (1, 0.42), (0, 0.42)]),
      _poly([(0, 0.58), (1, 0.58), (1, 0.8), (0, 0.8)]),
      _poly([(0.56, 0), (0.78, 0), (0.44, 1), (0.22, 1)]),
    ]),
    // Quadrant chart: axes are lines only (four arrows round a small box).
    ShapeKind.axes => () {
      final ax = _rx(_short * 0.07), ay = _ry(_short * 0.07);
      return _lines([
        [(0, 0.5), (1, 0.5)],
        [(0.5, 0), (0.5, 1)],
        [(ax, 0.5 - ay), (0, 0.5), (ax, 0.5 + ay)],
        [(1 - ax, 0.5 - ay), (1, 0.5), (1 - ax, 0.5 + ay)],
        [(0.5 - ax, ay), (0.5, 0), (0.5 + ax, ay)],
        [(0.5 - ax, 1 - ay), (0.5, 1), (0.5 + ax, 1 - ay)],
      ])..addPath(
        _rounded(const Rect.fromLTRB(0.3, 0.3, 0.7, 0.7)),
        Offset.zero,
      );
    }(),
    _ => null,
  };

  Path? inner(ShapeKind kind) => switch (kind) {
    ShapeKind.cube => _lines([
      [(0, 0.25), (0.75, 0.25), (0.75, 1)],
      [(0.75, 0.25), (1, 0)],
    ]),
    ShapeKind.cylinder =>
      Path()..addArc(const Rect.fromLTRB(0, 0, 1, 0.24), math.pi, -math.pi),
    ShapeKind.multipleDocuments => _document(
      const Rect.fromLTRB(0, 0.14, 0.88, 1),
    ),
    ShapeKind.predefinedProcess => _lines([
      [(0.12, 0), (0.12, 1)],
      [(0.88, 0), (0.88, 1)],
    ]),
    ShapeKind.orJunction || ShapeKind.quadrant => _lines([
      [(0.5, 0), (0.5, 1)],
      [(0, 0.5), (1, 0.5)],
    ]),
    ShapeKind.summingJunction => _lines([
      [(0.146, 0.146), (0.854, 0.854)],
      [(0.854, 0.146), (0.146, 0.854)],
    ]),
    ShapeKind.directAccess =>
      Path()
        ..addArc(const Rect.fromLTRB(0.76, 0, 1, 1), -math.pi / 2, -math.pi),
    ShapeKind.internalStorage => _lines([
      [(0, 0.22), (1, 0.22)],
      [(0.18, 0), (0.18, 1)],
    ]),
    ShapeKind.tableRows => _lines([
      [(0.3, 0), (0.3, 1)],
      [(0, 1 / 3), (1, 1 / 3)],
      [(0, 2 / 3), (1, 2 / 3)],
    ]),
    ShapeKind.tableColumns => _lines([
      [(0, 0.22), (1, 0.22)],
      [(1 / 3, 0), (1 / 3, 1)],
      [(2 / 3, 0), (2 / 3, 1)],
    ]),
    ShapeKind.swimlane => _lines([
      [(0.2, 0), (0.2, 1)],
    ]),
    ShapeKind.frame => _frameTab(angled: false),
    ShapeKind.frameAngled => _frameTab(angled: true),
    // The divider is drawn dashed whatever the outline's style.
    ShapeKind.fragment =>
      _frameTab(angled: false)..addPath(
        _lines([
          for (var x = 0.1; x < 0.86; x += 0.16) [(x, 0.66), (x + 0.09, 0.66)],
        ]),
        Offset.zero,
      ),
    _ => null,
  };
}
