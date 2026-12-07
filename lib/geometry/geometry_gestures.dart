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
    if (_onBody(t, g.unitsPerCm, view, page)) return MoveHit(t.kind);
  }
  return null;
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
  }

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

  /// The gesture ended: the line drawn, if any (added by the surface).
  Stroke? finish() {
    g.feedback = null;
    return null;
  }

  void cancel() => g.feedback = null;
}
