import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import 'geometry.dart';
import 'shape_paths.dart';

/// Anything on a page: ink strokes, shapes, lines and arrows, text, sticky notes
/// and pictures. Items are immutable; moving, resizing and erasing make new ones,
/// which is what lets undo keep whole lists cheaply.
@immutable
sealed class BoardItem {
  const BoardItem();

  /// The area the item covers, in page coordinates.
  Rect get bounds;

  Map<String, dynamic> toJson();

  /// Moved by [delta] after scaling by [scale] around [origin].
  BoardItem transformed({
    Offset delta = Offset.zero,
    double scale = 1,
    Offset origin = Offset.zero,
  });

  /// Does an eraser of [radius] moving from [from] to [to] touch the item?
  bool touchedBy(Offset from, Offset to, double radius) =>
      segmentTouchesRect(from, to, bounds.inflate(radius));

  /// Is the item under a tap at [p] (within [radius])? The select tool uses this.
  bool hitBy(Offset p, double radius) => touchedBy(p, p, radius);

  /// How much of the item (0..1) lies inside the closed [loop].
  double shareInside(List<Offset> loop) {
    final b = bounds;
    var inside = 0;
    for (var i = 0; i < 5; i++) {
      for (var j = 0; j < 5; j++) {
        final p = Offset(
          b.left + b.width * (i + 0.5) / 5,
          b.top + b.height * (j + 0.5) / 5,
        );
        if (pointInPolygon(p, loop)) inside++;
      }
    }
    return inside / 25;
  }

  static BoardItem fromJson(Map<String, dynamic> json) =>
      switch (json['type'] ?? 'stroke') {
        'stroke' => Stroke.fromJson(json),
        'shape' => ShapeItem.fromJson(json),
        'line' => LineItem.fromJson(json),
        'text' => TextItem.fromJson(json),
        'note' => NoteItem.fromJson(json),
        'image' => ImageItem.fromJson(json),
        final other => throw FormatException('unknown item type: $other'),
      };
}

// --- JSON helpers -----------------------------------------------------------

/// A colour as saved: `#AARRGGBB`.
String colorToJson(Color c) =>
    '#${c.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}';

/// A colour saved by [colorToJson]; throws a [FormatException] otherwise.
Color colorFromJson(Object? v) {
  if (v is! String || !RegExp(r'^#[0-9A-Fa-f]{8}$').hasMatch(v)) {
    throw FormatException('bad colour: $v');
  }
  return Color(int.parse(v.substring(1), radix: 16));
}

double _num(Map<String, dynamic> json, String key, {double? min}) {
  final v = json[key];
  if (v is! num || (min != null && v < min)) {
    throw FormatException('bad $key: $v');
  }
  return v.toDouble();
}

List<num> _offsetJson(Offset p) => [_round(p.dx), _round(p.dy)];

Offset _offsetFrom(Object? v) {
  if (v is! List || v.length != 2 || v.any((e) => e is! num)) {
    throw FormatException('bad point: $v');
  }
  return Offset((v[0] as num).toDouble(), (v[1] as num).toDouble());
}

List<num> _rectJson(Rect r) => [
  _round(r.left),
  _round(r.top),
  _round(r.width),
  _round(r.height),
];

Rect _rectFrom(Object? v) {
  if (v is! List || v.length != 4 || v.any((e) => e is! num)) {
    throw FormatException('bad rectangle: $v');
  }
  final n = [for (final e in v) (e as num).toDouble()];
  if (n[2] < 0 || n[3] < 0) throw FormatException('bad rectangle: $v');
  return Rect.fromLTWH(n[0], n[1], n[2], n[3]);
}

Offset _map(Offset p, Offset delta, double scale, Offset origin) =>
    origin + (p - origin) * scale + delta;

Rect _mapRect(Rect r, Offset delta, double scale, Offset origin) =>
    Rect.fromPoints(
      _map(r.topLeft, delta, scale, origin),
      _map(r.bottomRight, delta, scale, origin),
    );

/// Does the segment [a]–[b] touch the rectangle [r]?
bool segmentTouchesRect(Offset a, Offset b, Rect r) {
  if (r.contains(a) || r.contains(b)) return true;
  final corners = [r.topLeft, r.topRight, r.bottomRight, r.bottomLeft];
  for (var i = 0; i < 4; i++) {
    if (segmentDistance(a, b, corners[i], corners[(i + 1) % 4]) == 0) {
      return true;
    }
  }
  return false;
}

// --- Ink --------------------------------------------------------------------

enum StrokeKind { pen, highlighter }

/// One line drawn with the pen or the highlighter, in page coordinates.
/// Immutable: erasers and undo replace strokes instead of changing them.
@immutable
final class Stroke extends BoardItem {
  Stroke({
    required this.kind,
    required this.color,
    required this.width,
    required List<Offset> points,
    List<double>? pressures,
  }) : points = List.unmodifiable(points),
       pressures = pressures == null ? null : List.unmodifiable(pressures) {
    if (points.isEmpty) {
      throw ArgumentError('a stroke needs at least one point');
    }
    if (pressures != null && pressures.length != points.length) {
      throw ArgumentError('one pressure per point');
    }
  }

  final StrokeKind kind;
  final Color color;
  final double width;
  final List<Offset> points;

  /// Stylus pressure 0..1 per point, or null (finger, mouse): even width.
  final List<double>? pressures;

  /// Area covered by the stroke, including half its width on every side.
  @override
  late final Rect bounds = () {
    var l = points.first.dx, t = points.first.dy, r = l, b = t;
    for (final p in points) {
      l = math.min(l, p.dx);
      t = math.min(t, p.dy);
      r = math.max(r, p.dx);
      b = math.max(b, p.dy);
    }
    return Rect.fromLTRB(l, t, r, b).inflate(width / 2);
  }();

  Stroke copyWith({Color? color}) => Stroke(
    kind: kind,
    color: color ?? this.color,
    width: width,
    points: points,
    pressures: pressures,
  );

  Stroke withPoints(List<Offset> points, List<double>? pressures) => Stroke(
    kind: kind,
    color: color,
    width: width,
    points: points,
    pressures: pressures,
  );

  @override
  Stroke transformed({
    Offset delta = Offset.zero,
    double scale = 1,
    Offset origin = Offset.zero,
  }) => Stroke(
    kind: kind,
    color: color,
    width: width * scale,
    points: [for (final p in points) _map(p, delta, scale, origin)],
    pressures: pressures,
  );

  @override
  bool touchedBy(Offset from, Offset to, double radius) {
    final reach = radius + width / 2;
    if (!Rect.fromPoints(from, to).inflate(radius).overlaps(bounds)) {
      return false;
    }
    if (points.length == 1) {
      return distanceToSegment(points.first, from, to) <= reach;
    }
    for (var i = 1; i < points.length; i++) {
      if (segmentDistance(points[i - 1], points[i], from, to) <= reach) {
        return true;
      }
    }
    return false;
  }

  @override
  double shareInside(List<Offset> loop) {
    // Sample along the length so a long straight line counts by length, not by its two ends.
    final (samples, _) = densify(points, null, math.max(1.0, width / 2));
    return samples.where((p) => pointInPolygon(p, loop)).length /
        samples.length;
  }

  /// Compact JSON: points rounded to 0.1 px, pressure to 0.01, left out when absent.
  @override
  Map<String, dynamic> toJson() => {
    'type': 'stroke',
    'kind': kind.name,
    'color':
        '#${color.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}',
    'width': _round(width, 100),
    'points': [
      for (final p in points) ...[_round(p.dx, 10), _round(p.dy, 10)],
    ],
    if (pressures != null)
      'pressure': [for (final v in pressures!) _round(v, 100)],
  };

  factory Stroke.fromJson(Map<String, dynamic> json) {
    final kind = StrokeKind.values
        .where((k) => k.name == json['kind'])
        .firstOrNull;
    final color = json['color'], width = json['width'], points = json['points'];
    final pressure = json['pressure'];
    if (kind == null ||
        color is! String ||
        !RegExp(r'^#[0-9A-Fa-f]{8}$').hasMatch(color) ||
        width is! num ||
        width <= 0 ||
        points is! List ||
        points.isEmpty ||
        points.length.isOdd ||
        points.any((v) => v is! num) ||
        (pressure != null &&
            (pressure is! List ||
                pressure.length != points.length ~/ 2 ||
                pressure.any((v) => v is! num)))) {
      throw FormatException('not a stroke: $json');
    }
    return Stroke(
      kind: kind,
      color: Color(int.parse(color.substring(1), radix: 16)),
      width: width.toDouble(),
      points: [
        for (var i = 0; i < points.length; i += 2)
          Offset(
            (points[i] as num).toDouble(),
            (points[i + 1] as num).toDouble(),
          ),
      ],
      pressures: pressure == null
          ? null
          : [for (final v in pressure as List) (v as num).toDouble()],
    );
  }
}

num _round(double v, [int k = 10]) {
  final r = (v * k).round() / k;
  return r == r.roundToDouble() ? r.toInt() : r;
}

// --- Cuts ---------------------------------------------------------------------

enum CutKind {
  /// Rubbed out by the pixel eraser: everything within [Cut.radius] of the track.
  track,

  /// Cut away by the lasso: everything inside the loop.
  inside,

  /// Cut away by the lasso: everything outside the loop.
  outside,
}

/// A part of a shape or a line that is no longer there. The item keeps its cuts
/// (they move and resize with it) and is painted without those parts.
@immutable
final class Cut {
  Cut._(this.kind, List<Offset> points, this.radius)
    : points = List.unmodifiable(points);

  /// What the pixel eraser rubbed out, moving along [points].
  factory Cut.track(List<Offset> points, double radius) =>
      Cut._(CutKind.track, points, radius);

  /// Everything inside [loop] is gone.
  factory Cut.inside(List<Offset> loop) => Cut._(CutKind.inside, loop, 0);

  /// Everything outside [loop] is gone.
  factory Cut.outside(List<Offset> loop) => Cut._(CutKind.outside, loop, 0);

  final CutKind kind;
  final List<Offset> points;
  final double radius;

  late final Rect _box = () {
    var r = Rect.fromPoints(points.first, points.first);
    for (final p in points) {
      r = r.expandToInclude(Rect.fromPoints(p, p));
    }
    return r.inflate(radius);
  }();

  /// Is the point [p] gone?
  bool removes(Offset p) => switch (kind) {
    CutKind.track => _box.contains(p) && _nearTrack(p),
    CutKind.inside => _box.contains(p) && pointInPolygon(p, points),
    CutKind.outside => !_box.contains(p) || !pointInPolygon(p, points),
  };

  bool _nearTrack(Offset p) {
    if (points.length == 1) return (p - points.first).distance <= radius;
    for (var i = 1; i < points.length; i++) {
      if (distanceToSegment(p, points[i - 1], points[i]) <= radius) return true;
    }
    return false;
  }

  /// The same track, one eraser step longer.
  Cut extendedTo(Offset p) => Cut._(kind, [...points, p], radius);

  Cut transformed(Offset delta, double scale, Offset origin) => Cut._(kind, [
    for (final p in points) _map(p, delta, scale, origin),
  ], radius * scale);

  Map<String, dynamic> toJson() => {
    'cut': kind.name,
    'points': [
      for (final p in points) ...[_round(p.dx), _round(p.dy)],
    ],
    if (kind == CutKind.track) 'radius': _round(radius, 100),
  };

  factory Cut.fromJson(Object? json) {
    if (json is! Map) throw FormatException('not a cut: $json');
    final kind = CutKind.values.where((k) => k.name == json['cut']).firstOrNull;
    final flat = json['points'];
    if (kind == null ||
        flat is! List ||
        flat.isEmpty ||
        flat.length.isOdd ||
        flat.any((v) => v is! num) ||
        (kind != CutKind.track && flat.length < 6)) {
      throw FormatException('not a cut: $json');
    }
    final radius = json['radius'];
    if (kind == CutKind.track && (radius is! num || radius <= 0)) {
      throw FormatException('bad cut radius: $radius');
    }
    return Cut._(kind, [
      for (var i = 0; i < flat.length; i += 2)
        Offset((flat[i] as num).toDouble(), (flat[i + 1] as num).toDouble()),
    ], kind == CutKind.track ? (radius as num).toDouble() : 0);
  }
}

List<Cut> _cutsFrom(Object? json) {
  if (json == null) return const [];
  if (json is! List) throw FormatException('bad cuts: $json');
  return [for (final c in json) Cut.fromJson(c)];
}

bool _removed(List<Cut> cuts, Offset p) {
  for (final c in cuts) {
    if (c.removes(p)) return true;
  }
  return false;
}

Rect _boundsOf(List<Offset> points, double pad) {
  if (points.isEmpty) return Rect.zero;
  var l = points.first.dx, t = points.first.dy, r = l, b = t;
  for (final p in points) {
    l = math.min(l, p.dx);
    t = math.min(t, p.dy);
    r = math.max(r, p.dx);
    b = math.max(b, p.dy);
  }
  return Rect.fromLTRB(l, t, r, b).inflate(pad);
}

/// Points spread over a shape: along its outline every 2 units, and inside it on
/// a grid (cells [cell] wide) when it is filled.
typedef _ShapeSamples = ({
  List<Offset> outline,
  List<Offset> fill,
  double cell,
});

final Expando<_ShapeSamples> _shapeSamples = Expando('shape samples');
final Expando<_ShapeSamples> _shapeVisible = Expando('visible shape samples');
final Expando<List<Offset>> _lineSamples = Expando('line samples');
final Expando<List<Offset>> _lineVisible = Expando('visible line samples');

// --- Shapes -----------------------------------------------------------------

/// How a line or an outline is drawn.
enum LineStyle {
  solid('Solid'),
  dashed('Dashed'),
  dotted('Dotted');

  const LineStyle(this.label);

  final String label;
}

/// What sits at the end of a line or an arrow.
enum TipStyle {
  none('No tip'),
  open('Open arrow'),
  triangle('Arrow'),
  dot('Dot'),
  diamond('Diamond'),
  bar('Bar');

  const TipStyle(this.label);

  final String label;
}

/// Shapes from the shape panel (the lines and arrows there are [LineItem]s).
enum ShapeKind {
  rectangle('Rectangle'),
  diamond('Diamond'),
  ellipse('Circle'),
  parallelogram('Parallelogram'),
  triangle('Triangle'),
  star('Star'),
  heart('Heart'),
  cloud('Cloud'),
  blockArrow('Right arrow'),
  roundedRectangle('Rounded rectangle'),
  rightTriangle('Right triangle'),
  trapezoid('Trapezoid'),
  pentagon('Pentagon'),
  hexagon('Hexagon'),
  octagon('Octagon'),
  cross('Plus'),
  speechBubble('Speech bubble'),
  doubleArrow('Double arrow'),
  leftArrow('Left arrow'),
  decagon('Decagon'),
  cube('Cube'),
  leftBrace('Left brace'),
  rightBrace('Right brace'),
  cylinder('Database'),
  delay('Delay'),
  storedData('Stored data'),
  document('Document'),
  manualInput('Manual input'),
  merge('Merge'),
  multipleDocuments('Documents'),
  offPage('Off-page link'),
  predefinedProcess('Predefined process'),
  terminator('Start / end'),
  orJunction('Or'),
  summingJunction('Summing junction'),
  manualOperation('Manual operation'),
  card('Card'),
  directAccess('Direct access storage'),
  internalStorage('Internal storage'),
  display('Display'),
  loopLimit('Loop limit'),
  collate('Collate'),
  tableRows('Table (rows)'),
  tableColumns('Table (columns)'),
  rectangleCallout('Rectangle callout'),
  ovalCallout('Oval callout'),
  cloudCallout('Thought bubble'),
  burstCallout('Burst callout'),
  minus('Minus'),
  multiply('Times'),
  divide('Divide'),
  equals('Equals'),
  notEqual('Not equal'),
  quadrant('Quadrants'),
  axes('Axes'),
  swimlane('Lane'),
  frame('Frame'),
  frameAngled('Frame (angled tab)'),
  fragment('Frame with divider');

  const ShapeKind(this.label);

  final String label;

  /// Shapes made only of lines (braces, axes) have no inside to fill.
  bool get fillable => switch (this) {
    leftBrace || rightBrace || axes => false,
    _ => true,
  };
}

/// Marks "leave this as it is" in [ShapeItem.copyWith] (the fill may be set to null).
const Object _keep = Object();

/// A shape drawn from corner [a] to corner [b].
final class ShapeItem extends BoardItem {
  const ShapeItem({
    required this.kind,
    required this.a,
    required this.b,
    required this.color,
    required this.width,
    this.fill,
    this.line = LineStyle.solid,
    this.cuts = const [],
  });

  final ShapeKind kind;
  final Offset a, b;

  /// The outline's colour.
  final Color color;
  final double width;

  /// The colour inside, with its opacity in the alpha; null when not filled.
  final Color? fill;

  /// How the outline is drawn.
  final LineStyle line;

  /// Parts rubbed out or cut away.
  final List<Cut> cuts;

  /// Has a fill that shows (shapes made only of lines cannot be filled).
  bool get filled => fill != null && kind.fillable;

  Rect get rect => Rect.fromPoints(a, b);

  /// The outline as drawn (mirrored to follow the drag direction).
  Path get path => pathOfShape(this);

  /// Lines drawn inside the outline (a database's rim, a table's grid), if any.
  Path? get inner => innerOfShape(this);

  /// The area of the whole shape, cuts or not.
  Rect get wholeBounds => rect.inflate(width / 2);

  @override
  Rect get bounds {
    if (cuts.isEmpty) return wholeBounds;
    final v = _visible;
    final outline = _boundsOf(v.outline, width / 2);
    if (v.fill.isEmpty) return outline;
    final fill = _boundsOf(v.fill, v.cell / 2);
    return v.outline.isEmpty ? fill : outline.expandToInclude(fill);
  }

  _ShapeSamples get _samples => _shapeSamples[this] ??= () {
    final outline = <Offset>[];
    for (final p in [path, ?inner]) {
      for (final metric in p.computeMetrics()) {
        for (var d = 0.0; d <= metric.length; d += 2) {
          outline.add(metric.getTangentForOffset(d)!.position);
        }
      }
    }
    final fill = <Offset>[];
    final cell = math.max(3.0, rect.longestSide / 24);
    if (filled) {
      for (var y = rect.top + cell / 2; y < rect.bottom; y += cell) {
        for (var x = rect.left + cell / 2; x < rect.right; x += cell) {
          final p = Offset(x, y);
          if (path.contains(p)) fill.add(p);
        }
      }
    }
    return (outline: outline, fill: fill, cell: cell);
  }();

  _ShapeSamples get _visible {
    if (cuts.isEmpty) return _samples;
    return _shapeVisible[this] ??= () {
      final all = _samples;
      return (
        outline: [
          for (final p in all.outline)
            if (!_removed(cuts, p)) p,
        ],
        fill: [
          for (final p in all.fill)
            if (!_removed(cuts, p)) p,
        ],
        cell: all.cell,
      );
    }();
  }

  /// Points on the shape (its lines, and its inside when filled) that are still there.
  List<Offset> get visibleSamples {
    final v = _visible;
    return v.fill.isEmpty ? v.outline : [...v.outline, ...v.fill];
  }

  ShapeItem withCut(Cut cut) => withCuts([...cuts, cut]);

  ShapeItem withCuts(List<Cut> cuts) => ShapeItem(
    kind: kind,
    a: a,
    b: b,
    color: color,
    width: width,
    fill: fill,
    line: line,
    cuts: cuts,
  );

  /// A restyled copy; pass `fill: null` to take the fill away.
  ShapeItem copyWith({
    Color? color,
    double? width,
    LineStyle? line,
    Object? fill = _keep,
  }) => ShapeItem(
    kind: kind,
    a: a,
    b: b,
    color: color ?? this.color,
    width: width ?? this.width,
    fill: identical(fill, _keep) ? this.fill : fill as Color?,
    line: line ?? this.line,
    cuts: cuts,
  );

  /// Touched where it can be seen: on its lines, or inside it when filled.
  @override
  bool touchedBy(Offset from, Offset to, double radius) {
    final v = _visible, reach = radius + width / 2;
    if (!Rect.fromPoints(
      from,
      to,
    ).inflate(reach + v.cell).overlaps(wholeBounds)) {
      return false;
    }
    for (final p in v.outline) {
      if (distanceToSegment(p, from, to) <= reach) return true;
    }
    for (final p in v.fill) {
      if (distanceToSegment(p, from, to) <= radius + v.cell) return true;
    }
    return false;
  }

  /// A tap inside an outlined shape picks it too, unless that part was cut away.
  @override
  bool hitBy(Offset p, double radius) =>
      touchedBy(p, p, radius) ||
      (kind.fillable && path.contains(p) && !_removed(cuts, p));

  @override
  double shareInside(List<Offset> loop) {
    final samples = visibleSamples;
    if (samples.isEmpty) return 0;
    return samples.where((p) => pointInPolygon(p, loop)).length /
        samples.length;
  }

  @override
  ShapeItem transformed({
    Offset delta = Offset.zero,
    double scale = 1,
    Offset origin = Offset.zero,
  }) => ShapeItem(
    kind: kind,
    a: _map(a, delta, scale, origin),
    b: _map(b, delta, scale, origin),
    color: color,
    width: width * scale,
    fill: fill,
    line: line,
    cuts: [for (final c in cuts) c.transformed(delta, scale, origin)],
  );

  @override
  Map<String, dynamic> toJson() => {
    'type': 'shape',
    'shape': kind.name,
    'a': _offsetJson(a),
    'b': _offsetJson(b),
    'color': colorToJson(color),
    'width': _round(width, 100),
    if (fill != null) 'fill': colorToJson(fill!),
    if (line != LineStyle.solid) 'line': line.name,
    if (cuts.isNotEmpty) 'cuts': [for (final c in cuts) c.toJson()],
  };

  factory ShapeItem.fromJson(Map<String, dynamic> json) {
    final kind = ShapeKind.values
        .where((k) => k.name == json['shape'])
        .firstOrNull;
    if (kind == null) throw FormatException('unknown shape: ${json['shape']}');
    final color = colorFromJson(json['color']);
    return ShapeItem(
      kind: kind,
      a: _offsetFrom(json['a']),
      b: _offsetFrom(json['b']),
      color: color,
      width: _num(json, 'width', min: 0),
      fill: json['fill'] != null
          ? colorFromJson(json['fill'])
          // Boards from 0.3.x: "filled" meant the outline colour at 22%.
          : (json['filled'] == true ? color.withValues(alpha: 0.22) : null),
      line: _enumFrom(LineStyle.values, json['line'], LineStyle.solid),
      cuts: _cutsFrom(json['cuts']),
    );
  }
}

T _enumFrom<T extends Enum>(List<T> values, Object? name, T fallback) {
  if (name == null) return fallback;
  return values.where((v) => v.name == name).firstOrNull ??
      (throw FormatException('unknown style: $name'));
}

// --- Lines and arrows ---------------------------------------------------------

/// A line from [a] to [b]: straight, curved or in right-angled steps (elbow),
/// with a tip at either end.
final class LineItem extends BoardItem {
  const LineItem({
    required this.a,
    required this.b,
    required this.color,
    required this.width,
    this.start = TipStyle.none,
    this.end = TipStyle.none,
    this.curve = 0,
    this.elbow = false,
    this.line = LineStyle.solid,
    this.cuts = const [],
  });

  final Offset a, b;
  final Color color;
  final double width;

  /// The tips at [a] and at [b].
  final TipStyle start, end;

  /// How far the middle bends sideways, as a share of the length (0 = straight).
  final double curve;

  /// Goes across, down, then across again, with rounded corners.
  final bool elbow;

  /// How the line is drawn.
  final LineStyle line;

  /// Parts rubbed out or cut away.
  final List<Cut> cuts;

  bool get startTip => start != TipStyle.none;
  bool get endTip => end != TipStyle.none;

  /// Control point of the quadratic curve (the midpoint when straight).
  Offset get control {
    final mid = Offset.lerp(a, b, 0.5)!;
    final d = b - a;
    return mid + Offset(-d.dy, d.dx) * curve;
  }

  /// Where an elbow line turns: halfway across.
  double get _turnX => (a.dx + b.dx) / 2;

  /// Points along the line, for hit tests and lasso checks.
  List<Offset> samples([int n = 24]) {
    if (elbow) {
      return [a, Offset(_turnX, a.dy), Offset(_turnX, b.dy), b];
    }
    if (curve == 0) return [a, b];
    final c = control;
    return [
      for (var i = 0; i <= n; i++)
        a * math.pow(1 - i / n, 2).toDouble() +
            c * (2 * (1 - i / n) * (i / n)) +
            b * math.pow(i / n, 2).toDouble(),
    ];
  }

  /// Which way the line leaves at [a] (pointing out of the line).
  Offset get startDirection => _out(a, elbow ? Offset(_turnX, a.dy) : control);

  /// Which way the line leaves at [b] (pointing out of the line).
  Offset get endDirection => _out(b, elbow ? Offset(_turnX, b.dy) : control);

  Offset _out(Offset end, Offset from) {
    var d = end - from;
    if (d.distance < 0.001) d = end == a ? a - b : b - a;
    if (d.distance < 0.001) return const Offset(1, 0);
    return d / d.distance;
  }

  /// Size of the tips.
  double get tipLength => math.max(12, width * 4);

  double get _pad => width / 2 + (startTip || endTip ? tipLength * 0.6 : 0);

  /// The area of the whole line with its tips, cuts or not.
  Rect get wholeBounds {
    var r = Rect.fromPoints(a, b);
    for (final p in samples()) {
      r = r.expandToInclude(Rect.fromPoints(p, p));
    }
    return r.inflate(_pad);
  }

  @override
  Rect get bounds =>
      cuts.isEmpty ? wholeBounds : _boundsOf(visibleSamples, _pad);

  List<Offset> get _allSamples =>
      _lineSamples[this] ??= densify(samples(), null, 2).$1;

  /// Points along the line, every 2 units, that are still there.
  List<Offset> get visibleSamples => cuts.isEmpty
      ? _allSamples
      : _lineVisible[this] ??= [
          for (final p in _allSamples)
            if (!_removed(cuts, p)) p,
        ];

  LineItem withCut(Cut cut) => withCuts([...cuts, cut]);

  LineItem withCuts(List<Cut> cuts) => LineItem(
    a: a,
    b: b,
    color: color,
    width: width,
    start: start,
    end: end,
    curve: curve,
    elbow: elbow,
    line: line,
    cuts: cuts,
  );

  /// A restyled copy.
  LineItem copyWith({
    Color? color,
    double? width,
    TipStyle? start,
    TipStyle? end,
    LineStyle? line,
  }) => LineItem(
    a: a,
    b: b,
    color: color ?? this.color,
    width: width ?? this.width,
    start: start ?? this.start,
    end: end ?? this.end,
    curve: curve,
    elbow: elbow,
    line: line ?? this.line,
    cuts: cuts,
  );

  @override
  bool touchedBy(Offset from, Offset to, double radius) {
    final reach = radius + width / 2;
    if (cuts.isNotEmpty) {
      for (final p in visibleSamples) {
        if (distanceToSegment(p, from, to) <= reach) return true;
      }
      return false;
    }
    final s = samples();
    for (var i = 1; i < s.length; i++) {
      if (segmentDistance(s[i - 1], s[i], from, to) <= reach) return true;
    }
    return false;
  }

  @override
  double shareInside(List<Offset> loop) {
    final pts = visibleSamples;
    if (pts.isEmpty) return 0;
    return pts.where((p) => pointInPolygon(p, loop)).length / pts.length;
  }

  @override
  LineItem transformed({
    Offset delta = Offset.zero,
    double scale = 1,
    Offset origin = Offset.zero,
  }) => LineItem(
    a: _map(a, delta, scale, origin),
    b: _map(b, delta, scale, origin),
    color: color,
    width: width * scale,
    start: start,
    end: end,
    curve: curve,
    elbow: elbow,
    line: line,
    cuts: [for (final c in cuts) c.transformed(delta, scale, origin)],
  );

  @override
  Map<String, dynamic> toJson() => {
    'type': 'line',
    'a': _offsetJson(a),
    'b': _offsetJson(b),
    'color': colorToJson(color),
    'width': _round(width, 100),
    if (start != TipStyle.none) 'start': start.name,
    if (end != TipStyle.none) 'end': end.name,
    if (curve != 0) 'curve': _round(curve, 1000),
    if (elbow) 'elbow': true,
    if (line != LineStyle.solid) 'line': line.name,
    if (cuts.isNotEmpty) 'cuts': [for (final c in cuts) c.toJson()],
  };

  factory LineItem.fromJson(Map<String, dynamic> json) {
    // Boards from 0.3.x: startTip / endTip were true for an arrow head.
    TipStyle tip(String key, String old) => json[key] != null
        ? _enumFrom(TipStyle.values, json[key], TipStyle.none)
        : (json[old] == true ? TipStyle.triangle : TipStyle.none);
    return LineItem(
      a: _offsetFrom(json['a']),
      b: _offsetFrom(json['b']),
      color: colorFromJson(json['color']),
      width: _num(json, 'width', min: 0),
      start: tip('start', 'startTip'),
      end: tip('end', 'endTip'),
      curve: json['curve'] is num ? (json['curve'] as num).toDouble() : 0,
      elbow: json['elbow'] == true,
      line: _enumFrom(LineStyle.values, json['line'], LineStyle.solid),
      cuts: _cutsFrom(json['cuts']),
    );
  }
}

// --- Text -------------------------------------------------------------------

/// How a text item looks (the concept's text bar: font, size, colour, B I U S).
@immutable
class TextItemStyle {
  const TextItemStyle({
    this.font = TextItemStyle.inter,
    this.size = 16,
    this.color = const Color(0xFF000000),
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.strike = false,
  });

  static const String inter = 'Inter';
  static const String system = 'System';

  /// Bundled for Arabic; anything else falls back to the device's fonts.
  static const List<String> fallback = ['Noto Sans Arabic'];

  final String font;
  final double size;
  final Color color;
  final bool bold, italic, underline, strike;

  TextItemStyle copyWith({
    String? font,
    double? size,
    Color? color,
    bool? bold,
    bool? italic,
    bool? underline,
    bool? strike,
  }) => TextItemStyle(
    font: font ?? this.font,
    size: size ?? this.size,
    color: color ?? this.color,
    bold: bold ?? this.bold,
    italic: italic ?? this.italic,
    underline: underline ?? this.underline,
    strike: strike ?? this.strike,
  );

  TextStyle toTextStyle({double scale = 1}) => TextStyle(
    fontFamily: font == system ? null : font,
    fontFamilyFallback: fallback,
    fontSize: size * scale,
    height: 1.25,
    color: color,
    fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
    fontStyle: italic ? FontStyle.italic : FontStyle.normal,
    decoration: TextDecoration.combine([
      if (underline) TextDecoration.underline,
      if (strike) TextDecoration.lineThrough,
    ]),
    decorationColor: color,
  );

  Map<String, dynamic> toJson() => {
    'font': font,
    'size': _round(size, 100),
    'color': colorToJson(color),
    if (bold) 'bold': true,
    if (italic) 'italic': true,
    if (underline) 'underline': true,
    if (strike) 'strike': true,
  };

  factory TextItemStyle.fromJson(Map<String, dynamic> json) => TextItemStyle(
    font: json['font'] is String ? json['font'] as String : inter,
    size: _num(json, 'size', min: 1),
    color: colorFromJson(json['color']),
    bold: json['bold'] == true,
    italic: json['italic'] == true,
    underline: json['underline'] == true,
    strike: json['strike'] == true,
  );
}

/// Right-to-left when the first letter is Arabic, Hebrew, Syriac, Thaana or N'Ko.
TextDirection textDirectionOf(String text) {
  for (final r in text.runes) {
    if ((r >= 0x0590 && r <= 0x08FF) ||
        (r >= 0xFB1D && r <= 0xFDFF) ||
        (r >= 0xFE70 && r <= 0xFEFF)) {
      return TextDirection.rtl;
    }
    if ((r >= 0x41 && r <= 0x5A) || (r >= 0x61 && r <= 0x7A) || r >= 0xC0) {
      return TextDirection.ltr;
    }
  }
  return TextDirection.ltr;
}

final Expando<TextPainter> _textLayouts = Expando('text layouts');

/// Typed text; [position] is the top-left corner (top-right for right-to-left text).
final class TextItem extends BoardItem {
  const TextItem({
    required this.position,
    required this.text,
    required this.style,
  });

  final Offset position;
  final String text;
  final TextItemStyle style;

  TextDirection get direction => textDirectionOf(text);

  /// Laid-out text, made once per item.
  TextPainter get layout => _textLayouts[this] ??= TextPainter(
    text: TextSpan(text: text.isEmpty ? ' ' : text, style: style.toTextStyle()),
    textDirection: direction,
    textAlign: direction == TextDirection.rtl
        ? TextAlign.right
        : TextAlign.left,
  )..layout();

  @override
  Rect get bounds {
    final size = layout.size;
    final left = direction == TextDirection.rtl
        ? position.dx - size.width
        : position.dx;
    return Rect.fromLTWH(left, position.dy, size.width, size.height);
  }

  @override
  TextItem transformed({
    Offset delta = Offset.zero,
    double scale = 1,
    Offset origin = Offset.zero,
  }) => TextItem(
    position: _map(position, delta, scale, origin),
    text: text,
    style: style.copyWith(size: style.size * scale),
  );

  TextItem copyWith({String? text, TextItemStyle? style}) => TextItem(
    position: position,
    text: text ?? this.text,
    style: style ?? this.style,
  );

  @override
  Map<String, dynamic> toJson() => {
    'type': 'text',
    'at': _offsetJson(position),
    'text': text,
    'style': style.toJson(),
  };

  factory TextItem.fromJson(Map<String, dynamic> json) {
    final text = json['text'], style = json['style'];
    if (text is! String || style is! Map) {
      throw FormatException('bad text: $json');
    }
    return TextItem(
      position: _offsetFrom(json['at']),
      text: text,
      style: TextItemStyle.fromJson(Map<String, dynamic>.from(style)),
    );
  }
}

// --- Sticky notes -------------------------------------------------------------

final class NoteItem extends BoardItem {
  const NoteItem({required this.rect, required this.text, required this.color});

  /// Sticky-note colours offered first (any colour can be picked).
  static const List<Color> colours = [
    Color(0xFFFFF59D), // yellow
    Color(0xFFFFCC80), // orange
    Color(0xFFF8BBD0), // pink
    Color(0xFFE1BEE7), // purple
    Color(0xFFB3E5FC), // blue
    Color(0xFFB2DFDB), // teal
    Color(0xFFC5E1A5), // green
    Color(0xFFECEFF1), // grey
  ];

  final Rect rect;
  final String text;
  final Color color;

  @override
  Rect get bounds => rect;

  @override
  NoteItem transformed({
    Offset delta = Offset.zero,
    double scale = 1,
    Offset origin = Offset.zero,
  }) => NoteItem(
    rect: _mapRect(rect, delta, scale, origin),
    text: text,
    color: color,
  );

  NoteItem copyWith({String? text, Color? color}) =>
      NoteItem(rect: rect, text: text ?? this.text, color: color ?? this.color);

  @override
  Map<String, dynamic> toJson() => {
    'type': 'note',
    'rect': _rectJson(rect),
    'text': text,
    'color': colorToJson(color),
  };

  factory NoteItem.fromJson(Map<String, dynamic> json) {
    final text = json['text'];
    if (text is! String) throw FormatException('bad note: $json');
    return NoteItem(
      rect: _rectFrom(json['rect']),
      text: text,
      color: colorFromJson(json['color']),
    );
  }
}

// --- Pictures ---------------------------------------------------------------

/// A picture; the file is kept in the app's data folder under [imageId].
final class ImageItem extends BoardItem {
  const ImageItem({required this.rect, required this.imageId});

  final Rect rect;
  final String imageId;

  @override
  Rect get bounds => rect;

  @override
  ImageItem transformed({
    Offset delta = Offset.zero,
    double scale = 1,
    Offset origin = Offset.zero,
  }) => ImageItem(rect: _mapRect(rect, delta, scale, origin), imageId: imageId);

  @override
  Map<String, dynamic> toJson() => {
    'type': 'image',
    'rect': _rectJson(rect),
    'image': imageId,
  };

  factory ImageItem.fromJson(Map<String, dynamic> json) {
    final id = json['image'];
    // Only plain file names: an item can never point outside the images folder.
    if (id is! String ||
        !RegExp(r'^[A-Za-z0-9_-]+\.(png|jpg|jpeg|gif|webp|bmp)$')
            .hasMatch(id)) {
      throw FormatException('bad image name: $id');
    }
    return ImageItem(rect: _rectFrom(json['rect']), imageId: id);
  }
}
