import 'dart:collection';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import 'pdf_source.dart';

/// Pictures of PDF pages, drawn when needed at the sharpness the zoom asks for,
/// and only a few kept at a time (light on memory).
class PdfPageImages extends ChangeNotifier {
  PdfPageImages(this._source, {this.keep = 8});

  final PdfSource _source;

  /// How many page pictures stay in memory.
  final int keep;

  /// Page -> (width in pixels, picture). Most recently used last.
  final LinkedHashMap<int, (int, ui.Image)> _images = LinkedHashMap();
  final Map<int, int> _wanted = {};
  bool _drawing = false;
  bool _disposed = false;

  /// Widths pages are drawn at: the smallest that is sharp enough is used.
  static const List<int> widths = [480, 960, 1600, 2400, 3200];

  /// How many page pictures are in memory now.
  @visibleForTesting
  int get keptCount => _images.length;

  static int widthFor(double pixels) =>
      widths.firstWhere((w) => w >= pixels, orElse: () => widths.last);

  /// The best picture of page [index] so far (or null), asking for a sharper one
  /// when it is shown [pixels] wide on screen.
  ui.Image? imageFor(int index, double pixels) {
    final want = widthFor(pixels);
    final have = _images.remove(index);
    if (have != null) _images[index] = have; // used just now
    if (have == null || have.$1 < want) {
      if ((_wanted[index] ?? 0) < want) {
        _wanted[index] = want;
        _drawNext();
      }
    }
    return have?.$2;
  }

  Future<void> _drawNext() async {
    if (_drawing || _disposed || _wanted.isEmpty) return;
    _drawing = true;
    // Newest request first: the page the reader is looking at now.
    final index = _wanted.keys.last;
    final width = _wanted.remove(index)!;
    try {
      final image = await _source.renderPage(index, width);
      if (_disposed) {
        image.dispose();
        return;
      }
      _images.remove(index)?.$2.dispose();
      _images[index] = (width, image);
      while (_images.length > keep) {
        _images.remove(_images.keys.first)!.$2.dispose();
      }
      notifyListeners();
    } catch (e) {
      debugPrint('Boarded: PDF page ${index + 1} could not be drawn ($e).');
    } finally {
      _drawing = false;
      _drawNext();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    for (final (_, image) in _images.values) {
      image.dispose();
    }
    _images.clear();
    super.dispose();
  }
}
