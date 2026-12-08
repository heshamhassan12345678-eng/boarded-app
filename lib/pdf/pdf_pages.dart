import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';

import '../document/document_source.dart';

/// Pictures of PDF pages, drawn when needed at the sharpness the zoom asks for,
/// within a memory budget (light on memory).
///
/// A whole page is drawn at most [maxFullWidth] pixels wide; zoomed in further,
/// only the part on screen is drawn sharper ([detailFor]). Each frame, the
/// painter asks again for what it shows ([beginFrame], then [imageFor]):
/// requests not repeated are dropped, so pages scrolled past are never drawn.
/// The pages shown come first, then the sharp part, then the pages next to them
/// ([prefetch], cheap copies so scrolling never shows a blank page).
class PdfPageImages extends ChangeNotifier {
  PdfPageImages(
    this._source, {
    this.budgetBytes = 192 << 20,
    this.maxFullWidth = 3200,
  });

  final DocumentSource _source;

  /// The memory page pictures may use, in bytes (more only if the pages on
  /// screen need it).
  final int budgetBytes;

  /// The widest a whole page is drawn, in pixels.
  final int maxFullWidth;

  /// Page -> (width in pixels, picture). Most recently used last.
  final LinkedHashMap<int, (int, ui.Image)> _images = LinkedHashMap();
  final Map<int, int> _shownIn = {};
  final Map<int, _Want> _wanted = {};
  _Detail? _detail;
  _WantDetail? _wantedDetail;
  int _frame = 0, _seq = 0;
  bool _drawing = false;
  bool _disposed = false;

  /// Widths pages are drawn at: the smallest that is sharp enough is used.
  static const List<int> widths = [480, 960, 1600, 2400, 3200];

  /// Widths of whole pages, up to [maxFullWidth].
  late final List<int> _tiers = [
    for (final w in widths)
      if (w < maxFullWidth) w,
    maxFullWidth,
  ];

  static int widthFor(double pixels) =>
      widths.firstWhere((w) => w >= pixels, orElse: () => widths.last);

  int _tierFor(double pixels) =>
      _tiers.firstWhere((w) => w >= pixels, orElse: () => _tiers.last);

  /// How many page pictures are in memory now.
  @visibleForTesting
  int get keptCount => _images.length;

  /// The memory the pictures use now, in bytes.
  @visibleForTesting
  int get keptBytes {
    var total = _detail == null ? 0 : _bytes(_detail!.image);
    for (final (_, image) in _images.values) {
      total += _bytes(image);
    }
    return total;
  }

  static int _bytes(ui.Image image) => image.width * image.height * 4;

  /// Whether every picture the latest frame asked for is drawn (tests wait for
  /// this instead of a fixed time, which a busy computer can overrun).
  @visibleForTesting
  bool get idle =>
      !_drawing &&
      _wanted.values.every((w) => w.frame < _frame) &&
      (_wantedDetail == null || _wantedDetail!.frame < _frame);

  /// A new frame starts: what it asks for replaces what earlier frames asked.
  void beginFrame() => _frame++;

  /// The best picture of page [index] so far (or null), asking for a sharper one
  /// when it is shown [pixels] wide on screen.
  ui.Image? imageFor(int index, double pixels) {
    final want = _tierFor(pixels);
    _shownIn[index] = _frame;
    final have = _images.remove(index);
    if (have != null) _images[index] = have; // used just now
    if (have == null || have.$1 < want) _ask(index, want, prefetch: false);
    return have?.$2;
  }

  /// Asks for a cheap picture of page [index], next to the pages shown.
  void prefetch(int index) {
    if (index < 0 || index >= _source.pageSizes.length) return;
    if (_images.containsKey(index)) return;
    _ask(index, widths.first, prefetch: true);
  }

  void _ask(int index, int width, {required bool prefetch}) {
    final old = _wanted[index];
    if (old != null && old.frame == _frame) {
      old
        ..width = math.max(old.width, width)
        ..prefetch = old.prefetch && prefetch;
    } else {
      _wanted[index] = _Want(width, _frame, prefetch, _seq++);
    }
    _drawNext();
  }

  /// The sharp picture of the part of page [index] around [visible] (fractions of
  /// the page, 0..1) when the page is shown [pixels] wide, wider than
  /// [maxFullWidth]: the picture and the part it shows, or null until one is
  /// drawn.
  (ui.Image, Rect)? detailFor(int index, double pixels, Rect visible) {
    final have = _detail;
    final fine =
        have != null &&
        have.page == index &&
        have.width >= pixels * 0.9 &&
        _covers(have.part, visible);
    if (!fine) {
      _wantedDetail = _WantDetail(
        index,
        (pixels / 800).ceil() * 800,
        _partAround(visible),
        _frame,
      );
      _drawNext();
    }
    return have != null && have.page == index ? (have.image, have.part) : null;
  }

  static bool _covers(Rect part, Rect visible) =>
      part.left <= visible.left + 1e-9 &&
      part.top <= visible.top + 1e-9 &&
      part.right >= visible.right - 1e-9 &&
      part.bottom >= visible.bottom - 1e-9;

  /// [visible] with a tenth more on each side, out to sixteenths of the page
  /// (so a small move does not need a new picture).
  static Rect _partAround(Rect visible) {
    const grid = 16;
    final dx = visible.width * 0.1, dy = visible.height * 0.1;
    double down(double f) => ((f * grid).floor() / grid).clamp(0.0, 1.0);
    double up(double f) => ((f * grid).ceil() / grid).clamp(0.0, 1.0);
    return Rect.fromLTRB(
      down(visible.left - dx),
      down(visible.top - dy),
      up(visible.right + dx),
      up(visible.bottom + dy),
    );
  }

  Future<void> _drawNext() async {
    if (_drawing || _disposed) return;
    // Requests not repeated in the latest frame are no longer needed.
    _wanted.removeWhere((_, w) => w.frame < _frame);
    if (_wantedDetail case final d? when d.frame < _frame) _wantedDetail = null;
    // The pages shown first, then the sharp part, then the pages next to them.
    MapEntry<int, _Want>? next;
    for (final e in _wanted.entries) {
      final w = e.value;
      if (next == null ||
          (!w.prefetch && next.value.prefetch) ||
          (w.prefetch == next.value.prefetch && w.seq < next.value.seq)) {
        next = e;
      }
    }
    final detail = _wantedDetail;
    if (next == null && detail == null) return;
    _drawing = true;
    try {
      if (detail != null && (next == null || next.value.prefetch)) {
        _wantedDetail = null;
        final image = await _source.renderPage(
          detail.page,
          detail.width,
          part: detail.part,
        );
        if (_disposed) {
          image.dispose();
          return;
        }
        _detail?.image.dispose();
        _detail = _Detail(detail.page, detail.width, detail.part, image);
      } else {
        final index = next!.key, width = next.value.width;
        _wanted.remove(index);
        final image = await _source.renderPage(index, width);
        if (_disposed) {
          image.dispose();
          return;
        }
        _images.remove(index)?.$2.dispose();
        _images[index] = (width, image);
      }
      _keepWithinBudget();
      notifyListeners();
    } catch (e) {
      debugPrint('Boarded: a PDF page could not be drawn ($e).');
    } finally {
      _drawing = false;
      _drawNext();
    }
  }

  /// Lets go of the least recently used pictures until they fit the budget, but
  /// never the pages shown in the latest frame.
  void _keepWithinBudget() {
    var total = keptBytes;
    for (final index in _images.keys.toList()) {
      if (total <= budgetBytes) break;
      if (_shownIn[index] == _frame) continue;
      final (_, image) = _images.remove(index)!;
      total -= _bytes(image);
      image.dispose();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    for (final (_, image) in _images.values) {
      image.dispose();
    }
    _images.clear();
    _detail?.image.dispose();
    _detail = null;
    super.dispose();
  }
}

class _Want {
  _Want(this.width, this.frame, this.prefetch, this.seq);

  int width;
  final int frame;
  bool prefetch;
  final int seq;
}

class _WantDetail {
  _WantDetail(this.page, this.width, this.part, this.frame);

  final int page, width;
  final Rect part;
  final int frame;
}

class _Detail {
  _Detail(this.page, this.width, this.part, this.image);

  final int page, width;
  final Rect part;
  final ui.Image image;
}
