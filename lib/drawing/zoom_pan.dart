import 'dart:math' as math;
import 'dart:ui' show Offset, Size;

import 'package:flutter/foundation.dart';

/// Rules a view must keep to, for a pane of a given size (the PDF's: always
/// centred left to right, zoom between "1.5 pages tall" and "fills the width").
abstract class ViewLimits {
  const ViewLimits();

  double minScale(Size pane);
  double maxScale(Size pane);

  /// [offset] moved, if needed, to follow the rules at [scale].
  Offset fix(double scale, Offset offset, Size pane);
}

/// How a page is shown: zoom ([scale]) and position ([offset]).
/// screen = page × scale + offset.
class ZoomPan extends ChangeNotifier {
  ZoomPan({double scale = 1, this._offset = Offset.zero, this.limits})
    : _scale = scale.clamp(minScale, maxScale);

  static const double minScale = 0.25;
  static const double maxScale = 4;

  /// Extra rules for this view (null: free, between [minScale] and [maxScale]).
  final ViewLimits? limits;

  double _scale;
  Offset _offset;

  /// The size of the pane the view is shown in (null until it is laid out).
  Size? _pane;

  double get scale => _scale;
  Offset get offset => _offset;

  Offset toPage(Offset screen) => (screen - _offset) / _scale;
  Offset toScreen(Offset page) => page * _scale + _offset;

  double get _min {
    final pane = _pane, l = limits;
    if (pane == null || l == null) return minScale;
    return math.min(l.minScale(pane), l.maxScale(pane));
  }

  double get _max {
    final pane = _pane, l = limits;
    if (pane == null || l == null) return maxScale;
    return l.maxScale(pane);
  }

  double _clamp(double s) => s.clamp(_min, _max);

  Offset _fix(double scale, Offset offset) {
    final pane = _pane, l = limits;
    return pane == null || l == null ? offset : l.fix(scale, offset, pane);
  }

  /// Zooms by [factor] keeping the page point under [focal] where it is (as
  /// far as the [limits] allow).
  void zoomAt(Offset focal, double factor) {
    final next = _clamp(_scale * factor);
    if (next == _scale) return;
    final under = toPage(focal);
    _scale = next;
    _offset = _fix(next, focal - under * next);
    notifyListeners();
  }

  void panBy(Offset delta) {
    if (delta == Offset.zero) return;
    final next = _fix(_scale, _offset + delta);
    if (next == _offset) return;
    _offset = next;
    notifyListeners();
  }

  /// Back to 100%, keeping the page point under [centre] where it is.
  void resetZoom(Offset centre) {
    if (_scale == 1) return;
    final under = toPage(centre);
    _scale = _clamp(1);
    _offset = _fix(_scale, centre - under * _scale);
    notifyListeners();
  }

  void setView(double scale, Offset offset) {
    _scale = _clamp(scale);
    _offset = _fix(_scale, offset);
    notifyListeners();
  }

  /// The pane is now [size]: what was in the middle left to right stays in
  /// the middle, and the top stays where it is (so the on-screen keyboard,
  /// which makes the pane shorter, moves nothing), then the [limits] apply.
  /// When the limits change the zoom, it grows from the pane's middle.
  /// Does not notify (it is called while laying out); true when the view
  /// changed, so the caller can [announce] it.
  bool resize(Size size) {
    final old = _pane;
    if (old == size) return false;
    _pane = size;
    final scale0 = _scale, offset0 = _offset;
    final next = _clamp(_scale);
    if (old != null || next != _scale) {
      final from = old ?? size;
      final zoomed = next != _scale;
      final under = toPage(
        Offset(from.width / 2, zoomed ? from.height / 2 : 0),
      );
      _scale = next;
      _offset =
          Offset(size.width / 2, zoomed ? size.height / 2 : 0) - under * next;
    }
    _offset = _fix(_scale, _offset);
    return _scale != scale0 || _offset != offset0;
  }

  /// Tells the listeners about a change made by [resize].
  void announce() => notifyListeners();
}
