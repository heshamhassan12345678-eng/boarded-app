import 'dart:math' as math;
import 'dart:ui' show Color, Offset;

import '../drawing/items.dart';
import '../drawing/zoom_pan.dart';
import 'edge_drawing.dart';
import 'geometry_painter.dart';
import 'geometry_tool.dart';
import 'geometry_tools.dart';

/// The ink a tool draws with: the pen's or the highlighter's.
typedef InkChoice = ({StrokeKind kind, Color colour, double width});

/// What a pointer going down touched.
sealed class GeometryHit {
  const GeometryHit(this.kind);

  final GeometryKind kind;
}

/// The × of a tool: take it away.
class RemoveHit extends GeometryHit {
  const RemoveHit(super.kind);
}

/// The body of a tool: slide it (and turn it with a second finger).
class MoveHit extends GeometryHit {
  const MoveHit(super.kind);
}

/// Just outside (or on) a drawing edge: draw along it.
class DrawHit extends GeometryHit {
  const DrawHit(super.kind, this.edge);

  final ToolEdge edge;
}

/// The compass's pencil leg: open or close it.
class CompassOpenHit extends GeometryHit {
  const CompassOpenHit() : super(GeometryKind.compass);
}

/// The compass's handle: turn it to draw.
class CompassTurnHit extends GeometryHit {
  const CompassTurnHit() : super(GeometryKind.compass);
}

/// Is the page point [page] on the body of [t]?
bool _onBody(GeometryTool t, double unitsPerCm, ZoomPan view, Offset page) {
  if (t.kind == GeometryKind.compass) {
    final parts = compassParts(t, unitsPerCm);
    final reach = 14 / view.scale;
    bool near(Offset a, Offset b) => _toSegment(page, a, b) <= reach;
    return near(parts.needle, parts.hinge) ||
        near(parts.pencil, parts.hinge) ||
        near(parts.hinge, parts.handle);
  }
  return bodyOf(t.kind).contains(toLocal(t, page, unitsPerCm));
}

double _toSegment(Offset p, Offset a, Offset b) {
  final ab = b - a;
  final len2 = ab.distanceSquared;
  if (len2 == 0) return (p - a).distance;
  final t = (((p - a).dx * ab.dx + (p - a).dy * ab.dy) / len2).clamp(0.0, 1.0);
  return (p - (a + ab * t)).distance;
}

/// What is under [screen] (surface coordinates): the × of a tool, then (when
/// [mayDraw]) a drawing edge, then a tool's body, the top tool first. Null
/// when no tool is there.
GeometryHit? hitTest(
  GeometryTools g,
  ZoomPan view,
  Offset screen, {
  required bool mayDraw,
}) {
  final closed = closeButtonHit(g, view, screen);
  if (closed != null) return RemoveHit(closed);
  final page = view.toPage(screen);
  for (final t in g.tools.reversed) {
    if (mayDraw) {
      final edge = _edgeAt(t, g.unitsPerCm, view, page);
      if (edge != null) return DrawHit(t.kind, edge);
    }
    if (_onBody(t, g.unitsPerCm, view, page)) return MoveHit(t.kind);
  }
  return null;
}

/// How far outside an edge (screen px) a pen still draws along it, and how far
/// inside it.
const double drawZoneOutside = 22, drawZoneInside = 8;

/// The drawing edge of [t] that [page] is close to (the closest one), if any.
ToolEdge? _edgeAt(
  GeometryTool t,
  double unitsPerCm,
  ZoomPan view,
  Offset page,
) {
  ToolEdge? best;
  var bestGap = double.infinity;
  for (final e in edgesOf(t.kind)) {
    final d = edgeDistance(e, t, unitsPerCm, page) * view.scale;
    if (d < -drawZoneInside || d > drawZoneOutside) continue;
    if (!_alongEdge(e, t, unitsPerCm, page)) continue;
    if (d.abs() < bestGap) {
      bestGap = d.abs();
      best = e;
    }
  }
  return best;
}

/// Is [page] beside edge [e], between its ends?
bool _alongEdge(ToolEdge e, GeometryTool t, double unitsPerCm, Offset page) {
  switch (e) {
    case StraightEdge():
      final a = toPage(t, e.a, unitsPerCm), b = toPage(t, e.b, unitsPerCm);
      final ab = b - a, ap = page - a;
      final s = (ap.dx * ab.dx + ap.dy * ab.dy) / ab.distanceSquared;
      return s >= 0 && s <= 1;
    case ArcEdge():
      return false;
  }
}

/// One use of a geometry tool by one or two pointers: sliding it, turning it
/// with a second finger, or (see [DrawHit]) drawing along it.
class GeometryGesture {
  GeometryGesture(
    this.g,
    this.view,
    this.hit,
    int pointer,
    Offset screen, {
    required this.ink,
    this.byTouch = true,
  }) {
    _pointers[pointer] = screen;
    _order.add(pointer);
    _startPage = _nowPage = view.toPage(screen);
  }

  /// Drawing along an edge: where the pointer went down and where it is now.
  late Offset _startPage, _nowPage;

  final GeometryTools g;
  final ZoomPan view;
  final GeometryHit hit;
  final InkChoice ink;

  /// Whether a finger holds the tool (only then can a second finger turn it).
  final bool byTouch;

  final Map<int, Offset> _pointers = {};
  final List<int> _order = [];

  /// While turning: the tool-local point under the first finger, and the angle
  /// of the line between the fingers and of the tool when turning started.
  Offset? _anchor;
  double _lineAngle0 = 0, _toolAngle0 = 0;

  GeometryTool get _tool => g.of(hit.kind)!;

  bool has(int pointer) => _pointers.containsKey(pointer);

  /// A second finger on the same tool's body starts turning it.
  bool addPointer(int pointer, Offset screen) {
    if (hit is! MoveHit || !byTouch || _pointers.length != 1) return false;
    if (g.of(hit.kind) == null) return false;
    if (!_onBody(_tool, g.unitsPerCm, view, view.toPage(screen))) return false;
    _pointers[pointer] = screen;
    _order.add(pointer);
    _startTurn();
    return true;
  }

  void _startTurn() {
    final a = _pointers[_order[0]]!, b = _pointers[_order[1]]!;
    _anchor = toLocal(_tool, view.toPage(a), g.unitsPerCm);
    _lineAngle0 = math.atan2(b.dy - a.dy, b.dx - a.dx);
    _toolAngle0 = _tool.angle;
  }

  void move(int pointer, Offset screen) {
    final before = _pointers[pointer];
    if (before == null || g.of(hit.kind) == null) return;
    _pointers[pointer] = screen;
    if (hit case DrawHit(:final edge)) {
      _nowPage = view.toPage(screen);
      final line = _line(edge);
      g.feedback = (
        ink: line == null ? const [] : [line.$1, line.$2],
        colour: ink.colour,
        width: ink.width,
        label: line == null
            ? null
            : '${((line.$2 - line.$1).distance / g.unitsPerCm).toStringAsFixed(1)} cm',
        labelAt: _nowPage,
      );
      return;
    }
    if (hit is! MoveHit) return;
    if (_pointers.length == 1) {
      final delta = (screen - before) / view.scale;
      g.update(_tool.copyWith(centre: _tool.centre + delta));
      return;
    }
    final a = _pointers[_order[0]]!, b = _pointers[_order[1]]!;
    final line = math.atan2(b.dy - a.dy, b.dx - a.dx);
    final angle = snapAngle(_toolAngle0 + line - _lineAngle0);
    final turned = _tool.copyWith(angle: angle);
    // Keep the point under the first finger under it.
    final centre =
        view.toPage(a) -
        (toPage(turned, _anchor!, g.unitsPerCm) - turned.centre);
    g
      ..update(turned.copyWith(centre: centre))
      ..feedback = (
        ink: const [],
        colour: ink.colour,
        width: 0,
        label: '${_degrees(angle)}°',
        labelAt: view.toPage(Offset.lerp(a, b, 0.5)!),
      );
  }

  static int _degrees(double radians) {
    final d = (radians * 180 / math.pi).round() % 360;
    return d < 0 ? d + 360 : d;
  }

  /// [pointer] went up. True when the gesture is over.
  bool removePointer(int pointer) {
    if (_pointers.remove(pointer) == null) return _pointers.isEmpty;
    _order.remove(pointer);
    if (_pointers.isNotEmpty) {
      // Back to sliding with the finger still down.
      _anchor = null;
      g.feedback = null;
    }
    return _pointers.isEmpty;
  }

  /// The straight line along [edge] from where the pointer went down to where
  /// it is now (null while shorter than a screen pixel).
  (Offset, Offset)? _line(ToolEdge edge) => switch (edge) {
    StraightEdge() => lineAlong(
      edge,
      _tool,
      g.unitsPerCm,
      _startPage,
      _nowPage,
      ink.width,
      minLength: 1 / view.scale,
    ),
    ArcEdge() => null,
  };

  /// The gesture ended: the line drawn, if any (added by the surface).
  Stroke? finish() {
    g.feedback = null;
    if (g.of(hit.kind) == null) return null;
    if (hit case DrawHit(:final edge)) {
      final line = _line(edge);
      if (line == null) return null;
      return Stroke(
        kind: ink.kind,
        color: ink.colour,
        width: ink.width,
        points: [line.$1, line.$2],
      );
    }
    return null;
  }

  void cancel() => g.feedback = null;
}
