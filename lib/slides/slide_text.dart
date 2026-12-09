import 'dart:math' as math;
import 'dart:ui';

import 'slide_model.dart';

/// EMU in a point.
const double _emuPerPt = 12700;

/// Which bundled font draws a PowerPoint font: Calibri (the usual body font)
/// gets [calibri], everything else Inter; Arabic, which neither has, falls back
/// to Noto Sans Arabic.
class FontChoice {
  const FontChoice({this.calibri = 'Carlito'});

  /// The family drawn for Calibri: Carlito, bundled with the app, is made to
  /// the same widths, so lines wrap as in PowerPoint.
  final String calibri;

  String family(String font) => switch (font.toLowerCase()) {
    'calibri' || 'calibri light' => calibri,
    _ => 'Inter',
  };

  static const fallback = ['Noto Sans Arabic'];
}

/// Draws [body] in [box] (slide units), where one unit is [px] device pixels.
/// Text is laid out in device pixels, so it is sharp at any zoom.
void paintText(Canvas c, TextBody body, Rect box, double px, FontChoice fonts) {
  final laid = _layoutBody(body, box, px, fonts);
  if (laid == null) return;
  c
    ..save()
    ..translate(laid.inner.left, laid.inner.top)
    ..scale(1 / px);
  for (final (item, y) in laid.paragraphs) {
    item.paint(c, y);
  }
  c.restore();
}

/// Where the linked text of [body] lies when drawn in [box] (EMU): a box
/// round each line of each linked run, with its link.
List<(Rect, SlideLink)> linkBoxes(
  TextBody body,
  Rect box,
  FontChoice fonts, {
  double px = 1 / 9525, // about 96 pixels to the inch
}) {
  final out = <(Rect, SlideLink)>[];
  if (!body.paragraphs.any((p) => p.runs.any((r) => r.link != null))) {
    return out;
  }
  final laid = _layoutBody(body, box, px, fonts);
  if (laid == null) return out;
  for (final (i, (item, y)) in laid.paragraphs.indexed) {
    final text = item.text;
    if (text == null) continue;
    var start = 0;
    for (final run in body.paragraphs[i].runs) {
      final end = start + run.text.length;
      final link = run.link;
      if (link != null && end > start) {
        for (final b in text.getBoxesForRange(start, end)) {
          out.add((
            Rect.fromLTRB(
              laid.inner.left + (item.x + b.left) / px,
              laid.inner.top + (y + b.top) / px,
              laid.inner.left + (item.x + b.right) / px,
              laid.inner.top + (y + b.bottom) / px,
            ),
            link,
          ));
        }
      }
      start = end;
    }
  }
  return out;
}

/// [body]'s paragraphs laid out for [box] (EMU) at [px] device pixels per
/// EMU: each with where it starts down the text area (device px), and the
/// text area itself (EMU). Null when the box has no room.
({Rect inner, List<(_Laid, double)> paragraphs})? _layoutBody(
  TextBody body,
  Rect box,
  double px,
  FontChoice fonts,
) {
  final p = body.props;
  final (l, t, r, b) = p.insetsEmu;
  final inner = Rect.fromLTRB(
    box.left + l,
    box.top + t,
    box.right - r,
    box.bottom - b,
  );
  if (inner.width <= 0) return null;
  final width = inner.width * px;
  final laid = <_Laid>[];
  var total = 0.0;
  for (final para in body.paragraphs) {
    final item = _layout(para, p, width, px, fonts, first: laid.isEmpty);
    laid.add(item);
    total += item.before + item.height + item.after;
  }
  final room = inner.height * px;
  var y = switch (p.anchor) {
    TextAnchor.top => 0.0,
    TextAnchor.middle => (room - total) / 2,
    TextAnchor.bottom => room - total,
  };
  final placed = <(_Laid, double)>[];
  for (final item in laid) {
    y += item.before;
    placed.add((item, y));
    y += item.height + item.after;
  }
  return (inner: inner, paragraphs: placed);
}

/// One paragraph laid out: its text, its bullet, the space around it.
class _Laid {
  _Laid({
    required this.text,
    required this.x,
    required this.height,
    required this.before,
    required this.after,
    this.bullet,
    this.indent = 0,
    this.rtl = false,
  });

  final Paragraph? text;
  final double x, height, before, after;
  final Paragraph? bullet;

  /// How far (device px) the bullet starts before the text: the first-line
  /// indent, negative for a hanging bullet.
  final double indent;
  final bool rtl;

  void paint(Canvas c, double y) {
    final t = text;
    if (t != null) c.drawParagraph(t, Offset(x, y));
    final b = bullet;
    if (b == null || t == null) return;
    final lines = t.computeLineMetrics(), own = b.computeLineMetrics();
    if (lines.isEmpty || own.isEmpty) return;
    final line = lines.first;
    // Beside the first line, wherever its alignment put it, on the side
    // the paragraph starts from; on the same baseline.
    final bx = rtl
        ? x + line.left + line.width - indent - b.longestLine
        : x + line.left + indent;
    c.drawParagraph(b, Offset(bx, y + line.baseline - own.first.baseline));
  }
}

_Laid _layout(
  TextParagraph para,
  BodyProps body,
  double width,
  double px,
  FontChoice fonts, {
  required bool first,
}) {
  final scale = body.fontScale;
  double sizePx(double pt) => pt * _emuPerPt * px * scale;
  final firstSize = para.runs.isEmpty ? para.endSizePt : para.runs.first.sizePt;
  final lineHeight =
      switch (para.lineSpacing) {
        SpacingPercent(:final fraction) => 1.2 * fraction,
        SpacingPoints(:final points) =>
          points * _emuPerPt * px / math.max(1, sizePx(firstSize)),
        null => 1.2,
      } *
      (1 - body.lineSpaceReduction);
  double space(Spacing? s) => switch (s) {
    SpacingPercent(:final fraction) => fraction * 1.2 * sizePx(firstSize),
    SpacingPoints(:final points) => points * _emuPerPt * px,
    null => 0,
  };
  final before = first ? 0.0 : space(para.spaceBefore);
  final after = space(para.spaceAfter);
  if (para.runs.isEmpty) {
    return _Laid(
      text: null,
      x: 0,
      height: sizePx(para.endSizePt) * lineHeight,
      before: before,
      after: after,
    );
  }

  final marL = para.marginLeftEmu * px;
  final indent = para.indentEmu * px;
  // Without a bullet, a first-line indent moves the whole paragraph. The
  // margin is on the side the paragraph starts from.
  final margin = para.bullet == null ? math.max(0.0, marL + indent) : marL;
  final left = para.rtl ? 0.0 : margin;
  final direction = para.rtl ? TextDirection.rtl : TextDirection.ltr;
  // For right-to-left paragraphs "left" is where they start: the right.
  final align = para.rtl && para.align == TextAlign.left
      ? TextAlign.right
      : para.align;
  final builder = ParagraphBuilder(
    ParagraphStyle(textAlign: align, textDirection: direction),
  );
  for (final run in para.runs) {
    builder
      ..pushStyle(_style(run, sizePx(run.sizePt), lineHeight, fonts))
      ..addText(run.text)
      ..pop();
  }
  final text = builder.build()
    ..layout(
      ParagraphConstraints(
        width: body.wrap ? math.max(1, width - margin) : double.infinity,
      ),
    );

  Paragraph? bullet;
  final b = para.bullet;
  if (b != null) {
    final run = para.runs.first;
    final label = switch (b) {
      CharBullet(:final char) => char,
      NumberBullet(:final scheme, :final number) => numberLabel(scheme, number),
    };
    final style = _style(
      TextRun(
        text: label,
        sizePt: run.sizePt * b.sizePercent,
        color: b.color ?? run.color,
        font: b.font ?? run.font,
        bold: b is NumberBullet && run.bold,
      ),
      sizePx(run.sizePt * b.sizePercent),
      lineHeight,
      fonts,
    );
    bullet =
        (ParagraphBuilder(ParagraphStyle(textDirection: TextDirection.ltr))
              ..pushStyle(style)
              ..addText(label))
            .build()
          ..layout(const ParagraphConstraints(width: double.infinity));
  }
  return _Laid(
    text: text,
    x: left,
    height: text.height,
    before: before,
    after: after,
    bullet: bullet,
    indent: indent,
    rtl: para.rtl,
  );
}

TextStyle _style(
  TextRun run,
  double sizePx,
  double lineHeight,
  FontChoice fonts,
) => TextStyle(
  color: run.color,
  fontSize: math.max(0.5, sizePx),
  height: lineHeight,
  fontFamily: fonts.family(run.font),
  fontFamilyFallback: FontChoice.fallback,
  fontWeight: run.bold ? FontWeight.bold : FontWeight.normal,
  fontStyle: run.italic ? FontStyle.italic : FontStyle.normal,
  decoration: TextDecoration.combine([
    if (run.underline) TextDecoration.underline,
    if (run.strike) TextDecoration.lineThrough,
  ]),
  decorationColor: run.color,
);

/// A list number as DrawingML's [scheme] writes it (`arabicPeriod` → "3.",
/// `alphaLcParenR` → "c)", `romanUcPeriod` → "III."...).
String numberLabel(String scheme, int n) {
  final m = RegExp(r'^(arabic|alphaLc|alphaUc|romanLc|romanUc)(.*)$')
      .firstMatch(scheme);
  final kind = m?.group(1) ?? 'arabic', form = m?.group(2) ?? 'Period';
  final digits = switch (kind) {
    'alphaLc' => _alpha(n),
    'alphaUc' => _alpha(n).toUpperCase(),
    'romanLc' => _roman(n).toLowerCase(),
    'romanUc' => _roman(n),
    _ => '$n',
  };
  return switch (form) {
    'ParenR' => '$digits)',
    'ParenBoth' => '($digits)',
    'Plain' => digits,
    'Minus' => '- $digits -',
    _ => '$digits.',
  };
}

String _alpha(int n) {
  var out = '';
  for (var v = math.max(1, n); v > 0; v = (v - 1) ~/ 26) {
    out = String.fromCharCode(97 + (v - 1) % 26) + out;
  }
  return out;
}

String _roman(int n) {
  const values = [1000, 900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1];
  const signs = [
    'M',
    'CM',
    'D',
    'CD',
    'C',
    'XC',
    'L',
    'XL',
    'X',
    'IX',
    'V',
    'IV',
    'I',
  ];
  var v = math.max(1, n), out = '';
  for (var i = 0; i < values.length; i++) {
    while (v >= values[i]) {
      out += signs[i];
      v -= values[i];
    }
  }
  return out;
}

/// A short grey label centred in [rect] (slide units), 12 device pixels tall.
void paintLabel(Canvas c, String label, Rect rect, double px) {
  final width = rect.width * px;
  if (width < 8) return;
  final builder =
      ParagraphBuilder(
          ParagraphStyle(textAlign: TextAlign.center, fontFamily: 'Inter'),
        )
        ..pushStyle(TextStyle(color: const Color(0xFF616161), fontSize: 12))
        ..addText(label);
  final paragraph = builder.build()..layout(ParagraphConstraints(width: width));
  c
    ..save()
    ..translate(rect.left, rect.top)
    ..scale(1 / px)
    ..drawParagraph(
      paragraph,
      Offset(0, (rect.height * px - paragraph.height) / 2),
    )
    ..restore();
}
