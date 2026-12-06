import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Rect, Size;

import 'package:boarded/pdf/device_memory.dart';
import 'package:boarded/pdf/pdf_layout.dart';
import 'package:boarded/pdf/pdf_pages.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_pdf.dart';

const mb = 1 << 20, gb = 1 << 30;

Future<void> settle() async {
  for (var i = 0; i < 30; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  test('the budget follows the device memory', () {
    (int, int) of(int? total) {
      final b = PdfBudget.forMemory(total);
      return (b.bytes, b.maxFullWidth);
    }

    expect(of(2 * gb), (96 * mb, 2048));
    expect(of((2.8 * gb).round()), (96 * mb, 2048));
    expect(of(4 * gb), (192 * mb, 3200));
    expect(of(8 * gb), (320 * mb, 3200));
    expect(of(null), (192 * mb, 3200));
  });

  test('the device memory is read where the system tells it', () async {
    final dir = Directory.systemTemp.createTempSync('meminfo');
    final file = File('${dir.path}/meminfo')
      ..writeAsStringSync('MemTotal:        3901234 kB\nMemFree:  12 kB\n');
    expect(await totalMemoryBytes(path: file.path), 3901234 * 1024);
    expect(await totalMemoryBytes(path: '${dir.path}/none'), isNull);
    dir.deleteSync(recursive: true);
  });

  test('memory stays within the budget while scrolling a long PDF', () async {
    // 300 pages: portrait, landscape and poster-sized pages mixed.
    const kinds = [Size(600, 800), Size(800, 600), Size(2384, 3370)];
    final pdf = FakePdf.sized([for (var i = 0; i < 300; i++) kinds[i % 3]]);
    final pages = PdfPageImages(pdf, budgetBytes: 96 * mb, maxFullWidth: 2048);
    final layout = PdfLayout(pdf.pageSizes);
    const scale = 1.856; // a page fitted on a 1920 px pane
    var peak = 0;
    for (var top = 0.0; top < layout.bounds.height; top += 700) {
      final view = Rect.fromLTWH(0, top, 1000, 1200 / scale);
      pages.beginFrame();
      for (final i in layout.visible(view)) {
        pages.imageFor(i, layout.pages[i].width * scale);
      }
      await settle();
      peak = math.max(peak, pages.keptBytes);
    }
    expect(peak, lessThanOrEqualTo(96 * mb), reason: '${peak / mb} MB');
    expect(
      pdf.renders.map((r) => r.$2).reduce(math.max),
      2048,
      reason: 'never wider than the cap',
    );
    pages.dispose();
  });

  test('zoomed in, only the visible part is drawn sharp', () async {
    final pdf = FakePdf(pages: 3);
    final pages = PdfPageImages(pdf, budgetBytes: 96 * mb, maxFullWidth: 2048);
    const needed = 7424.0; // 400% on a 1920 px pane
    const visible = Rect.fromLTWH(0.40, 0.30, 0.25, 0.14);
    pages.beginFrame();
    pages.imageFor(1, needed);
    expect(pages.detailFor(1, needed, visible), isNull, reason: 'not yet');
    await settle();
    expect(pdf.partRenders, hasLength(1));
    final (index, width, part) = pdf.partRenders.single;
    expect(index, 1);
    expect(width, greaterThanOrEqualTo(needed));
    expect(part.intersect(visible), visible, reason: 'covers what is seen');
    expect(
      part.width * part.height,
      lessThan(0.25),
      reason: 'a part, not the page',
    );
    final detail = pages.detailFor(1, needed, visible);
    expect(detail, isNotNull);
    expect(detail!.$2, part);
    expect(detail.$1.width, (part.width * width).round());
    // Moving a little inside the part: no new drawing.
    pages.beginFrame();
    pages.detailFor(1, needed, visible.translate(0.01, 0.01));
    await settle();
    expect(pdf.partRenders, hasLength(1));
    pages.dispose();
  });

  test('pages scrolled past are not drawn', () async {
    final pdf = FakePdf(pages: 300);
    final pages = PdfPageImages(pdf, budgetBytes: 96 * mb, maxFullWidth: 2048);
    pages.beginFrame();
    pages.imageFor(10, 1856);
    pages.prefetch(9);
    pages.prefetch(11);
    // The reader drags the scroll bar straight to page 200.
    pages.beginFrame();
    pages.imageFor(200, 1856);
    pages.prefetch(199);
    pages.prefetch(201);
    await settle();
    final drawn = pdf.renders.map((r) => r.$1).toSet();
    expect(drawn, containsAll([200, 199, 201]));
    expect(
      drawn.difference({9, 10, 11, 199, 200, 201}),
      isEmpty,
      reason: '$drawn',
    );
    expect(
      drawn.contains(9) || drawn.contains(11),
      isFalse,
      reason: 'old requests are dropped',
    );
    pages.dispose();
  });

  test('the page being read is drawn before the pages next to it', () async {
    final pdf = FakePdf(pages: 20);
    final pages = PdfPageImages(pdf, budgetBytes: 96 * mb);
    pages.beginFrame();
    pages.imageFor(5, 1856);
    pages.imageFor(6, 1856);
    pages.prefetch(4);
    pages.prefetch(7);
    await settle();
    expect(pdf.renders.map((r) => r.$1).toList(), [5, 6, 4, 7]);
    expect(pdf.renders.last.$2, 480, reason: 'next pages: a cheap copy');
    pages.dispose();
  });
}
