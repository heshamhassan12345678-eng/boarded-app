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
