import 'dart:collection';
import 'dart:ui' as ui;
import 'dart:ui' show Canvas, Rect;

import 'package:flutter/foundation.dart';

import 'image_library.dart';
import 'item_painter.dart';
import 'items.dart';

/// A page's ink, recorded in chunks so that a change re-records only the chunks
/// it touches, and so that only the chunks on screen are drawn.
///
/// A chunk is a run of items next to each other in the page's list, so drawing
/// the chunks in turn keeps everything in the order it was drawn (what is on top
/// stays on top). A chunk ends after an item whose identity hash ends in six zero
/// bits (about every 64 items): where chunks end depends only on the items around
/// it, so adding or removing one item changes the chunk it was in, never the rest.
class InkChunks {
  List<BoardItem>? _items;
  int _imagesVersion = -1;
  final List<_Chunk> _chunks = [];
  int _recorded = 0;

  /// How many chunks the last [update] had to record (tests, benchmarks).
  @visibleForTesting
  int get recordedLastUpdate => _recorded;

  /// Where each chunk's ink lies, in order.
  List<Rect> get chunkBounds => [for (final c in _chunks) c.bounds];

  /// Brings the chunks up to date with [items] (cheap when nothing changed).
  void update(List<BoardItem> items, {ImageLibrary? images}) {
    final imagesVersion = images?.version ?? 0;
    _recorded = 0;
    if (identical(items, _items) && imagesVersion == _imagesVersion) return;
    final imagesChanged = imagesVersion != _imagesVersion;
    final old = LinkedHashMap<BoardItem, _Chunk>.identity();
    for (final c in _chunks) {
      old[c.items.first] = c;
    }
    final next = <_Chunk>[];
    var start = 0;
    for (var i = 0; i < items.length; i++) {
      if (i < items.length - 1 && identityHashCode(items[i]) & 63 != 0) {
        continue;
      }
      final run = items.sublist(start, i + 1);
      final same = old[run.first];
      if (same != null &&
          _sameItems(same.items, run) &&
          !(imagesChanged && same.hasImages)) {
        old.remove(run.first);
        next.add(same);
      } else {
        next.add(_Chunk.record(run, images));
        _recorded++;
      }
      start = i + 1;
    }
    for (final c in old.values) {
      c.dispose();
    }
    _chunks
      ..clear()
      ..addAll(next);
    _items = items;
    _imagesVersion = imagesVersion;
  }

  /// Draws the chunks that reach into [visible] (page coordinates) and returns
  /// how many were drawn.
  int paint(Canvas canvas, Rect visible) {
    var drawn = 0;
    for (final c in _chunks) {
      if (c.bounds.overlaps(visible)) {
        canvas.drawPicture(c.picture);
        drawn++;
      }
    }
    return drawn;
  }

  void dispose() {
    for (final c in _chunks) {
      c.dispose();
    }
    _chunks.clear();
    _items = null;
  }
}

bool _sameItems(List<BoardItem> a, List<BoardItem> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (!identical(a[i], b[i])) return false;
  }
  return true;
}

/// Everything [item] may paint, with room for what reaches past its outline:
/// a thick pen pressed hard, sharp corners of thick shapes, a note's shadow.
Rect _reach(BoardItem item) => switch (item) {
  Stroke() => item.bounds.inflate(item.width * 0.4 + 1),
  ShapeItem() => item.wholeBounds.inflate(item.width * 2 + 1),
  LineItem() => item.wholeBounds.inflate(item.width + 1),
  NoteItem() => item.bounds.inflate(24),
  _ => item.bounds.inflate(4),
};

class _Chunk {
  _Chunk(this.items, this.picture, this.bounds, this.hasImages);

  factory _Chunk.record(List<BoardItem> items, ImageLibrary? images) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    Rect? bounds;
    var hasImages = false;
    for (final item in items) {
      paintItem(canvas, item, images: images);
      final r = _reach(item);
      bounds = bounds?.expandToInclude(r) ?? r;
      hasImages |= item is ImageItem;
    }
    return _Chunk(items, recorder.endRecording(), bounds!, hasImages);
  }

  final List<BoardItem> items;
  final ui.Picture picture;
  final Rect bounds;
  final bool hasImages;

  void dispose() => picture.dispose();
}
