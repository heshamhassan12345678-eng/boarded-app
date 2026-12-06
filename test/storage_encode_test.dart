import 'dart:convert';
import 'dart:math' as math;

import 'package:boarded/board/board_document.dart';
import 'package:boarded/drawing/items.dart';
import 'package:boarded/drawing/page_content.dart';
import 'package:boarded/drawing/zoom_pan.dart';
import 'package:boarded/storage/board_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const black = Color(0xFF000000);

/// Every kind of item, and a few hundred lines with pressure.
List<BoardItem> mixed(int seed) {
  final r = math.Random(seed);
  return [
    for (var i = 0; i < 300; i++)
      Stroke(
        kind: i % 7 == 0 ? StrokeKind.highlighter : StrokeKind.pen,
        color: Color(0xFF000000 | r.nextInt(0xFFFFFF)),
        width: 1 + r.nextDouble() * 9,
        points: [
          for (var k = 0; k < 20; k++)
            Offset(r.nextDouble() * 900 - 50, r.nextDouble() * 600),
        ],
        pressures: i.isEven
            ? [for (var k = 0; k < 20; k++) r.nextDouble()]
            : null,
      ),
    ShapeItem(
      kind: ShapeKind.star,
      a: const Offset(10, 20),
      b: const Offset(110, 80),
      color: black,
      width: 3,
      fill: const Color(0x401E88E5),
      line: LineStyle.dashed,
      cuts: [
        Cut.track(const [Offset(20, 30), Offset(60, 50)], 14),
      ],
    ),
    LineItem(
      a: const Offset(0, 0),
      b: const Offset(100, 0),
      color: black,
      width: 4,
      start: TipStyle.dot,
      end: TipStyle.triangle,
      curve: 0.25,
      line: LineStyle.dotted,
    ),
    TextItem(
      position: const Offset(5, 5),
      text: 'Hello مرحبا "quoted" \\ back\nnew line',
      style: const TextItemStyle(
        size: 24,
        color: black,
        bold: true,
        underline: true,
      ),
    ),
    NoteItem(
      rect: const Rect.fromLTWH(200, 200, 220, 180),
      text: 'Homework ✓',
      color: const Color(0xFFFFF59D),
    ),
    ImageItem(
      rect: const Rect.fromLTWH(0, 300, 160, 90),
      imageId: 'abc123.png',
    ),
  ];
}

BoardDocument documentOf(List<List<BoardItem>> pages) => BoardDocument(
  pages: [
    for (final items in pages)
      BoardPage(
        content: PageContent(items),
        viewport: ZoomPan(scale: 1.5, offset: const Offset(-12.25, 40)),
      ),
  ],
  pageIndex: pages.length - 1,
);

void main() {
  test('the saved board is the same, byte for byte', () {
    final doc = documentOf([mixed(1), const [], mixed(2)]);
    expect(doc.encode(), jsonEncode(doc.toJson()));
  });

  test('saving again encodes only what is new', () {
    final doc = documentOf([mixed(3)]);
    doc.encode();
    final before = BoardDocument.debugItemsEncoded;
    doc.encode();
    expect(BoardDocument.debugItemsEncoded, before, reason: 'nothing new');
    doc.currentPage.content.add(
      Stroke(
        kind: StrokeKind.pen,
        color: black,
        width: 2,
        points: const [Offset(1, 1), Offset(5, 5)],
      ),
    );
    expect(doc.encode(), jsonEncode(doc.toJson()));
    expect(BoardDocument.debugItemsEncoded, before + 1);
  });

  test('autosave writes the same board as before', () async {
    final doc = documentOf([mixed(4)]);
    final store = MemoryBoardStore();
    final autosave = Autosave(doc, store);
    doc.currentPage.content.add(
      Stroke(
        kind: StrokeKind.pen,
        color: black,
        width: 2,
        points: const [Offset(3, 3)],
      ),
    );
    await autosave.flush();
    expect(store.saved, jsonDecode(jsonEncode(doc.toJson())));
    expect(store.saves, 1);
    autosave.dispose();
  });

  test(
    'after opening, a big board is made ready to save a little at a time',
    () async {
      final doc = documentOf([mixed(5), mixed(6), mixed(7)]);
      final before = BoardDocument.debugItemsEncoded;
      final autosave = Autosave(doc, MemoryBoardStore());
      expect(
        BoardDocument.debugItemsEncoded,
        before,
        reason: 'not all at once',
      );
      final total = 3 * mixed(5).length;
      for (
        var i = 0;
        i < 200 && BoardDocument.debugItemsEncoded < before + total;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(BoardDocument.debugItemsEncoded, before + total);
      doc.currentPage.content.add(
        Stroke(
          kind: StrokeKind.pen,
          color: black,
          width: 2,
          points: const [Offset(3, 3)],
        ),
      );
      await autosave.flush();
      expect(
        BoardDocument.debugItemsEncoded,
        before + total + 1,
        reason: 'only the new line',
      );
      autosave.dispose();
    },
  );
}
