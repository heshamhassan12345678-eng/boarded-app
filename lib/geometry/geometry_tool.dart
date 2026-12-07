import 'dart:math' as math;
import 'dart:ui' show Offset, Path, Rect;

import 'package:flutter/foundation.dart' show immutable;

/// The geometry tools under the ruler button, in the panel's order.
enum GeometryKind {
  ruler('Ruler'),
  protractor('Protractor'),
  setSquare45('Set square 45°'),
  setSquare60('Set square 30°/60°'),
  compass('Compass');

  const GeometryKind(this.label);

  final String label;
}

/// A tool lying on the page. Its shape is in centimetres around its own origin
/// (see [bodyOf], [edgesOf]); [centre] is where that origin lies on the page and
/// [angle] how far it is turned (radians, clockwise on screen).
///
/// The compass is different: [centre] is its needle point, [radius] how far it
/// is open (cm) and [pencilAngle] where its pencil is (radians).
@immutable
class GeometryTool {
  const GeometryTool({
    required this.kind,
    required this.centre,
    this.angle = 0,
    this.radius = 4,
    this.pencilAngle = 0,
  });

  final GeometryKind kind;
  final Offset centre;
  final double angle;
  final double radius;
  final double pencilAngle;

  GeometryTool copyWith({
    Offset? centre,
    double? angle,
    double? radius,
    double? pencilAngle,
  }) => GeometryTool(
    kind: kind,
    centre: centre ?? this.centre,
    angle: angle ?? this.angle,
    radius: radius ?? this.radius,
    pencilAngle: pencilAngle ?? this.pencilAngle,
  );

  @override
  bool operator ==(Object other) =>
      other is GeometryTool &&
      other.kind == kind &&
      other.centre == centre &&
      other.angle == angle &&
      other.radius == radius &&
      other.pencilAngle == pencilAngle;

  @override
  int get hashCode => Object.hash(kind, centre, angle, radius, pencilAngle);

  @override
  String toString() =>
      'GeometryTool(${kind.name}, $centre, $angle, $radius, $pencilAngle)';
}

/// An edge a tool draws along, in the tool's centimetres.
sealed class ToolEdge {
  const ToolEdge();
}

/// A straight edge from [a] to [b]; [outward] (length 1) points away from the
/// tool, where the ink goes.
class StraightEdge extends ToolEdge {
  const StraightEdge(this.a, this.b, this.outward);

  final Offset a, b, outward;
}

/// A curved edge: the circle around [centre] with [radius], from angle [from]
/// to [to] (radians, clockwise on screen); the ink goes outside it.
class ArcEdge extends ToolEdge {
  const ArcEdge(this.centre, this.radius, this.from, this.to);

  final Offset centre;
  final double radius, from, to;
}

// Sizes in cm (docs/superpowers/specs/2026-12-07-geometry-design.md).
const double rulerLength = 30, rulerHalfWidth = 1.6, rulerEndMargin = 0.5;
const double protractorRadius = 8, protractorStrip = 0.8;
const double compassLeg = 10, compassMinRadius = 0.5, compassMaxRadius = 20;

/// A set square's corners: the right angle, then along the base, then up.
List<Offset> _triangle(double base, double height) {
  const right = Offset.zero;
  final along = Offset(base, 0), up = Offset(0, -height);
  final centroid = (right + along + up) / 3;
  return [right - centroid, along - centroid, up - centroid];
}

final Map<GeometryKind, List<ToolEdge>> _edges = {
  GeometryKind.ruler: const [
    StraightEdge(
      Offset(-rulerLength / 2 - rulerEndMargin, -rulerHalfWidth),
      Offset(rulerLength / 2 + rulerEndMargin, -rulerHalfWidth),
      Offset(0, -1),
    ),
    StraightEdge(
      Offset(-rulerLength / 2 - rulerEndMargin, rulerHalfWidth),
      Offset(rulerLength / 2 + rulerEndMargin, rulerHalfWidth),
      Offset(0, 1),
    ),
  ],
  GeometryKind.setSquare45: _polygonEdges(_triangle(15, 15)),
  GeometryKind.setSquare60: _polygonEdges(_triangle(10 * math.sqrt(3), 10)),
  GeometryKind.protractor: const [
    StraightEdge(
      Offset(-protractorRadius, protractorStrip),
      Offset(protractorRadius, protractorStrip),
      Offset(0, 1),
    ),
    ArcEdge(Offset.zero, protractorRadius, -math.pi, 0),
  ],
  GeometryKind.compass: const [],
};

/// The sides of a convex polygon, each facing away from its middle.
List<ToolEdge> _polygonEdges(List<Offset> corners) {
  final middle =
      corners.fold(Offset.zero, (sum, p) => sum + p) /
      corners.length.toDouble();
  return [
    for (var i = 0; i < corners.length; i++)
      () {
        final a = corners[i], b = corners[(i + 1) % corners.length];
        final d = b - a;
        var n = Offset(d.dy, -d.dx) / d.distance;
        final m = Offset.lerp(a, b, 0.5)!;
        if ((m + n - middle).distance < (m - middle).distance) n = -n;
        return StraightEdge(a, b, n);
      }(),
  ];
}

/// The edges [kind] draws along (the compass has none: its pencil draws).
List<ToolEdge> edgesOf(GeometryKind kind) => _edges[kind]!;

final Map<GeometryKind, Path> _bodies = {};

/// The outline of [kind]'s body, in its centimetres (empty for the compass,
/// which is drawn from its parts).
Path bodyOf(GeometryKind kind) => _bodies[kind] ??= switch (kind) {
  GeometryKind.ruler =>
    Path()..addRect(
      const Rect.fromLTRB(
        -rulerLength / 2 - rulerEndMargin,
        -rulerHalfWidth,
        rulerLength / 2 + rulerEndMargin,
        rulerHalfWidth,
      ),
    ),
  GeometryKind.setSquare45 || GeometryKind.setSquare60 =>
    Path()..addPolygon([
      for (final e in edgesOf(kind).cast<StraightEdge>()) e.a,
    ], true),
  GeometryKind.protractor =>
    Path()
      ..moveTo(protractorRadius, protractorStrip)
      ..lineTo(protractorRadius, 0)
      ..arcTo(
        Rect.fromCircle(center: Offset.zero, radius: protractorRadius),
        0,
        -math.pi,
        false,
      )
      ..lineTo(-protractorRadius, protractorStrip)
      ..close(),
  GeometryKind.compass => Path(),
};

Offset _turn(Offset p, double angle) {
  final c = math.cos(angle), s = math.sin(angle);
  return Offset(p.dx * c - p.dy * s, p.dx * s + p.dy * c);
}

/// Where the tool-local point [local] (cm) lies on the page.
Offset toPage(GeometryTool t, Offset local, double unitsPerCm) =>
    t.centre + _turn(local * unitsPerCm, t.angle);

/// The tool-local point (cm) under the page point [page].
Offset toLocal(GeometryTool t, Offset page, double unitsPerCm) =>
    _turn(page - t.centre, -t.angle) / unitsPerCm;

/// A direction in the tool (no length change) as a page direction.
Offset turnToPage(GeometryTool t, Offset direction) =>
    _turn(direction, t.angle);

/// Where a compass's parts are on the page: the needle point, the pencil tip,
/// the hinge where the legs meet and the handle above it.
typedef CompassParts = ({
  Offset needle,
  Offset pencil,
  Offset hinge,
  Offset handle,
});

/// The parts of compass [t] on the page.
CompassParts compassParts(GeometryTool t, double unitsPerCm) {
  final along = Offset(math.cos(t.pencilAngle), math.sin(t.pencilAngle));
  final up = Offset(along.dy, -along.dx);
  final pencil = t.centre + along * (t.radius * unitsPerCm);
  final half = t.radius / 2;
  final rise =
      math.sqrt(math.max(0, compassLeg * compassLeg - half * half)) *
      unitsPerCm;
  final hinge = Offset.lerp(t.centre, pencil, 0.5)! + up * rise;
  return (
    needle: t.centre,
    pencil: pencil,
    hinge: hinge,
    handle: hinge + up * (compassHandle * unitsPerCm),
  );
}

/// How far the compass handle sits above its hinge, in cm.
const double compassHandle = 1.2;
