import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Color, Offset;

import 'package:boarded/board/board_document.dart';
import 'package:boarded/drawing/items.dart';
import 'package:boarded/storage/board_store.dart';
import 'package:flutter_test/flutter_test.dart';

Stroke dot(double x) => Stroke(
  kind: StrokeKind.pen,
  color: const Color(0xFF000000),
  width: 3,
  points: [Offset(x, x)],
);

void main() {
  group('BoardDocument JSON', () {
    test('round trip keeps pages, drawings, zoom and the current page', () {
      final doc = BoardDocument()..nextPage();
      doc.currentPage.content.add(dot(5));
      doc.currentPage.viewport.setView(2, const Offset(30, -40));
      final back = BoardDocument.fromJson(
        jsonDecode(jsonEncode(doc.toJson())) as Map<String, dynamic>,
      );
      expect(back.pageCount, 2);
      expect(back.pageIndex, 1);
      expect(back.pageAt(0).content.items, isEmpty);
      expect(
        (back.currentPage.content.items.single as Stroke).points.single,
        const Offset(5, 5),
      );
      expect(back.currentPage.viewport.scale, 2);
      expect(back.currentPage.viewport.offset, const Offset(30, -40));
    });

    test('rejects files that are not boards', () {
      expect(
        () => BoardDocument.fromJson({'format': 'something'}),
        throwsFormatException,
      );
      expect(
        () => BoardDocument.fromJson({
          'format': 'boarded-board',
          'version': 1,
          'pages': <dynamic>[],
        }),
        throwsFormatException,
      );
    });

    test('edits fire for drawing, zooming and new pages', () {
      final doc = BoardDocument();
      var n = 0;
      doc.edits.addListener(() => n++);
      doc.currentPage.content.add(dot(1));
      doc.currentPage.viewport.panBy(const Offset(5, 0));
      doc.nextPage();
      doc.currentPage.content.add(
        dot(2),
      ); // a page made by nextPage is watched too
      expect(n, 4);
    });
  });

  group('FileBoardStore', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('boarded_store_'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('saves and loads, leaving no temporary file', () async {
      final store = FileBoardStore(directory: () async => dir);
      expect(await store.load(), isNull);
      await store.save({'format': 'boarded-board', 'n': 1});
      expect(await store.load(), {'format': 'boarded-board', 'n': 1});
      final names = dir
          .listSync(recursive: true)
          .map((e) => e.uri.pathSegments.last)
          .toList();
      expect(names.where((n) => n.endsWith('.tmp')), isEmpty);
    });

    test(
      'a damaged file is set aside, not lost, and the board starts empty',
      () async {
        final store = FileBoardStore(directory: () async => dir);
        File('${dir.path}/boards/main.json')
          ..createSync(recursive: true)
          ..writeAsStringSync('{"format": "boarded-board", "pag');
        expect(await store.load(), isNull);
        final kept = Directory('${dir.path}/boards')
            .listSync()
            .map((e) => e.uri.pathSegments.last);
        expect(kept.any((n) => n.startsWith('main.json.broken-')), isTrue);
      },
    );
  });

  test('Autosave writes once, shortly after a burst of edits', () async {
    final doc = BoardDocument();
    final store = MemoryBoardStore();
    final autosave = Autosave(
      doc,
      store,
      delay: const Duration(milliseconds: 30),
    );
    doc.currentPage.content.add(dot(1));
    doc.currentPage.content.add(dot(2));
    expect(store.saves, 0);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(store.saves, 1);
    expect((store.saved!['pages'] as List).length, 1);
    await autosave.flush(); // nothing new: no extra write
    expect(store.saves, 1);
    autosave.dispose();
  });
}
