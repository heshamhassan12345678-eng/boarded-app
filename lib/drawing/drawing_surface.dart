import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../tools/tool.dart';
import 'colour_sampler.dart';
import 'erasers.dart';
import 'geometry.dart';
import 'page_content.dart';
import 'items.dart';
import 'image_library.dart';
import 'item_painter.dart';
import 'zoom_pan.dart';

/// A page you can draw on: pen, highlighter, the three erasers, and moving and
/// zooming. It is the same widget for the board and (later) for PDF pages, so the
/// one toolbar works on both sides of the split screen.
///
/// Input:
///  * one finger, a stylus or the left mouse button use the chosen tool;
///  * two fingers zoom and move (the first finger's line is dropped);
///  * once a stylus has been used, fingers only move and zoom (palm rejection),
///    and touches are ignored while the stylus is down;
///  * the back of a stylus erases whole strokes;
///  * right or middle mouse button, the mouse wheel and trackpads move; Ctrl or
///    Cmd + wheel zooms.
class DrawingSurface extends StatefulWidget {
  const DrawingSurface({
    super.key,
    required this.content,
    required this.viewport,
    required this.tools,
    this.images,
    this.onTouched,
  });

  final PageContent content;
  final ZoomPan viewport;
  final ToolController tools;

  /// Pictures on the page; null when the page has none to show.
  final ImageLibrary? images;

  /// Called when a pointer goes down on the surface (e.g. to close open panels).
  final VoidCallback? onTouched;

  /// Eraser sizes on screen, whatever the zoom.
  static const double partEraserRadius = 10;
  static const double pixelEraserRadius = 14;

  @override
  State<DrawingSurface> createState() => _DrawingSurfaceState();
}

class _DrawingSurfaceState extends State<DrawingSurface> {
  final Map<int, Offset> _touches = {};
  int? _stylusDown;
  bool _stylusSeen = false;
  _Action? _action;
  int? _actionPointer;
  _Pinch? _pinch;
  bool _waitForAllUp = false;
  double _panZoomScale = 1;
  final _Live _live = _Live();
  final _InkCache _ink = _InkCache();

  ZoomPan get _view => widget.viewport;

  @override
  void didUpdateWidget(DrawingSurface old) {
    super.didUpdateWidget(old);
    if (old.content != widget.content || old.viewport != widget.viewport) {
      _cancelAction();
    }
  }

  @override
  void dispose() {
    _live.dispose();
    _ink.dispose();
    super.dispose();
  }

  static double _pressure(PointerEvent e) {
    final range = e.pressureMax - e.pressureMin;
    if (range <= 0) return 0.5;
    return ((e.pressure - e.pressureMin) / range).clamp(0.0, 1.0);
  }

  void _down(PointerDownEvent e) {
    widget.onTouched?.call();
    final dropFor = widget.tools.eyedropperFor;
    if (dropFor != null) {
      _pickColour(e.localPosition, dropFor);
      return;
    }
    switch (e.kind) {
      case PointerDeviceKind.stylus || PointerDeviceKind.invertedStylus:
        _stylusSeen = true;
        _stylusDown = e.pointer;
        _endPinch();
        _cancelAction();
        _start(e, eraser: e.kind == PointerDeviceKind.invertedStylus);
      case PointerDeviceKind.mouse:
        if (e.buttons & kPrimaryButton != 0) {
          _start(e);
        } else {
          _begin(e.pointer, _PanAction(this, e.localPosition));
        }
      default: // touch and anything touch-like
        if (_stylusDown != null) return; // a palm while writing
        _touches[e.pointer] = e.localPosition;
        if (_touches.length == 2) {
          _cancelAction();
          _pinch = _Pinch(_touches.keys.toList(), _touches);
        } else if (_touches.length == 1 && !_waitForAllUp) {
          if (_stylusSeen) {
            _begin(e.pointer, _PanAction(this, e.localPosition));
          } else {
            _start(e);
          }
        }
    }
  }

  /// Eyedropper: the colour under (or nearest to) the tap becomes [tool]'s ink.
  Future<void> _pickColour(Offset screen, Tool tool) async {
    widget.tools.eyedropperFor = null;
    final colour = await sampleColour(
      widget.content.items,
      _view.toPage(screen),
      radius: 6 / _view.scale,
      images: widget.images,
    );
    widget.tools
      ..addCustomColour(colour)
      ..setColourOf(tool, colour);
  }

  void _start(PointerDownEvent e, {bool eraser = false}) {
    final tools = widget.tools;
    final stylus = e.kind == PointerDeviceKind.stylus;
    final _Action action = switch (eraser ? Tool.eraser : tools.tool) {
      Tool.pen => _StrokeAction(
        this,
        StrokeKind.pen,
        tools.penColor,
        tools.penWidth,
        stylus,
      ),
      Tool.marker => _StrokeAction(
        this,
        StrokeKind.highlighter,
        tools.markerColor,
        tools.markerWidth,
        false,
      ),
      Tool.eraser => _EraseAction(
        this,
        eraser ? EraserMode.part : tools.eraserMode,
      ),
      Tool.shapes => _ShapeAction(this, _shapeMaker(tools), tapSize: 120),
      Tool.arrow => _ShapeAction(
        this,
        (a, b) => LineItem(
          a: a,
          b: b,
          color: tools.arrowColor,
          width: tools.arrowWidth,
          endTip: true,
          startTip: tools.arrowBothEnds,
        ),
      ),
      _ => _PanAction(
        this,
        e.localPosition,
      ), // tools still to come move the board
    };
    _begin(e.pointer, action);
    action.start(e.localPosition, _pressure(e));
  }

  /// Makes the chosen shape (or line, or arrow) from corner [a] to corner [b].
  static BoardItem Function(Offset a, Offset b) _shapeMaker(
    ToolController tools,
  ) {
    final shape = tools.shape, colour = tools.penColor;
    final width = tools.penWidth < 2 ? 2.0 : tools.penWidth;
    final kind = shape.kind;
    if (kind == null) {
      return (a, b) => LineItem(
        a: a,
        b: b,
        color: colour,
        width: width,
        endTip: shape.endTip,
        curve: shape.curve,
      );
    }
    return (a, b) => ShapeItem(
      kind: kind,
      a: a,
      b: b,
      color: colour,
      width: width,
      filled: tools.shapeFilled,
    );
  }

  void _begin(int pointer, _Action action) {
    _action = action;
    _actionPointer = pointer;
  }

  void _move(PointerMoveEvent e) {
    if (_touches.containsKey(e.pointer)) _touches[e.pointer] = e.localPosition;
    final pinch = _pinch;
    if (pinch != null && pinch.ids.contains(e.pointer)) {
      pinch.update(_touches, _view);
      return;
    }
    if (e.pointer == _actionPointer) {
      _action!.move(e.localPosition, _pressure(e));
    }
  }

  void _up(PointerEvent e, {required bool cancelled}) {
    if (e.pointer == _stylusDown) _stylusDown = null;
    final wasTouch = _touches.remove(e.pointer) != null;
    if (_pinch != null && wasTouch) {
      _endPinch();
    } else if (e.pointer == _actionPointer) {
      cancelled ? _action!.cancel() : _action!.end();
      _action = null;
      _actionPointer = null;
    }
    if (_touches.isEmpty) _waitForAllUp = false;
  }

  void _endPinch() {
    if (_pinch == null) return;
    _pinch = null;
    _waitForAllUp = _touches.isNotEmpty; // the finger still down does nothing
  }

  void _cancelAction() {
    _action?.cancel();
    _action = null;
    _actionPointer = null;
  }

  void _signal(PointerSignalEvent e) {
    if (e is PointerScrollEvent) {
      final keys = HardwareKeyboard.instance;
      if (keys.isControlPressed || keys.isMetaPressed) {
        _view.zoomAt(e.localPosition, math.exp(-e.scrollDelta.dy / 300));
      } else {
        _view.panBy(-e.scrollDelta);
      }
    } else if (e is PointerScaleEvent) {
      _view.zoomAt(e.localPosition, e.scale);
    }
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: _down,
    onPointerMove: _move,
    onPointerUp: (e) => _up(e, cancelled: false),
    onPointerCancel: (e) => _up(e, cancelled: true),
    onPointerSignal: _signal,
    onPointerPanZoomStart: (_) => _panZoomScale = 1,
    onPointerPanZoomUpdate: (e) {
      _view.panBy(e.localPanDelta);
      _view.zoomAt(e.localPosition, e.scale / _panZoomScale);
      _panZoomScale = e.scale;
    },
    child: ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: CustomPaint(
              painter: _InkPainter(widget.content, _view, _ink, widget.images),
            ),
          ),
          RepaintBoundary(
            child: CustomPaint(painter: _LivePainter(_live, _view)),
          ),
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// What a pointer is doing.

abstract class _Action {
  void start(Offset screen, double pressure) {}
  void move(Offset screen, double pressure);
  void end();
  void cancel();
}

class _StrokeAction extends _Action {
  _StrokeAction(this.s, this.kind, this.color, this.width, this.withPressure);

  final _DrawingSurfaceState s;
  final StrokeKind kind;
  final Color color;
  final double width;
  final bool withPressure;
  final List<Offset> points = [];
  final List<double> pressures = [];

  Stroke _stroke(List<Offset> p, List<double>? pr) =>
      Stroke(kind: kind, color: color, width: width, points: p, pressures: pr);

  @override
  void start(Offset screen, double pressure) {
    points.add(s._view.toPage(screen));
    pressures.add(pressure);
    s._live.show(item: _stroke(points, withPressure ? pressures : null));
  }

  @override
  void move(Offset screen, double pressure) {
    final p = s._view.toPage(screen);
    if ((p - points.last).distance * s._view.scale < 0.75) {
      return; // under a pixel
    }
    points.add(p);
    pressures.add(pressure);
    s._live.show(item: _stroke(points, withPressure ? pressures : null));
  }

  @override
  void end() {
    // Drop points that do not change the line by a third of a screen pixel.
    final keep = simplifyIndices(points, 0.3 / s._view.scale);
    s.widget.content.add(
      _stroke([
        for (final i in keep) points[i],
      ], withPressure ? [for (final i in keep) pressures[i]] : null),
    );
    s._live.clear();
  }

  @override
  void cancel() => s._live.clear();
}

class _EraseAction extends _Action {
  _EraseAction(this.s, this.mode) : before = s.widget.content.items;

  final _DrawingSurfaceState s;
  final EraserMode mode;
  final List<BoardItem> before;
  Offset? _last;
  final List<Offset> _lasso = [];

  double get _screenRadius => mode == EraserMode.pixel
      ? DrawingSurface.pixelEraserRadius
      : DrawingSurface.partEraserRadius;

  void _rub(Offset from, Offset to) {
    final content = s.widget.content, r = _screenRadius / s._view.scale;
    content.preview(
      mode == EraserMode.pixel
          ? eraseAlong(content.items, from, to, r)
          : eraseWhole(content.items, from, to, r),
    );
  }

  @override
  void start(Offset screen, double pressure) => move(screen, pressure);

  @override
  void move(Offset screen, double pressure) {
    final p = s._view.toPage(screen);
    if (mode == EraserMode.lasso) {
      if (_lasso.isEmpty || (p - _lasso.last).distance * s._view.scale >= 2) {
        _lasso.add(p);
      }
      s._live.show(lasso: [for (final q in _lasso) s._view.toScreen(q)]);
      return;
    }
    _rub(_last ?? p, p);
    _last = p;
    s._live.show(eraserAt: screen, eraserRadius: _screenRadius);
  }

  @override
  void end() {
    final content = s.widget.content;
    if (mode == EraserMode.lasso) {
      content.preview(eraseInside(content.items, _lasso));
    }
    content.commit(before);
    s._live.clear();
  }

  @override
  void cancel() {
    s.widget.content.preview(before);
    s._live.clear();
  }
}

/// Shapes and arrows: drag from one corner to the other. A tap places a shape of
/// [tapSize] screen pixels (when given); arrows need a drag.
class _ShapeAction extends _Action {
  _ShapeAction(this.s, this.make, {this.tapSize});

  final _DrawingSurfaceState s;
  final BoardItem Function(Offset a, Offset b) make;
  final double? tapSize;
  Offset? _a, _b;

  @override
  void start(Offset screen, double pressure) =>
      _a = _b = s._view.toPage(screen);

  @override
  void move(Offset screen, double pressure) {
    _b = s._view.toPage(screen);
    s._live.show(item: make(_a!, _b!));
  }

  @override
  void end() {
    final a = _a!, b = _b!;
    final dragged = (b - a).distance * s._view.scale >= 6;
    if (dragged) {
      s.widget.content.add(make(a, b));
    } else if (tapSize != null) {
      final half = Offset(tapSize!, tapSize!) / (2 * s._view.scale);
      s.widget.content.add(make(a - half, a + half));
    }
    s._live.clear();
  }

  @override
  void cancel() => s._live.clear();
}

class _PanAction extends _Action {
  _PanAction(this.s, this._last);

  final _DrawingSurfaceState s;
  Offset _last;

  @override
  void move(Offset screen, double pressure) {
    s._view.panBy(screen - _last);
    _last = screen;
  }

  @override
  void end() {}

  @override
  void cancel() {}
}

class _Pinch {
  _Pinch(this.ids, Map<int, Offset> touches) {
    _remember(touches);
  }

  final List<int> ids;
  late Offset _centre;
  late double _distance;

  void _remember(Map<int, Offset> t) {
    final a = t[ids[0]]!, b = t[ids[1]]!;
    _centre = Offset.lerp(a, b, 0.5)!;
    _distance = (a - b).distance;
  }

  void update(Map<int, Offset> t, ZoomPan view) {
    final oldCentre = _centre, oldDistance = _distance;
    _remember(t);
    view.panBy(_centre - oldCentre);
    if (oldDistance > 0) view.zoomAt(_centre, _distance / oldDistance);
  }
}

// ---------------------------------------------------------------------------
// Painting.

/// What is being drawn right now (not yet on the page).
class _Live extends ChangeNotifier {
  BoardItem? item;
  Offset? eraserAt;
  double eraserRadius = 0;
  List<Offset> lasso = const [];

  void show({
    BoardItem? item,
    Offset? eraserAt,
    double eraserRadius = 0,
    List<Offset> lasso = const [],
  }) {
    this.item = item;
    this.eraserAt = eraserAt;
    this.eraserRadius = eraserRadius;
    this.lasso = lasso;
    notifyListeners();
  }

  void clear() => show();
}

/// The page's strokes recorded once into a Picture and replayed until they change.
class _InkCache {
  PageContent? _content;
  int _revision = -1;
  ui.Picture? _picture;

  int _imagesVersion = -1;

  ui.Picture pictureFor(PageContent content, ImageLibrary? images) {
    final imagesVersion = images?.version ?? 0;
    if (_picture != null &&
        identical(content, _content) &&
        content.revision == _revision &&
        imagesVersion == _imagesVersion) {
      return _picture!;
    }
    _picture?.dispose();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    for (final item in content.items) {
      paintItem(canvas, item, images: images);
    }
    _content = content;
    _revision = content.revision;
    _imagesVersion = imagesVersion;
    return _picture = recorder.endRecording();
  }

  void dispose() => _picture?.dispose();
}

class _InkPainter extends CustomPainter {
  _InkPainter(this.content, this.view, this.cache, this.images)
    : super(repaint: Listenable.merge([content, view, ?images]));

  final PageContent content;
  final ZoomPan view;
  final _InkCache cache;
  final ImageLibrary? images;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..translate(view.offset.dx, view.offset.dy)
      ..scale(view.scale)
      ..drawPicture(cache.pictureFor(content, images))
      ..restore();
  }

  @override
  bool shouldRepaint(_InkPainter old) =>
      !identical(old.content, content) || !identical(old.view, view);
}

class _LivePainter extends CustomPainter {
  _LivePainter(this.live, this.view)
    : super(repaint: Listenable.merge([live, view]));

  final _Live live;
  final ZoomPan view;

  @override
  void paint(Canvas canvas, Size size) {
    final item = live.item;
    if (item != null) {
      canvas
        ..save()
        ..translate(view.offset.dx, view.offset.dy)
        ..scale(view.scale);
      paintItem(canvas, item);
      canvas.restore();
    }
    final at = live.eraserAt;
    if (at != null) {
      canvas
        ..drawCircle(
          at,
          live.eraserRadius,
          Paint()..color = const Color(0x22000000),
        )
        ..drawCircle(
          at,
          live.eraserRadius,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = const Color(0x99000000),
        );
    }
    if (live.lasso.length > 1) {
      final path = Path()..addPolygon(live.lasso, true);
      canvas
        ..drawPath(path, Paint()..color = const Color(0x144C8DFF))
        ..drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = const Color(0xFF4C8DFF),
        );
    }
  }

  @override
  bool shouldRepaint(_LivePainter old) =>
      !identical(old.live, live) || !identical(old.view, view);
}
