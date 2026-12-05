import 'dart:ui';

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
