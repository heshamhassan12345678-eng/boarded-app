import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:ui' show Canvas, Offset, Paint, Rect, Size, FilterQuality;

import 'package:flutter/foundation.dart';

import 'items.dart';
import 'zoom_pan.dart';

/// The ink on screen as one picture, so moving, zooming and finishing a line do
/// not draw the whole page again.
///
/// The picture covers the screen and a margin around it, at the screen's own
/// pixels. While the page moves or zooms it is shifted and scaled (a moment of
/// softness while zooming); 150 ms after the movement stops the page is drawn
/// sharp again. A line added to the page is drawn on top of the picture. Any
/// other change (erasing, undo, moving a selection) draws the ink directly until
/// things have been still for 150 ms.
class InkSnapshot extends ChangeNotifier {
  InkSnapshot({
    this.maxSide = 4096,
    this.settle = const Duration(milliseconds: 150),
  });

  /// The largest picture side, in pixels (a safe size for every graphics chip).
  final int maxSide;
  final Duration settle;

  /// Lines added on top of a picture before a new picture is taken.
  static const int maxAdded = 64;

  /// The share of the screen added on each side, to move into without a new picture.
  static const double margin = 0.25;

  _Snap? _snap;
  Timer? _timer;
  bool _moving = false;
  bool _churning = false;
  int _taken = 0;

  /// The page is moving or zooming (the picture is shifted, not redrawn).
  bool get moving => _moving;

  /// How many pictures have been taken (tests, benchmarks).
  @visibleForTesting
  int get taken => _taken;

  /// The view moved or zoomed.
  void viewChanged() {
    _moving = true;
    _restart();
  }

  /// The page's items changed to [items]. Lines added at the end keep the
  /// picture; any other change draws the ink directly until things settle.
  void contentChanged(List<BoardItem> items) {
    final snap = _snap;
    if (snap == null || _added(snap, items) != null) return;
    _drop();
    _churning = true;
    _restart();
  }

  void _restart() {
    _timer?.cancel();
    _timer = Timer(settle, () {
      _timer = null;
      _moving = false;
      _churning = false;
      notifyListeners();
    });
  }

  /// How many items were added after the picture's, or null when [items] is not
  /// the picture's items with more at the end.
  int? _added(_Snap snap, List<BoardItem> items) {
    final old = snap.items;
    if (identical(old, items)) return 0;
    if (items.length < old.length) return null;
    for (var i = old.length - 1; i >= 0; i--) {
      if (!identical(old[i], items[i])) return null;
    }
    return items.length - old.length;
  }

  /// Paints the ink of [items] for [view] on a canvas [size] big (logical
  /// pixels, [dpr] screen pixels each). [drawInk] draws all the ink that reaches
  /// into a page rect, in page coordinates; [drawItem] draws one item.
  void paint(
    Canvas canvas,
    Size size, {
    required ZoomPan view,
    required double dpr,
    required List<BoardItem> items,
    int imagesVersion = 0,
    required void Function(Canvas canvas, Rect visible) drawInk,
    required void Function(Canvas canvas, BoardItem item) drawItem,
  }) {
    final width = (size.width * dpr).ceil(),
        height = (size.height * dpr).ceil();
    if (_churning ||
        width > maxSide ||
        height > maxSide ||
        width * height == 0) {
      _drop();
      _direct(canvas, size, view, drawInk);
      return;
    }
    var snap = _snap;
    final added = snap == null ? null : _added(snap, items);
    final usable =
        snap != null &&
        added != null &&
        added <= maxAdded &&
        snap.imagesVersion == imagesVersion &&
        snap.dpr == dpr &&
        snap.covers(size, view) &&
        (_moving ? snap.closeInScale(view) : snap.sharpAt(view));
    if (!usable) {
      _drop();
      snap = _snap = _take(
        width,
        height,
        view,
        dpr,
        items,
        imagesVersion,
        drawInk,
      );
      _taken++;
    }
    snap.draw(canvas, view, smooth: _moving);
    final first = snap.items.length;
    if (items.length > first) {
      canvas
        ..save()
        ..translate(view.offset.dx, view.offset.dy)
        ..scale(view.scale);
      for (var i = first; i < items.length; i++) {
        drawItem(canvas, items[i]);
      }
      canvas.restore();
    }
  }

  void _direct(
    Canvas canvas,
    Size size,
    ZoomPan view,
    void Function(Canvas canvas, Rect visible) drawInk,
  ) {
    final visible = Rect.fromPoints(
      view.toPage(Offset.zero),
      view.toPage(Offset(size.width, size.height)),
    );
    canvas
      ..save()
      ..translate(view.offset.dx, view.offset.dy)
      ..scale(view.scale);
    drawInk(canvas, visible);
    canvas.restore();
  }

  _Snap _take(
    int width,
    int height,
    ZoomPan view,
    double dpr,
    List<BoardItem> items,
    int imagesVersion,
    void Function(Canvas canvas, Rect visible) drawInk,
  ) {
    final mx = math.min((width * margin).round(), (maxSide - width) ~/ 2);
    final my = math.min((height * margin).round(), (maxSide - height) ~/ 2);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..translate(mx.toDouble(), my.toDouble())
      ..scale(dpr)
      ..translate(view.offset.dx, view.offset.dy)
      ..scale(view.scale);
    Offset page(double x, double y) => view.toPage(Offset(x, y) / dpr);
    drawInk(
      canvas,
      Rect.fromPoints(
        page(-mx.toDouble(), -my.toDouble()),
        page((width + mx).toDouble(), (height + my).toDouble()),
      ),
    );
    final picture = recorder.endRecording();
    final image = picture.toImageSync(width + 2 * mx, height + 2 * my);
    picture.dispose();
    return _Snap(
      image: image,
      scale: view.scale,
      offset: view.offset,
      dpr: dpr,
      mx: mx,
      my: my,
      items: items,
      imagesVersion: imagesVersion,
    );
  }

  /// Lets go of the picture (it is not needed for now).
  void clear() => _drop();

  void _drop() {
    _snap?.image.dispose();
    _snap = null;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _drop();
    super.dispose();
  }
}

class _Snap {
  _Snap({
    required this.image,
    required this.scale,
    required this.offset,
    required this.dpr,
    required this.mx,
    required this.my,
    required this.items,
    required this.imagesVersion,
  });

  final ui.Image image;

  /// The view the picture was taken at.
  final double scale;
  final Offset offset;
  final double dpr;

  /// The margin around the screen, in picture pixels.
  final int mx, my;
  final List<BoardItem> items;
  final int imagesVersion;

  /// Where the screen point [screen] of [view] falls on the picture.
  Offset _onPicture(Offset screen, ZoomPan view) {
    final page = view.toPage(screen);
    return (page * scale + offset) * dpr + Offset(mx.toDouble(), my.toDouble());
  }

  bool covers(Size size, ZoomPan view) {
    final a = _onPicture(Offset.zero, view);
    final b = _onPicture(Offset(size.width, size.height), view);
    const slack = 0.5;
    return a.dx >= -slack &&
        a.dy >= -slack &&
        b.dx <= image.width + slack &&
        b.dy <= image.height + slack;
  }

  /// Not so far zoomed from the picture that it looks too soft or too coarse.
  bool closeInScale(ZoomPan view) {
    final ratio = view.scale / scale;
    return ratio >= 0.5 && ratio <= 2;
  }

  /// Drawn as it is, the picture is as sharp as drawing the ink: same zoom, and
  /// moved by whole screen pixels.
  bool sharpAt(ZoomPan view) {
    if (view.scale != scale) return false;
    final shift = (view.offset - offset) * dpr;
    bool whole(double v) => (v - v.roundToDouble()).abs() < 0.01;
    return whole(shift.dx) && whole(shift.dy);
  }

  void draw(Canvas canvas, ZoomPan view, {required bool smooth}) {
    canvas
      ..save()
      ..translate(view.offset.dx, view.offset.dy)
      ..scale(view.scale / scale)
      ..translate(-offset.dx, -offset.dy)
      ..scale(1 / dpr)
      ..translate(-mx.toDouble(), -my.toDouble())
      ..drawImage(
        image,
        Offset.zero,
        Paint()
          ..filterQuality = smooth ? FilterQuality.low : FilterQuality.none,
      )
      ..restore();
  }
}
