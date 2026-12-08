import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:xml/xml.dart';

import 'ooxml.dart';

/// What colour names mean on one slide: the theme's twelve colours, the
/// master's (or an override's) map from bg1/tx1/bg2/tx2 to them, and the
/// colour a style reference stands for (`phClr`).
class ColorContext {
  const ColorContext({
    required this.scheme,
    required this.map,
    this.placeholder,
  });

  final Map<String, Color> scheme;
  final Map<String, String> map;
  final Color? placeholder;

  ColorContext withPlaceholder(Color? colour) =>
      ColorContext(scheme: scheme, map: map, placeholder: colour);

  ColorContext withMap(Map<String, String> other) => ColorContext(
    scheme: scheme,
    map: {...map, ...other},
    placeholder: placeholder,
  );
}

/// The theme's twelve colours, from its `a:clrScheme`.
Map<String, Color> themeColours(XmlElement? theme) {
  final scheme = at(theme, ['themeElements', 'clrScheme']);
  final base = ColorContext(scheme: const {}, map: const {});
  return {
    for (final slot in scheme?.childElements ?? const <XmlElement>[])
      if (slot.childElements.firstOrNull case final c?)
        slot.name.local: ?resolveColor(c, base),
  };
}

/// The map from bg1/tx1/bg2/tx2 (and the accents) to theme colours, from a
/// `p:clrMap` or `a:overrideClrMapping`.
Map<String, String> colourMap(XmlElement? e) => {
  for (final a in e?.attributes ?? const <XmlAttribute>[])
    if (a.name.prefix == null) a.name.local: a.value,
};

/// The colour element among [e]'s children (`a:srgbClr`, `a:schemeClr`...).
XmlElement? colourChild(XmlElement? e) {
  for (final c in e?.childElements ?? const <XmlElement>[]) {
    if (_kinds.contains(c.name.local)) return c;
  }
  return null;
}

const _kinds = {
  'srgbClr',
  'schemeClr',
  'sysClr',
  'prstClr',
  'hslClr',
  'scrgbClr',
};

/// The colour [e] describes, its modifiers applied in order; null when [e]
/// is not a colour or names one this slide does not have.
Color? resolveColor(XmlElement e, ColorContext ctx) {
  final base = switch (e.name.local) {
    'srgbClr' => _hex(attr(e, 'val')),
    'sysClr' =>
      _hex(attr(e, 'lastClr')) ??
          (attr(e, 'val') == 'window'
              ? const Color(0xFFFFFFFF)
              : const Color(0xFF000000)),
    'prstClr' => _preset[attr(e, 'val')] ?? const Color(0xFF000000),
    'hslClr' => _Hsl(
      intAttr(e, 'hue', 0) / 60000 / 360,
      intAttr(e, 'sat', 0) / 100000,
      intAttr(e, 'lum', 0) / 100000,
    ).toColor(1),
    'scrgbClr' => Color.from(
      alpha: 1,
      red: _toSrgb(intAttr(e, 'r', 0) / 100000),
      green: _toSrgb(intAttr(e, 'g', 0) / 100000),
      blue: _toSrgb(intAttr(e, 'b', 0) / 100000),
    ),
    'schemeClr' => _scheme(attr(e, 'val'), ctx),
    _ => null,
  };
  if (base == null) return null;
  return _modify(base, e.childElements);
}

/// The theme colour [name] (`tx1`, `accent2`...) means here.
Color? schemeColour(String name, ColorContext ctx) => _scheme(name, ctx);

Color? _scheme(String? name, ColorContext ctx) {
  if (name == null) return null;
  if (name == 'phClr') return ctx.placeholder;
  final slot = switch (name) {
    'bg1' || 'tx1' || 'bg2' || 'tx2' => ctx.map[name] ?? _defaultMap[name]!,
    _ => name,
  };
  return ctx.scheme[slot];
}

const _defaultMap = {'bg1': 'lt1', 'tx1': 'dk1', 'bg2': 'lt2', 'tx2': 'dk2'};

Color? _hex(String? v) {
  if (v == null || v.length != 6) return null;
  final n = int.tryParse(v, radix: 16);
  return n == null ? null : Color(0xFF000000 | n);
}

// Gamma as LibreOffice uses it for tint, shade and scRGB (the reference
// pictures come from LibreOffice; PowerPoint is close).
double _toLinear(double c) => math.pow(c, 2.3).toDouble();
double _toSrgb(double c) => math.pow(c.clamp(0.0, 1.0), 1 / 2.3).toDouble();

Color _modify(Color c, Iterable<XmlElement> modifiers) {
  var r = c.r, g = c.g, b = c.b, alpha = c.a;
  for (final m in modifiers) {
    final v = intAttr(m, 'val', 100000) / 100000;
    switch (m.name.local) {
      case 'alpha':
        alpha = v;
      case 'alphaMod':
        alpha *= v;
      case 'alphaOff':
        alpha += v;
      case 'lumMod' || 'lumOff' || 'satMod' || 'satOff' || 'hueMod' || 'hueOff':
        final hsl = _Hsl.of(r, g, b);
        var (h, s, l) = (hsl.h, hsl.s, hsl.l);
        switch (m.name.local) {
          case 'lumMod':
            l *= v;
          case 'lumOff':
            l += v;
          case 'satMod':
            s *= v;
          case 'satOff':
            s += v;
          case 'hueMod':
            h = (h * v) % 1;
          case 'hueOff':
            h = (h + intAttr(m, 'val', 0) / 60000 / 360) % 1;
        }
        final out = _Hsl(h, s.clamp(0.0, 1.0), l.clamp(0.0, 1.0));
        (r, g, b) = out.rgb;
      case 'shade':
        (r, g, b) = (
          _toSrgb(_toLinear(r) * v),
          _toSrgb(_toLinear(g) * v),
          _toSrgb(_toLinear(b) * v),
        );
      case 'tint':
        double tint(double c) => _toSrgb(1 - (1 - _toLinear(c)) * v);
        (r, g, b) = (tint(r), tint(g), tint(b));
      case 'comp':
        final hsl = _Hsl.of(r, g, b);
        (r, g, b) = _Hsl((hsl.h + 0.5) % 1, hsl.s, hsl.l).rgb;
      case 'inv':
        (r, g, b) = (1 - r, 1 - g, 1 - b);
      case 'gray':
        final y = 0.299 * r + 0.587 * g + 0.114 * b;
        (r, g, b) = (y, y, y);
    }
  }
  return Color.from(
    alpha: alpha.clamp(0.0, 1.0),
    red: r.clamp(0.0, 1.0),
    green: g.clamp(0.0, 1.0),
    blue: b.clamp(0.0, 1.0),
  );
}

/// Hue (0..1), saturation and lightness.
class _Hsl {
  const _Hsl(this.h, this.s, this.l);

  factory _Hsl.of(double r, double g, double b) {
    final hi = math.max(r, math.max(g, b)), lo = math.min(r, math.min(g, b));
    final l = (hi + lo) / 2;
    final d = hi - lo;
    if (d == 0) return _Hsl(0, 0, l);
    final s = l > 0.5 ? d / (2 - hi - lo) : d / (hi + lo);
    final double h;
    if (hi == r) {
      h = ((g - b) / d + (g < b ? 6 : 0)) / 6;
    } else if (hi == g) {
      h = ((b - r) / d + 2) / 6;
    } else {
      h = ((r - g) / d + 4) / 6;
    }
    return _Hsl(h, s, l);
  }

  final double h, s, l;

  (double, double, double) get rgb {
    if (s == 0) return (l, l, l);
    final q = l < 0.5 ? l * (1 + s) : l + s - l * s;
    final p = 2 * l - q;
    double hue(double t) {
      t = t % 1;
      if (t < 1 / 6) return p + (q - p) * 6 * t;
      if (t < 1 / 2) return q;
      if (t < 2 / 3) return p + (q - p) * (2 / 3 - t) * 6;
      return p;
    }

    return (hue(h + 1 / 3), hue(h), hue(h - 1 / 3));
  }

  Color toColor(double alpha) {
    final (r, g, b) = rgb;
    return Color.from(alpha: alpha, red: r, green: g, blue: b);
  }
}

/// DrawingML's preset colour names most often seen (the rest are black).
const _preset = {
  'black': Color(0xFF000000),
  'white': Color(0xFFFFFFFF),
  'red': Color(0xFFFF0000),
  'green': Color(0xFF008000),
  'lime': Color(0xFF00FF00),
  'blue': Color(0xFF0000FF),
  'yellow': Color(0xFFFFFF00),
  'cyan': Color(0xFF00FFFF),
  'magenta': Color(0xFFFF00FF),
  'orange': Color(0xFFFFA500),
  'purple': Color(0xFF800080),
  'gray': Color(0xFF808080),
  'grey': Color(0xFF808080),
  'silver': Color(0xFFC0C0C0),
  'navy': Color(0xFF000080),
  'maroon': Color(0xFF800000),
  'olive': Color(0xFF808000),
  'teal': Color(0xFF008080),
  'brown': Color(0xFFA52A2A),
  'pink': Color(0xFFFFC0CB),
  'gold': Color(0xFFFFD700),
  'darkBlue': Color(0xFF00008B),
  'darkRed': Color(0xFF8B0000),
  'darkGreen': Color(0xFF006400),
  'darkGray': Color(0xFFA9A9A9),
  'ltGray': Color(0xFFD3D3D3),
  'lightGray': Color(0xFFD3D3D3),
};
