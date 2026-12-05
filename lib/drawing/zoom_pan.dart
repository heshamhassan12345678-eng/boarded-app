import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart';

/// How a page is shown: zoom ([scale]) and position ([offset]).
/// screen = page × scale + offset.
class ZoomPan extends ChangeNotifier {
  ZoomPan({double scale = 1, this._offset = Offset.zero})
    : _scale = scale.clamp(minScale, maxScale);

  static const double minScale = 0.25;
  static const double maxScale = 4;

  double _scale;
  Offset _offset;

  double get scale => _scale;
  Offset get offset => _offset;

  Offset toPage(Offset screen) => (screen - _offset) / _scale;
  Offset toScreen(Offset page) => page * _scale + _offset;

  /// Zooms by [factor] keeping the page point under [focal] where it is.
  void zoomAt(Offset focal, double factor) {
    final next = (_scale * factor).clamp(minScale, maxScale);
    if (next == _scale) return;
    final under = toPage(focal);
    _scale = next;
    _offset = focal - under * next;
    notifyListeners();
  }

  void panBy(Offset delta) {
    if (delta == Offset.zero) return;
    _offset += delta;
    notifyListeners();
  }

  /// Back to 100%, keeping the page point under [centre] where it is.
  void resetZoom(Offset centre) {
    if (_scale == 1) return;
    final under = toPage(centre);
    _scale = 1;
    _offset = centre - under;
    notifyListeners();
  }

  void setView(double scale, Offset offset) {
    _scale = scale.clamp(minScale, maxScale);
    _offset = offset;
    notifyListeners();
  }
}
