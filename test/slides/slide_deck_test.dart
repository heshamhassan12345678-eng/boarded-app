import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:boarded/document/document_source.dart';
import 'package:boarded/slides/pptx_package.dart';
import 'package:boarded/slides/slide_deck.dart';
import 'package:boarded/slides/slide_images.dart';
import 'package:boarded/slides/slide_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'slide_pixels.dart' show quadrants;

Future<Uint8List> read(String path) => File(path).readAsBytes();

Future<SlideDeck> open(String name) =>
    SlideDeck.open('test/slides/data/$name.pptx');

Future<ByteData> pixels(ui.Image i) async =>
    (await i.toByteData(format: ui.ImageByteFormat.rawRgba))!;

int pixel(ByteData d, int width, int x, int y) =>
    d.getUint32((y * width + x) * 4);

void main() {
  test(
    'a slide is a page: sizes in points, drawn at the width asked',
    () async {
      final deck = await open('sizes-4x3');
      expect(deck.pageSizes, [
        const ui.Size(720, 540),
        const ui.Size(720, 540),
      ]);
      final image = await deck.renderPage(0, 400);
      expect((image.width, image.height), (400, 300));
      await deck.dispose();
    },
  );

  test('a part of a slide is that part of the whole', () async {
    final deck = await open('theme');
    final whole = await deck.renderPage(0, 800);
    final right = await deck.renderPage(
      0,
      800,
      part: const ui.Rect.fromLTRB(0.5, 0, 1, 1),
    );
    expect(right.width, 400);
    expect(right.height, whole.height);
    final a = await pixels(whole), b = await pixels(right);
    for (final (x, y) in [(10, 10), (100, 200), (300, 120), (399, 449)]) {
      expect(
        pixel(b, 400, x, y),
        pixel(a, 800, x + 400, y),
        reason: '($x, $y)',
      );
    }
    await deck.dispose();
  });

  test('a protected file cannot be opened, and says why', () async {
    await expectLater(
      SlideDeck.open(
        'locked.pptx',
        read: (_) async => Uint8List.fromList([
          0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1, //
          ...List.filled(504, 0),
        ]),
      ),
      throwsA(isA<SlideFileException>()),
    );
  });

  test('openDocument opens a PowerPoint as slides', () async {
    final dir = await Directory.systemTemp.createTemp('slides');
    addTearDown(() => dir.delete(recursive: true));
    final copy = await File('test/slides/data/text.pptx')
        .copy('${dir.path}/Lesson 1.PPTX');
    final source = await openDocument(copy.path);
    expect(source, isA<SlideDeck>());
    expect(source.pageSizes, hasLength(3));
    await source.dispose();
  });

  test('pictures of other slides are let go: memory stays bounded', () async {
    final red = await quadrants(64, 64, List.filled(4, 0xFFFF0000));
    final blue = await quadrants(64, 64, List.filled(4, 0xFF0000FF));
    const box = ui.Rect.fromLTWH(0, 0, 914400, 914400);
    final images = SlideImages();
    final deck = SlideDeck.of(
      Deck(
        size: const ui.Size(914400, 914400),
        slides: const [
          SlideModel(
            elements: [PictureElement(box: box, image: 'red')],
          ),
          SlideModel(
            elements: [PictureElement(box: box, image: 'blue')],
          ),
        ],
        images: {'red': red, 'blue': blue},
      ),
      images: images,
    );
    await deck.renderPage(0, 32);
    expect(images.of('red'), isNotNull);
    await deck.renderPage(1, 32);
    expect(images.of('red'), isNull);
    expect(images.of('blue'), isNotNull);
    await deck.dispose();
  });
}
