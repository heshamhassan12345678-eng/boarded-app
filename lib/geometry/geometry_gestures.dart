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
    if (t.kind == GeometryKind.compass) {
      final parts = compassParts(t, g.unitsPerCm);
      double gap(Offset p) => (view.toScreen(p) - screen).distance;
      bool near(Offset p) => gap(p) <= 24;
      // Closed up, the pencil is right beside the needle: the nearer wins.
      if (near(parts.pencil) && gap(parts.pencil) < gap(parts.needle)) {
        return const CompassOpenHit();
      }
      if (near(parts.handle)) return const CompassTurnHit();
    }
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
      final angle = _localAngle(e, t, unitsPerCm, page);
      return angle >= e.from && angle <= e.to;
  }
}

/// The angle of [page] around the centre of arc [e], in the tool's frame.
double _localAngle(ArcEdge e, GeometryTool t, double unitsPerCm, Offset page) {
  final p = toLocal(t, page, unitsPerCm) - e.centre;
  return math.atan2(p.dy, p.dx);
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
    if (hit case DrawHit(edge: final ArcEdge arc)) {
      _arcStart = _arcNow = _localAngle(arc, _tool, g.unitsPerCm, _startPage);
    }
    if (hit is CompassTurnHit) {
      _pencilStart = _tool.pencilAngle;
      _handleAngle = _angleAroundNeedle(_startPage);
    }
  }

  /// Drawing along an edge: where the pointer went down and where it is now.
  late Offset _startPage, _nowPage;

  /// Drawing along an arc: the pointer's angle around its centre when it went
  /// down and now, followed continuously (it may pass behind the baseline).
  double _arcStart = 0, _arcNow = 0;

  /// Turning the compass: its pencil's angle when the turn started, and how
  /// far the handle has gone round since (radians, either way).
  double _pencilStart = 0, _turned = 0;
  double _handleAngle = 0;

  double _angleAroundNeedle(Offset page) {
    final d = page - _tool.centre;
    return math.atan2(d.dy, d.dx);
  }

  /// [step] brought into -π..π, so an angle can be followed past ±π.
  static double _wrap(double step) {
    while (step > math.pi) {
      step -= 2 * math.pi;
    }
    while (step <= -math.pi) {
      step += 2 * math.pi;
    }
    return step;
  }

  /// The arc the compass pencil has drawn so far (at most one full turn).
  List<Offset>? _compassInk() {
    final t = _tool;
    final turned = _turned.clamp(-2 * math.pi, 2 * math.pi);
    final radius = t.radius * g.unitsPerCm;
    if (turned.abs() * radius * view.scale < 1) return null;
    return arcAlong(t.centre, radius, _pencilStart, _pencilStart + turned);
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
    // The compass turns with its handle, not with two fingers.
    if (hit.kind == GeometryKind.compass) return false;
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
      if (edge is ArcEdge) {
        final raw = _localAngle(edge, _tool, g.unitsPerCm, _nowPage);
        var step = raw - _arcNow;
        while (step > math.pi) {
          step -= 2 * math.pi;
        }
        while (step <= -math.pi) {
          step += 2 * math.pi;
        }
        _arcNow += step;
      }
      final line = _ink(edge);
      g.feedback = (
        ink: line ?? const [],
        colour: ink.colour,
        width: ink.width,
        label: line == null ? null : _label(edge, line),
        labelAt: _nowPage,
      );
      return;
    }
    if (hit is CompassOpenHit) {
      final page = view.toPage(screen);
      final d = page - _tool.centre;
      final radius = (d.distance / g.unitsPerCm).clamp(
        compassMinRadius,
        compassMaxRadius,
      );
      g
        ..update(
          _tool.copyWith(
            radius: radius,
            pencilAngle: d.distance == 0
                ? _tool.pencilAngle
                : math.atan2(d.dy, d.dx),
          ),
        )
        ..feedback = (
          ink: const [],
          colour: ink.colour,
          width: 0,
          label: 'r = ${radius.toStringAsFixed(1)} cm',
          labelAt: page,
        );
      return;
    }
    if (hit is CompassTurnHit) {
      final now = _angleAroundNeedle(view.toPage(screen));
      _turned += _wrap(now - _handleAngle);
      _handleAngle = now;
      g.update(_tool.copyWith(pencilAngle: _pencilStart + _turned));
      final arc = _compassInk();
      final turned = _turned.clamp(-2 * math.pi, 2 * math.pi);
      g.feedback = (
        ink: arc ?? const [],
        colour: ink.colour,
        width: ink.width,
        label: '${(turned.abs() * 180 / math.pi).round()}°',
        labelAt: view.toPage(screen),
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

  /// The ink along [edge] from where the pointer went down to where it is now:
  /// a straight line, or an arc kept within the scale (null while shorter than
  /// a screen pixel).
  List<Offset>? _ink(ToolEdge edge) {
    switch (edge) {
      case StraightEdge():
        final line = lineAlong(
          edge,
          _tool,
          g.unitsPerCm,
          _startPage,
          _nowPage,
          ink.width,
          minLength: 1 / view.scale,
        );
        return line == null ? null : [line.$1, line.$2];
      case ArcEdge():
        final (from, to) = _arcAngles(edge);
        final radius = edge.radius * g.unitsPerCm + ink.width / 2;
        if ((to - from).abs() * radius * view.scale < 1) return null;
        final t = _tool;
        return arcAlong(
          toPage(t, edge.centre, g.unitsPerCm),
          radius,
          from + t.angle,
          to + t.angle,
        );
    }
  }

  /// The arc's start and end angles (tool frame), kept within the scale.
  (double, double) _arcAngles(ArcEdge edge) =>
      (_arcStart.clamp(edge.from, edge.to), _arcNow.clamp(edge.from, edge.to));

  /// "7.4 cm" along a straight edge, "62°" around an arc.
  String _label(ToolEdge edge, List<Offset> line) => switch (edge) {
    StraightEdge() =>
      '${((line.last - line.first).distance / g.unitsPerCm).toStringAsFixed(1)} cm',
    ArcEdge() => () {
      final (from, to) = _arcAngles(edge);
      return '${((to - from).abs() * 180 / math.pi).round()}°';
    }(),
  };

  /// The gesture ended: the line drawn, if any (added by the surface).
  Stroke? finish() {
    g.feedback = null;
    if (g.of(hit.kind) == null) return null;
    final drawn = switch (hit) {
      DrawHit(:final edge) => _ink(edge),
      CompassTurnHit() => _compassInk(),
      _ => null,
    };
    if (hit is DrawHit || hit is CompassTurnHit) {
      final line = drawn;
      if (line == null) return null;
      return Stroke(
        kind: ink.kind,
        color: ink.colour,
        width: ink.width,
        points: line,
      );
    }
    return null;
  }

  void cancel() => g.feedback = null;
}
