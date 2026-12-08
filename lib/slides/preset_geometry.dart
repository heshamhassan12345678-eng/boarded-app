import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'preset_shapes.g.dart';
import 'slide_model.dart';

// DrawingML shapes from their definitions: adjust values and guides worked
// out with the 17 formula operators, then paths built from them. One engine
// draws all 187 presets and any shape's own paths (`a:custGeom`).

Map<String, ShapeDefinition>? _presets;

Map<String, ShapeDefinition> get _all => _presets ??= {
  for (final MapEntry(:key, :value)
      in (jsonDecode(presetShapesJson) as Map<String, dynamic>).entries)
    key: _definitionFromJson(value as Map<String, dynamic>),
};

/// The names of DrawingML's preset shapes.
Set<String> get presetNames => _all.keys.toSet();

/// The definition of preset [name], if there is one.
ShapeDefinition? presetDefinition(String name) => _all[name];

ShapeDefinition _definitionFromJson(Map<String, dynamic> j) {
  List<ShapeGuide> guides(String key) => [
    for (final g in j[key] as List)
      ShapeGuide((g as List)[0] as String, g[1] as String),
  ];
  return ShapeDefinition(
    adjust: guides('av'),
    guides: guides('gd'),
    paths: [
      for (final p in (j['p'] as List).cast<Map<String, dynamic>>())
        GeometryPath(
          w: (p['w'] as num?)?.toDouble(),
          h: (p['h'] as num?)?.toDouble(),
          fill: PathFill.values.byName((p['f'] as String?) ?? 'norm'),
          stroke: p['s'] != 0,
          commands: [
            for (final c in (p['c'] as List).cast<List>())
              switch (c[0] as String) {
                'M' => MoveTo(c[1] as String, c[2] as String),
                'L' => LineTo(c[1] as String, c[2] as String),
                'A' => ArcTo(
                  c[1] as String,
                  c[2] as String,
                  c[3] as String,
                  c[4] as String,
                ),
                'Q' => QuadTo(
                  c[1] as String,
                  c[2] as String,
                  c[3] as String,
                  c[4] as String,
                ),
                'C' => CubicTo(
                  c[1] as String,
                  c[2] as String,
                  c[3] as String,
                  c[4] as String,
                  c[5] as String,
                  c[6] as String,
                ),
                _ => const ClosePath(),
              },
          ],
        ),
    ],
  );
}

/// The paths of [g] at [size]: each with whether it is filled, stroked, and
/// how its fill is shaded.
List<(Path, bool, bool, PathFill)> geometryPaths(Geometry g, Size size) {
  final def = switch (g) {
    PresetGeometry(:final name) => presetDefinition(name) ?? _rect,
    CustomGeometry(:final definition) => definition,
  };
  final adjust = g is PresetGeometry ? g.adjust : const <String, double>{};
  final values = _Guides(size);
  for (final a in def.adjust) {
    values.set(a.name, adjust[a.name] ?? values.formula(a.formula));
  }
  for (final gd in def.guides) {
    values.set(gd.name, values.formula(gd.formula));
  }
  return [
    for (final p in def.paths)
      (_build(p, values, size), p.fill != PathFill.none, p.stroke, p.fill),
  ];
}

/// All of [g]'s paths as one (for hit tests and clipping).
Path geometryPath(Geometry g, Size size) {
  final out = Path();
  for (final (p, _, _, _) in geometryPaths(g, size)) {
    out.addPath(p, Offset.zero);
  }
  return out;
}

const _rect = ShapeDefinition(
  paths: [
    GeometryPath(
      commands: [
        MoveTo('l', 't'),
        LineTo('r', 't'),
        LineTo('r', 'b'),
        LineTo('l', 'b'),
        ClosePath(),
      ],
    ),
  ],
);

/// Guide values by name, with DrawingML's built-in ones.
class _Guides {
  _Guides(Size size) : w = size.width, h = size.height;

  final double w, h;
  final Map<String, double> _set = {};

  void set(String name, double v) => _set[name] = v.isFinite ? v : 0;

  /// [token] as a number: a literal, a guide, or a built-in name.
  double value(String token) {
    final n = double.tryParse(token);
    if (n != null) return n;
    final known = _set[token];
    if (known != null) return known;
    final ss = math.min(w, h), ls = math.max(w, h);
    switch (token) {
      case 'w' || 'r':
        return w;
      case 'h' || 'b':
        return h;
      case 'l' || 't':
        return 0;
      case 'hc':
        return w / 2;
      case 'vc':
        return h / 2;
      case 'ss':
        return ss;
      case 'ls':
        return ls;
      case 'cd2':
        return 10800000;
      case 'cd4':
        return 5400000;
      case 'cd8':
        return 2700000;
      case '3cd4':
        return 16200000;
      case '3cd8':
        return 8100000;
      case '5cd8':
        return 13500000;
      case '7cd8':
        return 18900000;
    }
    final m = RegExp(r'^(wd|hd|ssd)(\d+)$').firstMatch(token);
    if (m != null) {
      final d = double.parse(m.group(2)!);
      return switch (m.group(1)) {
            'wd' => w,
            'hd' => h,
            _ => ss,
          } /
          d;
    }
    return 0;
  }

  /// A formula's value (`*/ w adj 100000`...).
  double formula(String f) {
    final t = f.trim().split(RegExp(r'\s+'));
    double v(int i) => i < t.length ? value(t[i]) : 0;
    double angle(double a) => a / 60000 * math.pi / 180;
    final x = v(1), y = v(2), z = v(3);
    return switch (t[0]) {
      '*/' => z == 0 ? 0 : x * y / z,
      '+-' => x + y - z,
      '+/' => z == 0 ? 0 : (x + y) / z,
      '?:' => x > 0 ? y : z,
      'abs' => x.abs(),
      'at2' => math.atan2(y, x) * 180 / math.pi * 60000,
      'cat2' => x * math.cos(math.atan2(z, y)),
      'cos' => x * math.cos(angle(y)),
      'max' => math.max(x, y),
      'min' => math.min(x, y),
      'mod' => math.sqrt(x * x + y * y + z * z),
      'pin' => y < x ? x : (y > z ? z : y),
      'sat2' => x * math.sin(math.atan2(z, y)),
      'sin' => x * math.sin(angle(y)),
      'sqrt' => math.sqrt(math.max(0, x)),
      'tan' => x * math.tan(angle(y)),
      'val' => x,
      _ => 0,
    };
  }
}

Path _build(GeometryPath p, _Guides g, Size size) {
  // A path with its own size scales its numbers onto the shape.
  final sx = p.w == null || p.w == 0 ? 1.0 : size.width / p.w!;
  final sy = p.h == null || p.h == 0 ? 1.0 : size.height / p.h!;
  Offset pt(String x, String y) => Offset(g.value(x) * sx, g.value(y) * sy);
  final path = Path();
  var current = Offset.zero, start = Offset.zero;
  for (final c in p.commands) {
    switch (c) {
      case MoveTo(:final x, :final y):
        current = start = pt(x, y);
        path.moveTo(current.dx, current.dy);
      case LineTo(:final x, :final y):
        current = pt(x, y);
        path.lineTo(current.dx, current.dy);
      case QuadTo(:final x1, :final y1, :final x, :final y):
        final c1 = pt(x1, y1);
        current = pt(x, y);
        path.quadraticBezierTo(c1.dx, c1.dy, current.dx, current.dy);
      case CubicTo(
        :final x1,
        :final y1,
        :final x2,
        :final y2,
        :final x,
        :final y,
      ):
        final c1 = pt(x1, y1), c2 = pt(x2, y2);
        current = pt(x, y);
        path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, current.dx, current.dy);
      case ArcTo(:final wR, :final hR, :final stAng, :final swAng):
        current = _arc(
          path,
          current,
          g.value(wR) * sx,
          g.value(hR) * sy,
          g.value(stAng) / 60000,
          g.value(swAng) / 60000,
        );
      case ClosePath():
        path.close();
        current = start;
    }
  }
  return path;
}

/// An arc of the ellipse with radii [rx], [ry] that passes through [from] at
/// the (seen) angle [startDeg], swept by [sweepDeg] degrees; returns its end.
Offset _arc(
  Path path,
  Offset from,
  double rx,
  double ry,
  double startDeg,
  double sweepDeg,
) {
  if (rx <= 0 || ry <= 0 || sweepDeg == 0) {
    return from;
  }
  // DrawingML gives the angle as seen; the ellipse's own parameter differs
  // when it is not a circle.
  double param(double deg) {
    final a = deg * math.pi / 180;
    return math.atan2(rx * math.sin(a), ry * math.cos(a));
  }

  final t1 = param(startDeg);
  var sweep = param(startDeg + sweepDeg) - t1;
  if (sweepDeg.abs() >= 360) {
    sweep = sweepDeg.sign * 2 * math.pi;
  } else if (sweepDeg > 0 && sweep <= 0) {
    sweep += 2 * math.pi;
  } else if (sweepDeg < 0 && sweep >= 0) {
    sweep -= 2 * math.pi;
  }
  final centre = from - Offset(rx * math.cos(t1), ry * math.sin(t1));
  final oval = Rect.fromCenter(center: centre, width: 2 * rx, height: 2 * ry);
  if (sweep.abs() >= 2 * math.pi - 1e-9) {
    // A whole turn ends where it starts, which draws nothing: two halves.
    path
      ..arcTo(oval, t1, sweep / 2, false)
      ..arcTo(oval, t1 + sweep / 2, sweep / 2, false);
  } else {
    path.arcTo(oval, t1, sweep, false);
  }
  final t2 = t1 + sweep;
  return centre + Offset(rx * math.cos(t2), ry * math.sin(t2));
}
