import 'dart:ui' show Size;

import 'package:boarded/drawing/zoom_pan.dart';
import 'package:boarded/pdf/pdf_layout.dart';
import 'package:flutter_test/flutter_test.dart';

Matcher near(Offset o) =>
    predicate<Offset>((v) => (v - o).distance < 1e-9, 'near $o');

void main() {
  test('screen and page points convert both ways', () {
    final v = ZoomPan(scale: 2, offset: const Offset(10, 20));
    expect(v.toPage(const Offset(30, 60)), const Offset(10, 20));
    expect(v.toScreen(const Offset(10, 20)), const Offset(30, 60));
  });

  test('zooming keeps the point under the fingers in place', () {
    final v = ZoomPan();
    const focal = Offset(200, 100);
    final under = v.toPage(focal);
    v.zoomAt(focal, 2);
    expect(v.scale, 2);
    expect(v.toScreen(under), near(focal));
  });

  test('zoom stays between 25% and 400%', () {
    final v = ZoomPan()..zoomAt(Offset.zero, 100);
    expect(v.scale, ZoomPan.maxScale);
    v.zoomAt(const Offset(50, 50), 0.0001);
    expect(v.scale, ZoomPan.minScale);
  });

  test('reset goes back to 100% around the given centre', () {
    final v = ZoomPan()
      ..zoomAt(const Offset(80, 80), 3)
      ..panBy(const Offset(15, -40));
    const centre = Offset(400, 300);
    final under = v.toPage(centre);
    v.resetZoom(centre);
    expect(v.scale, 1);
    expect(v.toScreen(under), near(centre));
  });

  test('notifies on change, not on no-ops', () {
    final v = ZoomPan();
    var n = 0;
    v.addListener(() => n++);
    v
      ..panBy(Offset.zero)
      ..zoomAt(Offset.zero, 1)
      ..panBy(const Offset(1, 0));
    expect(n, 1);
  });

  group('resizing', () {
    test('the middle stays in the middle left to right; the top stays', () {
      final v = ZoomPan(scale: 2, offset: const Offset(30, 40));
      expect(v.resize(const Size(800, 600)), isFalse, reason: 'first size');
      final topMiddle = v.toPage(const Offset(400, 0));
      expect(v.resize(const Size(400, 500)), isTrue);
      expect(v.toScreen(topMiddle), near(const Offset(200, 0)));
      expect(v.scale, 2);
      expect(v.resize(const Size(400, 500)), isFalse, reason: 'same size');
    });

    test('a shorter pane (the on-screen keyboard) moves nothing', () {
      final v = ZoomPan(offset: const Offset(30, 40))
        ..resize(const Size(800, 600));
      expect(v.resize(const Size(800, 300)), isFalse);
      expect(v.offset, const Offset(30, 40));
    });
  });

  group('PDF limits', () {
    // One 1000 x 1400 page (layout units).
    PdfLayout layout() => PdfLayout([const Size(100, 140)]);

    test('the page is always centred left to right', () {
      final v = ZoomPan(limits: PdfViewLimits(layout()))
        ..resize(const Size(800, 1000))
        ..setView(0.6, const Offset(5, 70));
      expect(v.offset, near(Offset((800 - 600) / 2, 70)));
      v.panBy(const Offset(120, -30));
      expect(v.offset, near(Offset(100, 40)), reason: 'only up and down');
    });

    test('closest: the page fills the width; farthest: 1.5 pages tall', () {
      final v = ZoomPan(limits: PdfViewLimits(layout()))
        ..resize(const Size(800, 1050));
      v.zoomAt(const Offset(400, 500), 100);
      expect(v.scale, closeTo(0.8, 1e-9));
      expect(v.offset.dx, closeTo(0, 1e-9));
      v.zoomAt(const Offset(400, 500), 0.001);
      expect(v.scale, closeTo(1050 / (1.5 * 1400), 1e-9));
    });

    test('zooming keeps the height under the fingers', () {
      final v = ZoomPan(limits: PdfViewLimits(layout()))
        ..resize(const Size(800, 1000))
        ..setView(0.5, const Offset(0, 20));
      const focal = Offset(100, 300);
      final y = v.toPage(focal).dy;
      v.zoomAt(focal, 1.4);
      expect(v.scale, closeTo(0.7, 1e-9));
      expect(v.toScreen(Offset(0, y)).dy, closeTo(300, 1e-9));
      expect(v.offset.dx, closeTo((800 - 700) / 2, 1e-9));
    });

    test('a narrower pane re-centres and limits the zoom', () {
      final v = ZoomPan(limits: PdfViewLimits(layout()))
        ..resize(const Size(1200, 1000))
        ..setView(1.2, const Offset(0, -300));
      v.resize(const Size(500, 1000));
      expect(v.scale, closeTo(0.5, 1e-9));
      expect(v.offset.dx, closeTo(0, 1e-9));
    });

    test('a pane too narrow for 1.5 pages: the width wins', () {
      final v = ZoomPan(limits: PdfViewLimits(layout()))
        ..resize(const Size(300, 1000));
      v.zoomAt(const Offset(150, 500), 0.01);
      expect(v.scale, closeTo(0.3, 1e-9));
    });
  });
}
