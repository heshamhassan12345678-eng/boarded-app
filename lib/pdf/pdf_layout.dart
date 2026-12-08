import 'dart:math' as math;
import 'dart:ui';

import '../drawing/zoom_pan.dart';

/// Where each PDF page sits on the PDF's writing surface: one under the other,
/// all [pageWidth] units wide, [gap] apart. Notes are kept in these units, so they
/// stay on their page at any zoom.
class PdfLayout {
  PdfLayout(List<Size> pageSizes, {this.pageWidth = 1000, this.gap = 32})
    : pages = _stack(pageSizes, pageWidth, gap);

  final double pageWidth, gap;
  final List<Rect> pages;

  static List<Rect> _stack(List<Size> sizes, double width, double gap) {
    final out = <Rect>[];
    var y = 0.0;
    for (final s in sizes) {
      final h = s.width <= 0 ? width * 1.414 : width * s.height / s.width;
      out.add(Rect.fromLTWH(0, y, width, h));
      y += h + gap;
    }
    return out;
  }

  /// All the pages together.
  Rect get bounds => pages.isEmpty
      ? Rect.zero
      : Rect.fromLTRB(0, 0, pageWidth, pages.last.bottom);

  /// The pages that overlap [area] (page coordinates), in order.
  Iterable<int> visible(Rect area) sync* {
    for (var i = 0; i < pages.length; i++) {
      if (pages[i].overlaps(area)) yield i;
    }
  }

  /// The page at [y] (or nearest to it), counted from 0.
  int pageAt(double y) {
    for (var i = 0; i < pages.length; i++) {
      if (y < pages[i].bottom + gap / 2) return i;
    }
    return pages.length - 1;
  }
}

/// How a PDF may be shown: the pages always centred left to right (they move
/// only up and down), zoomed in at most until a page fills the pane's width and
/// out at most until the pane is one and a half of the tallest page tall (a
/// whole page with a quarter of the ones above and below).
class PdfViewLimits extends ViewLimits {
  PdfViewLimits(this.layout)
    : _tallest = layout.pages.fold(0.0, (h, page) => math.max(h, page.height));

  final PdfLayout layout;
  final double _tallest;

  @override
  double maxScale(Size pane) => pane.width / layout.pageWidth;

  @override
  double minScale(Size pane) =>
      _tallest <= 0 ? maxScale(pane) : pane.height / (1.5 * _tallest);

  @override
  Offset fix(double scale, Offset offset, Size pane) =>
      Offset((pane.width - layout.pageWidth * scale) / 2, offset.dy);
}
