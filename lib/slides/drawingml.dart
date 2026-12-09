import 'dart:ui' show Color, Rect;

import 'package:xml/xml.dart';

import 'ooxml.dart';
import 'slide_model.dart';
import 'theme.dart';

/// What reading a slide's DrawingML needs: colours, the theme's format
/// styles, and a way to keep a picture (returning its key).
class DrawingContext {
  const DrawingContext({
    required this.colours,
    required this.formats,
    required this.keepImage,
    this.groupFill,
    this.readLink = _noLink,
  });

  static SlideLink? _noLink(XmlElement? click) => null;

  final ColorContext colours;

  /// The theme's `a:fmtScheme` (fill, line and background styles).
  final XmlElement? formats;

  /// Keeps the picture [rel] of the part being read; its key, or null.
  final String? Function(String? rel) keepImage;

  /// What `a:grpFill` means here: the fill of the group around.
  final Fill? groupFill;

  /// What an `a:hlinkClick` of the part being read does, if Boarded can do it.
  final SlideLink? Function(XmlElement? click) readLink;

  DrawingContext copyWith({
    ColorContext? colours,
    Fill? groupFill,
    String? Function(String? rel)? keepImage,
    SlideLink? Function(XmlElement? click)? readLink,
  }) => DrawingContext(
    colours: colours ?? this.colours,
    formats: formats,
    keepImage: keepImage ?? this.keepImage,
    groupFill: groupFill ?? this.groupFill,
    readLink: readLink ?? this.readLink,
  );
}

const _fillKinds = {
  'noFill',
  'solidFill',
  'gradFill',
  'blipFill',
  'pattFill',
  'grpFill',
};

/// The fill among [props]'s children, or null when it sets none.
Fill? readFill(XmlElement? props, DrawingContext ctx) {
  for (final c in props?.childElements ?? const <XmlElement>[]) {
    if (_fillKinds.contains(c.name.local)) return fillOf(c, ctx);
  }
  return null;
}

/// The fill [e] (one of `a:noFill`, `a:solidFill`...) describes.
Fill fillOf(XmlElement e, DrawingContext ctx) {
  switch (e.name.local) {
    case 'solidFill':
      final c = colourChild(e);
      final colour = c == null ? null : resolveColor(c, ctx.colours);
      return colour == null ? const NoFill() : SolidFill(colour);
    case 'gradFill':
      final stops = <(double, Color)>[
        for (final gs in childrenNamed(child(e, 'gsLst'), 'gs'))
          if (colourChild(gs) case final c?)
            if (resolveColor(c, ctx.colours) case final colour?)
              (intAttr(gs, 'pos', 0) / 100000, colour),
      ]..sort((a, b) => a.$1.compareTo(b.$1));
      if (stops.isEmpty) return const NoFill();
      final lin = child(e, 'lin');
      return GradientFill(
        stops,
        angle: intAttr(lin, 'ang', 0) / 60000,
        radial: lin == null && child(e, 'path') != null,
      );
    case 'blipFill':
      final key = ctx.keepImage(relAttr(child(e, 'blip'), 'embed'));
      if (key == null) return const NoFill();
      return PictureFill(
        key,
        crop: cropOf(child(e, 'srcRect')),
        tile: child(e, 'tile') != null,
      );
    case 'pattFill':
      // A pattern is drawn as its foreground colour.
      final c = colourChild(child(e, 'fgClr'));
      final colour = c == null ? null : resolveColor(c, ctx.colours);
      return colour == null ? const NoFill() : SolidFill(colour);
    case 'grpFill':
      return ctx.groupFill ?? const NoFill();
    default:
      return const NoFill();
  }
}

/// A picture's crop (`a:srcRect`, in 1000ths of a percent from each side) as
/// fractions; null when nothing is cut.
Rect? cropOf(XmlElement? src) {
  if (src == null) return null;
  double side(String name) => intAttr(src, name, 0) / 100000;
  final (l, t, r, b) = (side('l'), side('t'), side('r'), side('b'));
  if (l == 0 && t == 0 && r == 0 && b == 0) return null;
  return Rect.fromLTRB(l, t, 1 - r, 1 - b);
}

/// The outline [ln] describes, over [base] (what a style or a placeholder
/// gives): only what [ln] sets changes.
Outline? readOutline(XmlElement? ln, DrawingContext ctx, Outline? base) {
  if (ln == null) return base;
  var o = base ?? const Outline(fill: NoFill());
  if (attr(ln, 'w') case final w?) {
    o = o.copyWith(widthEmu: double.tryParse(w) ?? o.widthEmu);
  }
  for (final c in ln.childElements) {
    if (_fillKinds.contains(c.name.local)) o = o.copyWith(fill: fillOf(c, ctx));
  }
  if (attr(child(ln, 'prstDash'), 'val') case final d?) {
    o = o.copyWith(
      dash: DashStyle.values.where((v) => v.name == d).firstOrNull,
    );
  }
  for (final (name, head) in [('headEnd', true), ('tailEnd', false)]) {
    final end = child(ln, name);
    if (end == null) continue;
    final kind = LineEnd.values
        .where((v) => v.name == attr(end, 'type'))
        .firstOrNull;
    double size(String a) => switch (attr(end, a)) {
      'sm' => 2,
      'lg' => 5,
      _ => 3,
    };
    final s = (size('w'), size('len'));
    o = head
        ? o.copyWith(head: kind ?? LineEnd.none, headSize: s)
        : o.copyWith(tail: kind ?? LineEnd.none, tailSize: s);
  }
  if (attr(ln, 'cap') case final cap?) {
    o = o.copyWith(
      cap: switch (cap) {
        'rnd' => LineCap.round,
        'sq' => LineCap.square,
        _ => LineCap.flat,
      },
    );
  }
  return o;
}

/// The theme's style number [idx] of [list] (`fillStyleLst`, `lnStyleLst`,
/// `bgFillStyleLst`), counted from 1.
XmlElement? themeStyle(DrawingContext ctx, String list, int idx) {
  final styles = child(ctx.formats, list)?.childElements.toList();
  if (styles == null || idx < 1 || idx > styles.length) return null;
  return styles[idx - 1];
}

/// The colour a style reference (`a:fillRef`, `a:lnRef`, `a:bgRef`) brings.
ColorContext refColours(XmlElement ref, DrawingContext ctx) {
  final c = colourChild(ref);
  return ctx.colours.withPlaceholder(
    c == null ? null : resolveColor(c, ctx.colours),
  );
}

/// The fill a `a:fillRef` or `p:bgRef` stands for.
Fill? refFill(XmlElement? ref, DrawingContext ctx) {
  if (ref == null) return null;
  final idx = intAttr(ref, 'idx', 0);
  if (idx == 0) return const NoFill();
  final style = idx >= 1000
      ? themeStyle(ctx, 'bgFillStyleLst', idx - 1000)
      : themeStyle(ctx, 'fillStyleLst', idx);
  if (style == null) return null;
  return fillOf(style, ctx.copyWith(colours: refColours(ref, ctx)));
}

/// The outline a `a:lnRef` stands for.
Outline? refOutline(XmlElement? ref, DrawingContext ctx) {
  if (ref == null) return null;
  final idx = intAttr(ref, 'idx', 0);
  if (idx == 0) return null;
  return readOutline(
    themeStyle(ctx, 'lnStyleLst', idx),
    ctx.copyWith(colours: refColours(ref, ctx)),
    null,
  );
}

/// An element's place: box (EMU), rotation (degrees) and mirroring, from an
/// `a:xfrm` (or `p:xfrm`); with the child space for groups.
typedef Placement = ({
  Rect box,
  double rotation,
  bool flipH,
  bool flipV,
  Rect? childBox,
});

Placement? placementOf(XmlElement? xfrm) {
  if (xfrm == null) return null;
  final off = child(xfrm, 'off'), ext = child(xfrm, 'ext');
  if (off == null || ext == null) return null;
  Rect rect(XmlElement? o, XmlElement? e) => Rect.fromLTWH(
    intAttr(o, 'x', 0).toDouble(),
    intAttr(o, 'y', 0).toDouble(),
    intAttr(e, 'cx', 0).toDouble(),
    intAttr(e, 'cy', 0).toDouble(),
  );
  final chOff = child(xfrm, 'chOff'), chExt = child(xfrm, 'chExt');
  return (
    box: rect(off, ext),
    rotation: intAttr(xfrm, 'rot', 0) / 60000,
    flipH: boolAttr(xfrm, 'flipH', false),
    flipV: boolAttr(xfrm, 'flipV', false),
    childBox: chOff == null || chExt == null ? null : rect(chOff, chExt),
  );
}

/// The geometry in [props] (`a:prstGeom` or `a:custGeom`), if any.
Geometry? geometryOf(XmlElement? props) {
  final preset = child(props, 'prstGeom');
  if (preset != null) {
    return PresetGeometry(attr(preset, 'prst') ?? 'rect', {
      for (final gd in childrenNamed(child(preset, 'avLst'), 'gd'))
        ?attr(gd, 'name'): ?_value(attr(gd, 'fmla')),
    });
  }
  final custom = child(props, 'custGeom');
  if (custom != null) return CustomGeometry(shapeDefinitionOf(custom));
  return null;
}

double? _value(String? formula) {
  final parts = formula?.trim().split(RegExp(r'\s+'));
  if (parts == null || parts.length != 2 || parts[0] != 'val') return null;
  return double.tryParse(parts[1]);
}

/// A shape definition (`a:custGeom`, or a preset's definition): adjust
/// values, guides and paths.
ShapeDefinition shapeDefinitionOf(XmlElement e) {
  List<ShapeGuide> guides(String list) => [
    for (final gd in childrenNamed(child(e, list), 'gd'))
      ShapeGuide(attr(gd, 'name') ?? '', attr(gd, 'fmla') ?? 'val 0'),
  ];
  (String, String) point(XmlElement? pt) =>
      (attr(pt, 'x') ?? '0', attr(pt, 'y') ?? '0');
  return ShapeDefinition(
    adjust: guides('avLst'),
    guides: guides('gdLst'),
    paths: [
      for (final path in childrenNamed(child(e, 'pathLst'), 'path'))
        GeometryPath(
          w: double.tryParse(attr(path, 'w') ?? ''),
          h: double.tryParse(attr(path, 'h') ?? ''),
          fill:
              PathFill.values
                  .where((f) => f.name == (attr(path, 'fill') ?? 'norm'))
                  .firstOrNull ??
              PathFill.norm,
          stroke: boolAttr(path, 'stroke', true),
          commands: [
            for (final c in path.childElements)
              switch (c.name.local) {
                'moveTo' => () {
                  final (x, y) = point(child(c, 'pt'));
                  return MoveTo(x, y);
                }(),
                'lnTo' => () {
                  final (x, y) = point(child(c, 'pt'));
                  return LineTo(x, y);
                }(),
                'arcTo' => ArcTo(
                  attr(c, 'wR') ?? '0',
                  attr(c, 'hR') ?? '0',
                  attr(c, 'stAng') ?? '0',
                  attr(c, 'swAng') ?? '0',
                ),
                'quadBezTo' => () {
                  final pts = childrenNamed(c, 'pt').map(point).toList();
                  if (pts.length < 2) return const ClosePath();
                  return QuadTo(pts[0].$1, pts[0].$2, pts[1].$1, pts[1].$2);
                }(),
                'cubicBezTo' => () {
                  final pts = childrenNamed(c, 'pt').map(point).toList();
                  if (pts.length < 3) return const ClosePath();
                  return CubicTo(
                    pts[0].$1,
                    pts[0].$2,
                    pts[1].$1,
                    pts[1].$2,
                    pts[2].$1,
                    pts[2].$2,
                  );
                }(),
                _ => const ClosePath(),
              },
          ],
        ),
    ],
  );
}
