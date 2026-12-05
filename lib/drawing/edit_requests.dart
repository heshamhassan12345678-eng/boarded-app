import 'package:flutter/foundation.dart';

import 'items.dart';

/// Asks a drawing surface to start typing in an item it shows (a new sticky note).
class EditRequests extends ChangeNotifier {
  BoardItem? _pending;

  void edit(BoardItem item) {
    _pending = item;
    notifyListeners();
  }

  /// The item waiting to be edited, once.
  BoardItem? take() {
    final item = _pending;
    _pending = null;
    return item;
  }
}
