import 'package:boarded/board/board_document.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BoardDocument pages (concept: next/previous page button)', () {
    test('starts on page 1 of 1', () {
      final doc = BoardDocument();
      expect(doc.pageIndex, 0);
      expect(doc.pageCount, 1);
    });

    test('previous on the first page does nothing', () {
      final doc = BoardDocument();
      var notified = 0;
      doc.addListener(() => notified++);
      doc.previousPage();
      expect(doc.pageIndex, 0);
      expect(doc.pageCount, 1);
      expect(notified, 0);
    });

    test('next on the last page makes a new page and moves to it', () {
      final doc = BoardDocument();
      final first = doc.currentPage;
      doc.nextPage();
      expect(doc.pageCount, 2);
      expect(doc.pageIndex, 1);
      expect(doc.currentPage, isNot(same(first)));
    });

    test('next moves to an existing page without adding one', () {
      final doc = BoardDocument()
        ..nextPage()
        ..previousPage();
      final second = doc.pageAt(1);
      doc.nextPage();
      expect(doc.pageCount, 2);
      expect(doc.pageIndex, 1);
      expect(doc.currentPage, same(second));
    });

    test('previous moves back one page and keeps the pages', () {
      final doc = BoardDocument()
        ..nextPage()
        ..nextPage();
      doc.previousPage();
      expect(doc.pageIndex, 1);
      expect(doc.pageCount, 3);
    });

    test('notifies listeners once per page change', () {
      final doc = BoardDocument();
      var notified = 0;
      doc.addListener(() => notified++);
      doc
        ..nextPage()
        ..previousPage();
      expect(notified, 2);
    });
  });
}
