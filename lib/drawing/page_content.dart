import 'package:flutter/foundation.dart';

import 'stroke.dart';

/// What is drawn on one page, with its undo and redo history.
///
/// History stores whole item lists. Strokes are immutable and shared between
/// lists, so each step costs one list of references, not a copy of the drawing.
class PageContent extends ChangeNotifier {
  PageContent([List<Stroke> items = const []])
    : _items = List.unmodifiable(items);

  static const int historyLimit = 100;

  List<Stroke> _items;
  final List<List<Stroke>> _undo = [];
  final List<List<Stroke>> _redo = [];
  int _revision = 0;

  List<Stroke> get items => _items;

  /// Changes whenever [items] changes; lets painters cache their work.
  int get revision => _revision;

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  void add(Stroke stroke) {
    final before = _items;
    _set([..._items, stroke]);
    _record(before);
  }

  /// Shows [items] while a gesture (an eraser drag) is still going: no history yet.
  void preview(List<Stroke> items) {
    if (identical(items, _items)) return;
    _set(items);
  }

  /// Ends a gesture that started from [before]: one undo step, if anything changed.
  void commit(List<Stroke> before) {
    if (identical(before, _items)) return;
    _record(before);
    notifyListeners();
  }

  void undo() {
    if (_undo.isEmpty) return;
    _redo.add(_items);
    _set(_undo.removeLast());
  }

  void redo() {
    if (_redo.isEmpty) return;
    _undo.add(_items);
    _set(_redo.removeLast());
  }

  void _set(List<Stroke> items) {
    _items = List.unmodifiable(items);
    _revision++;
    notifyListeners();
  }

  void _record(List<Stroke> before) {
    _undo.add(before);
    if (_undo.length > historyLimit) _undo.removeAt(0);
    _redo.clear();
  }
}
