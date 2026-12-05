import 'dart:math' as math;
import 'dart:ui' show Color, Offset, Rect;

import 'package:flutter/foundation.dart';

enum StrokeKind { pen, highlighter }

/// One line drawn with the pen or the highlighter, in page coordinates.
/// Immutable: erasers and undo replace strokes instead of changing them.
@immutable
class Stroke {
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

  /// Compact JSON: points rounded to 0.1 px, pressure to 0.01, left out when absent.
  Map<String, dynamic> toJson() => {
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

num _round(double v, int k) {
  final r = (v * k).round() / k;
  return r == r.roundToDouble() ? r.toInt() : r;
}
