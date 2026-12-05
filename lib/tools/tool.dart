import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';

import 'palette.dart';

/// The tools on the left toolbar, top to bottom as in the concept.
enum Tool {
  select('Select'),
  hand('Hand'),
  pen('Pen'),
  marker('Marker'),
  eraser('Eraser'),
  ruler('Ruler'),
  text('Text'),
  shapes('Shapes'),
  arrow('Arrow'),
  more('More tools');

  const Tool(this.label);

  final String label;

  /// Built so far; the others say when they arrive (see docs/PLAN.md).
  bool get ready => switch (this) {
    Tool.hand || Tool.pen || Tool.marker || Tool.eraser => true,
    _ => false,
  };
}

/// The three eraser types from the concept.
enum EraserMode {
  part('Part eraser', 'Removes a whole stroke or shape'),
  lasso('Lasso eraser', 'Removes what you draw a loop around'),
  pixel('Pixel eraser', 'Rubs out only where it touches');

  const EraserMode(this.label, this.detail);

  final String label;
  final String detail;
}

/// Which tool is chosen and the colours of the pen and marker.
class ToolController extends ChangeNotifier {
  ToolController({
    this._penColor = defaultPenColour,
    this._markerColor = defaultHighlighterColour,
  });

  /// The pen is ready when the app opens, so a teacher can write straight away.
  Tool _tool = Tool.pen;
  Color _penColor;
  Color _markerColor;

  Tool get tool => _tool;
  Color get penColor => _penColor;
  Color get markerColor => _markerColor;

  EraserMode _eraserMode = EraserMode.part;
  EraserMode get eraserMode => _eraserMode;
  set eraserMode(EraserMode mode) {
    if (mode == _eraserMode) return;
    _eraserMode = mode;
    notifyListeners();
  }

  /// Line widths in page units (pixels at 100% zoom).
  double penWidth = 3;
  double markerWidth = 22;

  void choose(Tool tool) {
    if (tool == _tool) return;
    _tool = tool;
    notifyListeners();
  }

  set penColor(Color color) {
    if (color == _penColor) return;
    _penColor = color;
    notifyListeners();
  }

  set markerColor(Color color) {
    if (color == _markerColor) return;
    _markerColor = color;
    notifyListeners();
  }
}
