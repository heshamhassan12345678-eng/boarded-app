import 'package:flutter/foundation.dart';

/// One page of the board. Strokes, shapes and text arrive with the drawing milestone.
class BoardPage {}

/// The pages of the main board and which one is showing.
///
/// Concept rules for the page button (bottom right):
///  * "If no page before, does nothing."
///  * "If no page after, makes a new one."
class BoardDocument extends ChangeNotifier {
  BoardDocument() : _pages = [BoardPage()];

  final List<BoardPage> _pages;
  int _index = 0;

  int get pageCount => _pages.length;
  int get pageIndex => _index;
  BoardPage get currentPage => _pages[_index];
  BoardPage pageAt(int index) => _pages[index];

  void previousPage() {
    if (_index == 0) return;
    _index--;
    notifyListeners();
  }

  void nextPage() {
    if (_index == _pages.length - 1) _pages.add(BoardPage());
    _index++;
    notifyListeners();
  }
}
