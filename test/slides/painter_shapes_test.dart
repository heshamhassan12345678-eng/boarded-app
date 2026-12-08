import 'dart:io';
import 'dart:ui' as ui;

import 'package:boarded/slides/pptx_parser.dart';
import 'package:boarded/slides/slide_images.dart';
import 'package:boarded/slides/slide_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'slide_pixels.dart';

const inch = 914400.0;

ShapeElement box(
  ui.Rect r, {
  Fill fill = const SolidFill(ui.Color(0xFFFF0000)),
  String shape = 'rect',
  double rotation = 0,
  bool flipH = false,
  Outline? outline,
}) => ShapeElement(
  box: r,
  geometry: PresetGeometry(shape),
  fill: fill,
  rotation: rotation,
  flipH: flipH,
  outline: outline,
);

void main() {
  test('a red square where it is, white around it', () async {
    final d = await draw(one([box(const ui.Rect.fromLTWH(0, 0, inch, inch))]));
    expect(near(d.at(50, 50), 0xFFFF0000), isTrue);
    expect(near(d.at(150, 150), 0xFFFFFFFF), isTrue);
    expect((d.image.width, d.image.height), (200, 200));
  });

  test('the background', () async {
    final d = await draw(
      one([], background: const SolidFill(ui.Color(0xFF003366))),
    );
    expect(near(d.at(100, 100), 0xFF003366), isTrue);
  });

  test('turned 90°, a wide box stands up', () async {
    // 1.6 x 0.4 inch in the middle, turned a quarter.
    final r = ui.Rect.fromCenter(
      center: const ui.Offset(inch, inch),
      width: 1.6 * inch,
      height: 0.4 * inch,
    );
    final d = await draw(one([box(r, rotation: 90)]));
    expect(near(d.at(100, 30), 0xFFFF0000), isTrue, reason: 'above the middle');
    expect(near(d.at(30, 100), 0xFFFFFFFF), isTrue, reason: 'beside it');
  });

  test('flipped, an arrow points the other way', () async {
    final r = const ui.Rect.fromLTWH(0.2 * inch, 0.5 * inch, 1.6 * inch, inch);
    final right = await draw(one([box(r, shape: 'rightArrow')]));
    final left = await draw(one([box(r, shape: 'rightArrow', flipH: true)]));
    // The box is x 20..180, y 50..150 px: shaft y 75..125, the head 50 px
    // long at the end it points to. (140, 70) and (60, 70) are above the
    // shaft, inside a head only on that side.
    expect(near(right.at(140, 70), 0xFFFF0000), isTrue);
    expect(near(right.at(60, 70), 0xFFFFFFFF), isTrue);
    expect(near(left.at(140, 70), 0xFFFFFFFF), isTrue);
    expect(near(left.at(60, 70), 0xFFFF0000), isTrue);
  });

  test('a gradient at 0° runs from its first colour to its last', () async {
    final d = await draw(
      one([
        box(
          const ui.Rect.fromLTWH(0, 0, 2 * inch, 2 * inch),
          fill: const GradientFill([
            (0, ui.Color(0xFFFFFFFF)),
            (1, ui.Color(0xFF0000FF)),
          ]),
        ),
      ]),
    );
    expect(near(d.at(2, 100), 0xFFFFFFFF, tolerance: 20), isTrue);
    expect(near(d.at(197, 100), 0xFF0000FF, tolerance: 20), isTrue);
  });

  test('an outline, dashed: ink on the edge, gaps along it', () async {
    final d = await draw(
      one([
        box(
          const ui.Rect.fromLTWH(0.5 * inch, 0.5 * inch, inch, inch),
          fill: const NoFill(),
          outline: const Outline(
            widthEmu: 0.04 * inch,
            fill: SolidFill(ui.Color(0xFF000000)),
            dash: DashStyle.dash,
          ),
        ),
      ]),
    );
    final row = [for (var x = 52; x < 148; x++) d.at(x.toDouble(), 50)];
    expect(row.where((c) => near(c, 0xFF000000, tolerance: 60)), isNotEmpty);
    expect(row.where((c) => near(c, 0xFFFFFFFF, tolerance: 60)), isNotEmpty);
    expect(near(d.at(100, 100), 0xFFFFFFFF), isTrue, reason: 'not filled');
  });

  test('a cropped picture shows the part kept', () async {
    final png = await quadrants(40, 40, [
      0xFFFF0000,
      0xFF00FF00,
      0xFF0000FF,
      0xFFFFFF00,
    ]);
    final d = await draw(
      one(
        [
          const PictureElement(
            box: ui.Rect.fromLTWH(0, 0, 2 * inch, 2 * inch),
            image: 'p.png',
            crop: ui.Rect.fromLTRB(0.5, 0, 1, 0.5), // the green quarter
          ),
        ],
        images: {'p.png': png},
      ),
    );
    expect(near(d.at(100, 100), 0xFF00FF00), isTrue);
  });

  test('something that cannot be drawn is a grey box', () async {
    final d = await draw(
      one([
        const MissingElement(
          box: ui.Rect.fromLTWH(0, 0, 2 * inch, 2 * inch),
          label: 'Chart',
        ),
      ]),
    );
    final c = d.at(20, 20);
    expect(near(c, 0xFFFFFFFF, tolerance: 4), isFalse);
    expect((c.r - c.g).abs() < 0.02 && (c.g - c.b).abs() < 0.02, isTrue);
  });

  test(
    'pictures are decoded no bigger than they are drawn (twice at most)',
    () async {
      final deck = parsePptx(
        File('test/slides/data/pictures.pptx').readAsBytesSync(),
      );
      final big = deck.slides.single.elements.cast<PictureElement>().last;
      final asked = <int>[];
      final images = SlideImages(
        decode: (bytes, width) async {
          asked.add(width);
          return SlideImages.decodeAt(bytes, width);
        },
      );
      // The 5000 x 4000 photo is 2286000 EMU wide: drawn 300 px.
      final pxPerEmu = 300 / big.box.width;
      await images.prepare(deck, 0, pxPerEmu);
      expect(asked, isNotEmpty);
      expect(asked.reduce((a, b) => a > b ? a : b), lessThanOrEqualTo(2 * 400));
      final decoded = images.of(big.image)!;
      expect(decoded.width, lessThanOrEqualTo(600));
      expect(decoded.width, greaterThanOrEqualTo(300));
      images.dispose();
    },
  );
}
