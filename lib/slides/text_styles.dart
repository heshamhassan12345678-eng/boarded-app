import 'dart:ui' show Color, TextAlign;

import 'package:xml/xml.dart';

import 'drawingml.dart';
import 'ooxml.dart';
import 'slide_model.dart';
import 'theme.dart';

/// The theme's fonts: headings (major) and body (minor), for Latin text and
/// for complex scripts such as Arabic.
class ThemeFonts {
  const ThemeFonts({
    this.majorLatin = 'Calibri',
    this.minorLatin = 'Calibri',
    this.majorComplex,
    this.minorComplex,
  });

  factory ThemeFonts.of(XmlElement? theme) {
    final scheme = at(theme, ['themeElements', 'fontScheme']);
    String? latin(String which) {
      final t = attr(at(scheme, [which, 'latin']), 'typeface');
      return t == null || t.isEmpty ? null : t;
    }

    String? complex(String which) {
      final font = child(scheme, which);
      final cs = attr(child(font, 'cs'), 'typeface');
      if (cs != null && cs.isNotEmpty) return cs;
      // An empty complex-script font: the theme's font for Arabic.
      for (final f in childrenNamed(font, 'font')) {
        if (attr(f, 'script') == 'Arab') return attr(f, 'typeface');
      }
      return null;
    }

    return ThemeFonts(
      majorLatin: latin('majorFont') ?? 'Calibri',
      minorLatin: latin('minorFont') ?? 'Calibri',
      majorComplex: complex('majorFont'),
      minorComplex: complex('minorFont'),
    );
  }

  final String majorLatin, minorLatin;
  final String? majorComplex, minorComplex;

  /// A typeface as written: `+mj-lt`, `+mn-cs`... resolved; others as they are.
  String? resolve(String? typeface) => switch (typeface) {
    null || '' => null,
    '+mj-lt' || '+mj-ea' => majorLatin,
    '+mn-lt' || '+mn-ea' => minorLatin,
    '+mj-cs' => majorComplex,
    '+mn-cs' => minorComplex,
    _ => typeface,
  };
}

/// Where a shape's text takes what it does not set itself from, most
/// specific first: the bodies of the placeholders it follows (layout, then
/// master), list styles (theirs, then the master's text style for its kind,
/// then the presentation's default), and its style's font reference.
class TextSources {
  const TextSources({
    this.bodies = const [],
    this.lists = const [],
    this.fontRef,
  });

  final List<XmlElement> bodies;
  final List<XmlElement> lists;
  final XmlElement? fontRef;
}

/// The text of [txBody], or null when it has none to show.
TextBody? readText(
  XmlElement? txBody,
  TextSources from,
  DrawingContext ctx,
  ThemeFonts fonts,
) {
  if (txBody == null) return null;
  final ownList = child(txBody, 'lstStyle');
  // Every list style, most specific first.
  final lists = [
    ?ownList,
    ...from.bodies.map((b) => child(b, 'lstStyle')).nonNulls,
    ...from.lists,
  ];
  final paragraphs = <TextParagraph>[];
  final counters = <int, int>{};
  var any = false;
  for (final p in childrenNamed(txBody, 'p')) {
    final pPr = child(p, 'pPr');
    final level = intAttr(pPr, 'lvl', 0).clamp(0, 8);
    final levelProps = [
      ?pPr,
      for (final l in lists) ?child(l, 'lvl${level + 1}pPr'),
    ];
    final para = _paragraph(p, level, levelProps, ownList, from, ctx, fonts);
    // Numbers count up through a list; a shallower paragraph starts the
    // deeper lists again, a plain one at the same level its own.
    counters.removeWhere((l, _) => l > level);
    var bullet = para.bullet;
    if (bullet is NumberBullet) {
      final n = (counters[level] ?? bullet.startAt - 1) + 1;
      counters[level] = n;
      bullet = NumberBullet(
        bullet.scheme,
        startAt: bullet.startAt,
        number: n,
        font: bullet.font,
        color: bullet.color,
        sizePercent: bullet.sizePercent,
      );
    } else {
      counters.remove(level);
    }
    if (para.runs.any((r) => r.text.trim().isNotEmpty)) any = true;
    paragraphs.add(
      TextParagraph(
        align: para.align,
        level: level,
        marginLeftEmu: para.marginLeftEmu,
        indentEmu: para.indentEmu,
        lineSpacing: para.lineSpacing,
        spaceBefore: para.spaceBefore,
        spaceAfter: para.spaceAfter,
        rtl: para.rtl,
        bullet: para.runs.isEmpty ? null : bullet,
        runs: para.runs,
        endSizePt: para.endSizePt,
      ),
    );
  }
  if (!any) return null;
  return TextBody(props: _bodyProps(txBody, from), paragraphs: paragraphs);
}

BodyProps _bodyProps(XmlElement txBody, TextSources from) {
  final props = [
    ?child(txBody, 'bodyPr'),
    for (final b in from.bodies) ?child(b, 'bodyPr'),
  ];
  String? first(String name) =>
      props.map((p) => attr(p, name)).nonNulls.firstOrNull;
  double inset(String name, double orElse) =>
      double.tryParse(first(name) ?? '') ?? orElse;
  final fit = child(child(txBody, 'bodyPr'), 'normAutofit');
  return BodyProps(
    insetsEmu: (
      inset('lIns', 91440),
      inset('tIns', 45720),
      inset('rIns', 91440),
      inset('bIns', 45720),
    ),
    anchor: switch (first('anchor')) {
      'ctr' => TextAnchor.middle,
      'b' => TextAnchor.bottom,
      _ => TextAnchor.top,
    },
    wrap: first('wrap') != 'none',
    fontScale: intAttr(fit, 'fontScale', 100000) / 100000,
    lineSpaceReduction: intAttr(fit, 'lnSpcReduction', 0) / 100000,
  );
}

TextParagraph _paragraph(
  XmlElement p,
  int level,
  List<XmlElement> levelProps,
  XmlElement? ownList,
  TextSources from,
  DrawingContext ctx,
  ThemeFonts fonts,
) {
  String? a(String name) =>
      levelProps.map((e) => attr(e, name)).nonNulls.firstOrNull;
  XmlElement? c(String name) =>
      levelProps.map((e) => child(e, name)).nonNulls.firstOrNull;
  Spacing? spacing(String name) {
    final s = c(name);
    final pct = child(s, 'spcPct'), pts = child(s, 'spcPts');
    if (pct != null) {
      return SpacingPercent(intAttr(pct, 'val', 100000) / 100000);
    }
    if (pts != null) return SpacingPoints(intAttr(pts, 'val', 0) / 100);
    return null;
  }

  // The run properties of this level, most specific first (after a run's own).
  final defaults = [for (final e in levelProps) ?child(e, 'defRPr')];
  final ownDefaults = [
    ?child(child(p, 'pPr'), 'defRPr'),
    ?child(child(ownList, 'lvl${level + 1}pPr'), 'defRPr'),
  ];

  TextRun run(XmlElement? rPr, String text) =>
      _run(rPr, text, ownDefaults, defaults, from.fontRef, ctx, fonts);

  final runs = <TextRun>[];
  for (final e in p.childElements) {
    switch (e.name.local) {
      case 'r' || 'fld':
        final t = child(e, 't')?.innerText ?? '';
        if (t.isNotEmpty) runs.add(run(child(e, 'rPr'), t));
      case 'br':
        runs.add(run(child(e, 'rPr'), '\n'));
    }
  }
  final end = run(child(p, 'endParaRPr'), '');

  Bullet? bullet;
  final kind = levelProps
      .expand((e) => e.childElements)
      .where(
        (e) => const {
          'buNone',
          'buChar',
          'buAutoNum',
          'buBlip',
        }.contains(e.name.local),
      )
      .firstOrNull;
  if (kind != null && kind.name.local != 'buNone') {
    final colour = colourChild(c('buClr'));
    final font = fonts.resolve(attr(c('buFont'), 'typeface'));
    final size = intAttr(c('buSzPct'), 'val', 100000) / 100000;
    final resolved = colour == null ? null : resolveColor(colour, ctx.colours);
    bullet = kind.name.local == 'buAutoNum'
        ? NumberBullet(
            attr(kind, 'type') ?? 'arabicPeriod',
            startAt: intAttr(kind, 'startAt', 1),
            font: font,
            color: resolved,
            sizePercent: size,
          )
        : CharBullet(
            kind.name.local == 'buChar' ? (attr(kind, 'char') ?? '•') : '•',
            font: font,
            color: resolved,
            sizePercent: size,
          );
  }

  return TextParagraph(
    align: switch (a('algn')) {
      'ctr' => TextAlign.center,
      'r' => TextAlign.right,
      'just' || 'justLow' || 'dist' || 'thaiDist' => TextAlign.justify,
      _ => TextAlign.left,
    },
    level: level,
    marginLeftEmu: double.tryParse(a('marL') ?? '') ?? 0,
    indentEmu: double.tryParse(a('indent') ?? '') ?? 0,
    lineSpacing: spacing('lnSpc'),
    spaceBefore: spacing('spcBef'),
    spaceAfter: spacing('spcAft'),
    rtl: boolAttr(
      levelProps.where((e) => attr(e, 'rtl') != null).firstOrNull,
      'rtl',
      false,
    ),
    bullet: bullet,
    runs: runs,
    endSizePt: end.sizePt,
  );
}

TextRun _run(
  XmlElement? rPr,
  String text,
  List<XmlElement> ownDefaults,
  List<XmlElement> defaults,
  XmlElement? fontRef,
  DrawingContext ctx,
  ThemeFonts fonts,
) {
  // The run, its own shape's defaults, then the inherited ones.
  final chain = [?rPr, ...ownDefaults, ...defaults];
  String? a(String name) =>
      chain.map((e) => attr(e, name)).nonNulls.firstOrNull;
  String? typeface(String which) => fonts.resolve(
    chain.map((e) => attr(child(e, which), 'typeface')).nonNulls.firstOrNull,
  );

  // Colour: the run's or its shape's own, then the style's font colour, then
  // the inherited styles'.
  Color? colourIn(Iterable<XmlElement> list) {
    for (final e in list) {
      final fill = child(e, 'solidFill');
      if (fill != null) {
        final c = colourChild(fill);
        if (c != null) return resolveColor(c, ctx.colours);
      }
    }
    return null;
  }

  final refColour = colourChild(fontRef);
  final colour =
      colourIn([?rPr, ...ownDefaults]) ??
      (refColour == null ? null : resolveColor(refColour, ctx.colours)) ??
      colourIn(defaults) ??
      schemeColour('tx1', ctx.colours) ??
      const Color(0xFF000000);
  final latin =
      typeface('latin') ??
      fonts.resolve(attr(fontRef, 'idx') == 'major' ? '+mj-lt' : null) ??
      fonts.minorLatin;
  final u = a('u');
  final strike = a('strike');
  return TextRun(
    text: text,
    sizePt: (int.tryParse(a('sz') ?? '') ?? 1800) / 100,
    bold: boolAttr(
      chain.where((e) => attr(e, 'b') != null).firstOrNull,
      'b',
      false,
    ),
    italic: boolAttr(
      chain.where((e) => attr(e, 'i') != null).firstOrNull,
      'i',
      false,
    ),
    underline: u != null && u != 'none',
    strike: strike != null && strike != 'noStrike',
    color: colour,
    font: latin,
    complexFont: typeface('cs') ?? fonts.minorComplex,
    baseline: (int.tryParse(a('baseline') ?? '') ?? 0) / 100000,
    link: ctx.readLink(child(rPr, 'hlinkClick')),
  );
}
