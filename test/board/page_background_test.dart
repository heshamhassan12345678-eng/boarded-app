import 'dart:convert';
import 'dart:ui' show Color, Offset;

import 'package:boarded/board/board_document.dart';
import 'package:boarded/board/page_background.dart';
import 'package:boarded/drawing/items.dart';
import 'package:boarded/theme.dart';
import 'package:flutter_test/flutter_test.dart';

const navy = Color(0xFF1B2B48);
const green = Color(0xFF2E4A3B);

Map<String, dynamic> boardJson(int version, List<Map<String, dynamic>> pages) =>
    {
      'format': 'boarded-board',
      'version': version,
      'pageIndex': 0,
      'pages': pages,
    };

Map<String, dynamic> pageJson({Object? background}) => {
  'view': {'scale': 1.0, 'x': 0.0, 'y': 0.0},
  'items': <Object>[],
  'background': ?background,
};

PageBackground roundTrip(PageBackground b) =>
    PageBackground.fromJson(jsonDecode(jsonEncode(b.toJson())));

void main() {
  group('PageBackground', () {
    test(
      'the default is white and plain, 40 apart, lines following the page',
      () {
        const b = PageBackground();
        expect(b.colour, const Color(0xFFFFFFFF));
        expect(b.style, PaperStyle.plain);
        expect(b.size, 40);
        expect(b.lineColour, isNull);
      },
    );

    test('white pages are the app\'s own white (they are not drawn)', () {
      expect(PageBackground.white, BoardedColors.board);
    });

    test('the page colours, in the order the panel shows them', () {
      expect(PageBackground.colours.map((c) => c.$2).toList(), const [
        Color(0xFFFFFFFF),
        Color(0xFFFAF3E0),
        Color(0xFFE6E6E6),
        Color(0xFF3C3F43),
        Color(0xFF000000),
        green,
        navy,
      ]);
      expect(PageBackground.colours.map((c) => c.$1), [
        'White',
        'Cream',
        'Light grey',
        'Dark grey',
        'Black',
        'Chalkboard green',
        'Navy',
      ]);
    });

    test('JSON keeps colour, style, size and line colour', () {
      const b = PageBackground(
        colour: green,
        style: PaperStyle.handwriting,
        size: 72,
        lineColour: Color(0x80FF0000),
      );
      expect(roundTrip(b), b);
      const auto = PageBackground(colour: navy, style: PaperStyle.dots);
      expect(roundTrip(auto), auto);
      expect(roundTrip(auto).lineColour, isNull);
      for (final style in PaperStyle.values) {
        expect(roundTrip(PageBackground(style: style)).style, style);
      }
    });

    test('a broken field falls back to its default, the rest is kept', () {
      expect(PageBackground.fromJson(null), const PageBackground());
      expect(PageBackground.fromJson('lines'), const PageBackground());
      final b = PageBackground.fromJson({
        'color': 5,
        'style': 'zigzag',
        'size': 'x',
        'lineColor': '#12',
      });
      expect(b, const PageBackground());
      final kept = PageBackground.fromJson({
        'color': '#FF1B2B48',
        'style': 'zigzag',
        'size': 999,
      });
      expect(kept.colour, navy);
      expect(kept.style, PaperStyle.plain);
      expect(kept.size, PageBackground.maxSize);
      expect(PageBackground.fromJson({'size': 1}).size, PageBackground.minSize);
      expect(PageBackground.minSize, 16);
      expect(PageBackground.maxSize, 160);
    });

    test('the page colour has no opacity', () {
      final b = PageBackground.fromJson({'color': '#801B2B48'});
      expect(b.colour, navy);
    });

    test('lines follow the page: grey-blue on light pages, faint white on dark ones', () {
      for (final light in const [
        Color(0xFFFFFFFF),
        Color(0xFFFAF3E0),
        Color(0xFFE6E6E6),
      ]) {
        final b = PageBackground(colour: light);
        expect(b.isDark, isFalse);
        expect(b.lineColourShown, PageBackground.lightLines);
      }
      for (final dark in const [
        Color(0xFF000000),
        navy,
        green,
        Color(0xFF3C3F43),
      ]) {
        final b = PageBackground(colour: dark);
        expect(b.isDark, isTrue);
        expect(b.lineColourShown, PageBackground.darkLines);
      }
      expect(PageBackground.darkLines, const Color(0x40FFFFFF));
      const chosen = PageBackground(
        colour: navy,
        lineColour: Color(0x99FFEB3B),
      );
      expect(chosen.lineColourShown, const Color(0x99FFEB3B));
    });

    test('copyWith changes one thing; the line colour can go back to auto', () {
      const b = PageBackground(lineColour: Color(0xFFFF0000));
      expect(
        b.copyWith(style: PaperStyle.squares).lineColour,
        const Color(0xFFFF0000),
      );
      expect(b.copyWith(style: PaperStyle.squares).style, PaperStyle.squares);
      expect(b.copyWith(autoLines: true).lineColour, isNull);
      expect(b.copyWith(size: 500).size, PageBackground.maxSize);
      expect(b.copyWith(colour: const Color(0x401B2B48)).colour, navy);
    });
  });

  group('pages and the board file', () {
    test('format 4; a page saved without a background is white and plain', () {
      expect(BoardDocument.version, 4);
      final doc = BoardDocument.fromJson(boardJson(3, [pageJson()]));
      expect(doc.currentPage.background.value, const PageBackground());
    });

    test('a page keeps its background through saving', () {
      final doc = BoardDocument();
      const b = PageBackground(
        colour: green,
        style: PaperStyle.squares,
        size: 60,
      );
      doc.currentPage.background.value = b;
      final again = BoardDocument.fromJson(jsonDecode(doc.encode()));
      expect(again.currentPage.background.value, b);
    });

    test('a broken background does not lose the board', () {
      final doc = BoardDocument.fromJson(
        boardJson(4, [
          pageJson(background: {'style': 7}),
        ]),
      );
      expect(doc.currentPage.background.value, const PageBackground());
    });

    test('a board from a newer format is refused (it is set aside, not overwritten)', () {
      expect(
        () => BoardDocument.fromJson(boardJson(5, [pageJson()])),
        throwsFormatException,
      );
    });

    test('encode() is still exactly jsonEncode(toJson()) with backgrounds', () {
      final doc = BoardDocument()
        ..currentPage.background.value = const PageBackground(
          colour: navy,
          style: PaperStyle.isometric,
          lineColour: Color(0x66FFFFFF),
        );
      doc.currentPage.content.add(
        Stroke(
          kind: StrokeKind.pen,
          color: const Color(0xFF000000),
          width: 3,
          points: const [Offset(1, 2), Offset(3, 4)],
        ),
      );
      doc.nextPage();
      expect(doc.encode(), jsonEncode(doc.toJson()));
    });

    test('a new page takes the current page\'s background', () {
      final doc = BoardDocument();
      const b = PageBackground(colour: navy, style: PaperStyle.lines);
      doc.currentPage.background.value = b;
      doc.nextPage();
      expect(doc.pageCount, 2);
      expect(doc.currentPage.background.value, b);
      // Going back to an existing page changes nothing.
      doc.currentPage.background.value = const PageBackground();
      doc.previousPage();
      doc.nextPage();
      expect(doc.currentPage.background.value, const PageBackground());
      expect(doc.pageAt(0).background.value, b);
    });

    test(
      'changing a background is saved (it pings edits), but is no undo step',
      () {
        final doc = BoardDocument();
        var pings = 0;
        doc.edits.addListener(() => pings++);
        doc.currentPage.background.value = const PageBackground(colour: navy);
        expect(pings, 1);
        expect(doc.currentPage.content.canUndo, isFalse);
      },
    );

    test('"Use on every page" copies the current page\'s background to all', () {
      final doc = BoardDocument()
        ..nextPage()
        ..nextPage()
        ..previousPage();
      const b = PageBackground(colour: green, style: PaperStyle.graph);
      doc.currentPage.background.value = b;
      var pings = 0;
      doc.edits.addListener(() => pings++);
      doc.useBackgroundOnEveryPage();
      for (var i = 0; i < doc.pageCount; i++) {
        expect(doc.pageAt(i).background.value, b, reason: 'page $i');
      }
      expect(pings, greaterThan(0));
      // Pages that change watch their own notifier: page 3 alone changes later.
      doc.pageAt(2).background.value = const PageBackground();
      expect(doc.pageAt(0).background.value, b);
    });
  });
}
