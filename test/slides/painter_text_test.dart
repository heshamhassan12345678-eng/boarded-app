import 'dart:ui' as ui;

import 'package:boarded/slides/slide_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'slide_pixels.dart';

const inch = 914400.0;

/// The box around everything not white (left, top, right, bottom), or null.
ui.Rect? ink(Drawn d, {ui.Rect? within}) {
  final area =
      within ??
      ui.Rect.fromLTWH(
        0,
        0,
        d.image.width.toDouble(),
        d.image.height.toDouble(),
      );
  double? l, t, r, b;
  for (var y = area.top; y < area.bottom; y++) {
    for (var x = area.left; x < area.right; x++) {
      final c = d.at(x, y);
      if (c.r + c.g + c.b < 2.4) {
        l = l == null || x < l ? x : l;
        r = r == null || x > r ? x : r;
        t ??= y;
        b = y;
      }
    }
  }
  return l == null ? null : ui.Rect.fromLTRB(l, t!, r! + 1, b! + 1);
}

ShapeElement textBox(
  ui.Rect box,
  List<TextParagraph> paragraphs, {
  BodyProps props = const BodyProps(),
}) => ShapeElement(
  box: box,
  geometry: const PresetGeometry('rect'),
  text: TextBody(props: props, paragraphs: paragraphs),
);

TextParagraph para(
  String text, {
  ui.TextAlign align = ui.TextAlign.left,
  double size = 24,
  bool rtl = false,
  Bullet? bullet,
  double marL = 0,
  double indent = 0,
}) => TextParagraph(
  align: align,
  rtl: rtl,
  bullet: bullet,
  marginLeftEmu: marL,
  indentEmu: indent,
  runs: [TextRun(text: text, sizePt: size)],
);

void main() {
  // A 10 x 2 inch box on a 10 x 7.5 inch slide drawn 960 px wide: 96 px/inch.
  Deck slide(List<SlideElement> e) => Deck(
    size: const ui.Size(10 * inch, 7.5 * inch),
    slides: [SlideModel(elements: e)],
    images: const {},
  );
  const box = ui.Rect.fromLTWH(0, 0, 10 * inch, 2 * inch);

  test('centred text is centred in its box', () async {
    final d = await draw(
      slide([
        textBox(box, [para('Title', align: ui.TextAlign.center)]),
      ]),
      width: 960,
    );
    final i = ink(d, within: const ui.Rect.fromLTWH(0, 0, 960, 192))!;
    expect(i.center.dx, closeTo(480, 2));
  });

  test('anchored at the bottom, the text sits in the bottom third', () async {
    final d = await draw(
      slide([
        textBox(box, [
          para('Low'),
        ], props: const BodyProps(anchor: TextAnchor.bottom)),
      ]),
      width: 960,
    );
    final i = ink(d, within: const ui.Rect.fromLTWH(0, 0, 960, 192))!;
    expect(i.top, greaterThan(192 * 2 / 3));
    expect(i.bottom, lessThanOrEqualTo(192));
  });

  test('a bullet hangs left of its text', () async {
    final d = await draw(
      slide([
        textBox(box, [
          para(
            'Item',
            bullet: const CharBullet('•'),
            marL: 0.5 * inch,
            indent: -0.5 * inch,
          ),
        ]),
      ]),
      width: 960,
    );
    // Text from marL (0.5 in = 48 px, plus the 0.1 in inset).
    final bullet = ink(d, within: const ui.Rect.fromLTWH(0, 0, 50, 192));
    final text = ink(d, within: const ui.Rect.fromLTWH(55, 0, 900, 192))!;
    expect(bullet, isNotNull);
    expect(bullet!.right, lessThan(text.left));
    expect(text.left, closeTo(48 + 9.6, 3));
  });

  test('a centred paragraph keeps its bullet just before its text', () async {
    final d = await draw(
      slide([
        textBox(box, [
          para(
            'Middle',
            align: ui.TextAlign.center,
            bullet: const CharBullet('•'),
            marL: 0.5 * inch,
            indent: -0.5 * inch,
          ),
        ]),
      ]),
      width: 960,
    );
    final all = ink(d, within: const ui.Rect.fromLTWH(0, 0, 960, 192))!;
    // Bullet and text together sit around the middle, not from the left.
    expect(all.left, greaterThan(300));
  });

  test('right to left: the bullet is on the right of its text', () async {
    final d = await draw(
      slide([
        textBox(box, [
          para(
            'Abcd',
            rtl: true,
            bullet: const CharBullet('•'),
            marL: 0.5 * inch,
            indent: -0.5 * inch,
          ),
        ]),
      ]),
      width: 960,
    );
    // The bullet in the last half inch (from 960 - 9.6 - 48 px).
    final bullet = ink(d, within: const ui.Rect.fromLTWH(900, 0, 60, 192));
    expect(bullet, isNotNull);
    final text = ink(d, within: const ui.Rect.fromLTWH(0, 0, 895, 192))!;
    expect(text.right, lessThan(bullet!.left));
  });

  test('right to left: the text starts at the right, like right-aligned '
      'text', () async {
    Future<ui.Rect> inkOf(TextParagraph p) async => ink(
      await draw(
        slide([
          textBox(box, [p]),
        ]),
        width: 960,
      ),
      within: const ui.Rect.fromLTWH(0, 0, 960, 192),
    )!;
    final rtl = await inkOf(para('Abcd', rtl: true));
    final right = await inkOf(para('Abcd', align: ui.TextAlign.right));
    expect(rtl.right, closeTo(right.right, 1));
    expect(rtl.left, closeTo(right.left, 1));
    expect(rtl.right, greaterThan(940), reason: 'at the right inset (950)');
  });

  test('shrunk to fit: half the font scale, half as tall', () async {
    Future<double> height(double scale) async {
      final d = await draw(
        slide([
          textBox(box, [para('Tall')], props: BodyProps(fontScale: scale)),
        ]),
        width: 960,
      );
      return ink(d, within: const ui.Rect.fromLTWH(0, 0, 960, 192))!.height;
    }

    final whole = await height(1), half = await height(0.5);
    expect(half / whole, closeTo(0.5, 0.1));
  });

  test('numbered lists count', () async {
    // Each number is its own glyph run before the text: three numbers, three
    // lines, the numbers left of the text.
    final d = await draw(
      slide([
        textBox(box, [
          for (var i = 0; i < 3; i++)
            para(
              'Line',
              size: 14,
              bullet: NumberBullet('arabicPeriod', number: i + 1),
              marL: 0.5 * inch,
              indent: -0.5 * inch,
            ),
        ]),
      ]),
      width: 960,
    );
    final numbers = ink(d, within: const ui.Rect.fromLTWH(0, 0, 50, 192))!;
    expect(numbers.height, greaterThan(40), reason: 'three lines of numbers');
  });

  test('a table: cells filled, header in its colour, text inside', () async {
    final table = TableElement(
      box: const ui.Rect.fromLTWH(inch, inch, 6 * inch, 2 * inch),
      columnsEmu: const [3 * inch, 3 * inch],
      rowsEmu: const [inch, inch],
      cells: [
        for (var r = 0; r < 2; r++)
          for (var c = 0; c < 2; c++)
            TableCell(
              row: r,
              column: c,
              fill: SolidFill(
                r == 0
                    ? const ui.Color(0xFF4F81BD)
                    : const ui.Color(0xFFD0D8E8),
              ),
              top: const Outline(
                widthEmu: 12700,
                fill: SolidFill(ui.Color(0xFFFFFFFF)),
              ),
              text: TextBody(paragraphs: [para('$r$c', size: 12)]),
            ),
      ],
    );
    final d = await draw(slide([table]), width: 960);
    // Header row: 1-2 inch down (96-192 px), from x 96.
    expect(near(d.at(380, 180), 0xFF4F81BD), isTrue);
    expect(near(d.at(380, 280), 0xFFD0D8E8), isTrue);
    // Each cell's text in its top left corner.
    expect(ink(d, within: const ui.Rect.fromLTWH(96, 96, 80, 40)), isNotNull);
    expect(ink(d, within: const ui.Rect.fromLTWH(384, 192, 80, 40)), isNotNull);
  });
}
