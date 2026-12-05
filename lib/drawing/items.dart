import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import 'geometry.dart';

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

String _colorJson(Color c) =>
    '#${c.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}';

Color _colorFrom(Object? v) {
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

// --- Shapes -----------------------------------------------------------------

/// Closed shapes from the shape panel (the lines and arrows there are [LineItem]s).
enum ShapeKind {
  rectangle('Rectangle'),
  diamond('Diamond'),
  ellipse('Circle'),
  parallelogram('Parallelogram'),
  triangle('Triangle'),
  star('Star'),
  heart('Heart'),
  cloud('Cloud'),
  blockArrow('Block arrow'),
  roundedRectangle('Rounded rectangle'),
  rightTriangle('Right triangle'),
  trapezoid('Trapezoid'),
  pentagon('Pentagon'),
  hexagon('Hexagon'),
  octagon('Octagon'),
  cross('Cross'),
  speechBubble('Speech bubble');

  const ShapeKind(this.label);

  final String label;
}

/// A shape drawn from corner [a] to corner [b].
final class ShapeItem extends BoardItem {
  const ShapeItem({
    required this.kind,
    required this.a,
    required this.b,
    required this.color,
    required this.width,
    this.filled = false,
  });

  final ShapeKind kind;
  final Offset a, b;
  final Color color;
  final double width;

  /// Filled with a light tint of [color] as well as outlined.
  final bool filled;

  Rect get rect => Rect.fromPoints(a, b);

  @override
  Rect get bounds => rect.inflate(width / 2);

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
    filled: filled,
  );

  @override
  Map<String, dynamic> toJson() => {
    'type': 'shape',
    'shape': kind.name,
    'a': _offsetJson(a),
    'b': _offsetJson(b),
    'color': _colorJson(color),
    'width': _round(width, 100),
    if (filled) 'filled': true,
  };

  factory ShapeItem.fromJson(Map<String, dynamic> json) {
    final kind = ShapeKind.values
        .where((k) => k.name == json['shape'])
        .firstOrNull;
    if (kind == null) throw FormatException('unknown shape: ${json['shape']}');
    return ShapeItem(
      kind: kind,
      a: _offsetFrom(json['a']),
      b: _offsetFrom(json['b']),
      color: _colorFrom(json['color']),
      width: _num(json, 'width', min: 0),
      filled: json['filled'] == true,
    );
  }
}

// --- Lines and arrows ---------------------------------------------------------

/// A straight or curved line from [a] to [b], with arrow heads at either end.
final class LineItem extends BoardItem {
  const LineItem({
    required this.a,
    required this.b,
    required this.color,
    required this.width,
    this.startTip = false,
    this.endTip = false,
    this.curve = 0,
  });

  final Offset a, b;
  final Color color;
  final double width;
  final bool startTip, endTip;

  /// How far the middle bends sideways, as a share of the length (0 = straight).
  final double curve;

  /// Control point of the quadratic curve (the midpoint when straight).
  Offset get control {
    final mid = Offset.lerp(a, b, 0.5)!;
    final d = b - a;
    return mid + Offset(-d.dy, d.dx) * curve;
  }

  /// Points along the line, for hit tests and lasso checks.
  List<Offset> samples([int n = 24]) {
    if (curve == 0) return [a, b];
    final c = control;
    return [
      for (var i = 0; i <= n; i++)
        a * math.pow(1 - i / n, 2).toDouble() +
            c * (2 * (1 - i / n) * (i / n)) +
            b * math.pow(i / n, 2).toDouble(),
    ];
  }

  /// Size of the arrow heads.
  double get tipLength => math.max(12, width * 4);

  @override
  Rect get bounds {
    var r = Rect.fromPoints(a, b);
    for (final p in samples()) {
      r = r.expandToInclude(Rect.fromPoints(p, p));
    }
    return r.inflate(width / 2 + (startTip || endTip ? tipLength / 2 : 0));
  }

  @override
  bool touchedBy(Offset from, Offset to, double radius) {
    final s = samples(), reach = radius + width / 2;
    for (var i = 1; i < s.length; i++) {
      if (segmentDistance(s[i - 1], s[i], from, to) <= reach) return true;
    }
    return false;
  }

  @override
  double shareInside(List<Offset> loop) {
    final (pts, _) = densify(samples(), null, 2);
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
    startTip: startTip,
    endTip: endTip,
    curve: curve,
  );

  @override
  Map<String, dynamic> toJson() => {
    'type': 'line',
    'a': _offsetJson(a),
    'b': _offsetJson(b),
    'color': _colorJson(color),
    'width': _round(width, 100),
    if (startTip) 'startTip': true,
    if (endTip) 'endTip': true,
    if (curve != 0) 'curve': _round(curve, 1000),
  };

  factory LineItem.fromJson(Map<String, dynamic> json) => LineItem(
    a: _offsetFrom(json['a']),
    b: _offsetFrom(json['b']),
    color: _colorFrom(json['color']),
    width: _num(json, 'width', min: 0),
    startTip: json['startTip'] == true,
    endTip: json['endTip'] == true,
    curve: json['curve'] is num ? (json['curve'] as num).toDouble() : 0,
  );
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
    'color': _colorJson(color),
    if (bold) 'bold': true,
    if (italic) 'italic': true,
    if (underline) 'underline': true,
    if (strike) 'strike': true,
  };

  factory TextItemStyle.fromJson(Map<String, dynamic> json) => TextItemStyle(
    font: json['font'] is String ? json['font'] as String : inter,
    size: _num(json, 'size', min: 1),
    color: _colorFrom(json['color']),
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

  static const List<Color> colours = [
    Color(0xFFFFF59D), // yellow
    Color(0xFFFFCC80), // orange
    Color(0xFFF8BBD0), // pink
    Color(0xFFB3E5FC), // blue
    Color(0xFFC5E1A5), // green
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
    'color': _colorJson(color),
  };

  factory NoteItem.fromJson(Map<String, dynamic> json) {
    final text = json['text'];
    if (text is! String) throw FormatException('bad note: $json');
    return NoteItem(
      rect: _rectFrom(json['rect']),
      text: text,
      color: _colorFrom(json['color']),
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
