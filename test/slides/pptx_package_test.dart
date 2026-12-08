import 'dart:io';
import 'dart:ui' show Size;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:boarded/slides/ooxml.dart';
import 'package:boarded/slides/pptx_package.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

Uint8List deck(String name) =>
    File('test/slides/data/$name.pptx').readAsBytesSync();

PptxPackage read(String name) => PptxPackage.read(deck(name));

Matcher failsWith(String message) => throwsA(
  isA<SlideFileException>().having((e) => e.message, 'message', message),
);

const unreadable = 'This file could not be read as a PowerPoint.';

void main() {
  test('the slides in order, hidden ones left out', () {
    final p = read('hidden');
    final parts = slideParts(p);
    expect(parts, hasLength(2));
    final titles = [
      for (final part in parts)
        descendantsNamed(p.xml(part)!, 't').map((t) => t.innerText).join(),
    ];
    expect(titles, ['One', 'Three']);
  });

  test('the slide size, in EMU', () {
    expect(slideSizeEmu(read('sizes-4x3')), const Size(9144000, 6858000));
    expect(slideSizeEmu(read('text')), const Size(12192000, 6858000));
    expect(
      slideSizeEmu(read('sizes-a4-portrait')),
      const Size(7560000, 10692000),
    );
  });

  test('relationship targets are resolved from the part that names them', () {
    final p = read('text');
    final slide = slideParts(p).first;
    expect(slide, 'ppt/slides/slide1.xml');
    final layout = p
        .rels(slide)
        .values
        .singleWhere((r) => r.type.endsWith('/slideLayout'));
    expect(layout.target, startsWith('ppt/slideLayouts/slideLayout'));
    expect(layout.external, isFalse);
    expect(p.xml(layout.target), isNotNull);
    expect(p.rels('ppt/slides/missing.xml'), isEmpty);
    expect(p.xml('ppt/nothing.xml'), isNull);
  });

  test('a password-protected PowerPoint says so', () {
    // Protected Office files are OLE compound files, not zips.
    final bytes = Uint8List.fromList([
      0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1, //
      ...List.filled(504, 0),
    ]);
    expect(
      () => PptxPackage.read(bytes),
      failsWith(
        'This PowerPoint is protected with a password. Remove the password '
        'in PowerPoint and try again.',
      ),
    );
  });

  test('a cut-off file or a zip that is not a PowerPoint cannot be read', () {
    final whole = deck('text');
    expect(
      () =>
          PptxPackage.read(Uint8List.sublistView(whole, 0, whole.length ~/ 2)),
      failsWith(unreadable),
    );
    expect(() => PptxPackage.read(Uint8List(0)), failsWith(unreadable));
    final other = Archive()
      ..addFile(ArchiveFile.string('word/document.xml', '<w:document/>'));
    expect(
      () => PptxPackage.read(Uint8List.fromList(ZipEncoder().encode(other))),
      failsWith(unreadable),
    );
  });
}
