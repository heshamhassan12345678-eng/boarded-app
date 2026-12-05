import 'dart:ui' show Offset, Rect;

import 'package:flutter/foundation.dart';

import 'items.dart';
import 'page_content.dart';

/// The items chosen with the select tool (by identity: items are immutable, so a
/// moved item is a new object and the selection follows it).
class Selection extends ChangeNotifier {
  Set<BoardItem> _items = {};

  Set<BoardItem> get items => Set.unmodifiable(_items);
  bool get isEmpty => _items.isEmpty;

  void set(Iterable<BoardItem> items) {
    _items = items.toSet();
    notifyListeners();
  }

  void clear() {
    if (_items.isEmpty) return;
    _items = {};
    notifyListeners();
  }

  /// Drops items that are no longer on the page (after undo, erasing...).
  void keepOnly(List<BoardItem> pageItems) {
    final present = Set<BoardItem>.identity()..addAll(pageItems);
    if (_items.every(present.contains)) return;
    _items = _items.where(present.contains).toSet();
    notifyListeners();
  }

  /// The area covered by the selection, in page coordinates.
  Rect? get bounds {
    Rect? r;
    for (final item in _items) {
      r = r == null ? item.bounds : r.expandToInclude(item.bounds);
    }
    return r;
  }

  /// Removes the selection from [page] in one undo step.
  void deleteFrom(PageContent page) {
    if (_items.isEmpty) return;
    final before = page.items;
    page
      ..preview([
        for (final i in before)
          if (!_items.contains(i)) i,
      ])
      ..commit(before);
    clear();
  }

  /// Copies the selection, [offset] away, and selects the copies (one undo step).
  void duplicateIn(PageContent page, Offset offset) {
    if (_items.isEmpty) return;
    final before = page.items;
    final copies = [
      for (final i in before)
        if (_items.contains(i)) i.transformed(delta: offset),
    ];
    page
      ..preview([...before, ...copies])
      ..commit(before);
    set(copies);
  }
}
