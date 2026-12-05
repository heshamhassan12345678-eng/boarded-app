import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';

import '../drawing/items.dart';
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
    Tool.hand ||
    Tool.select ||
    Tool.text ||
    Tool.pen ||
    Tool.marker ||
    Tool.eraser ||
    Tool.shapes ||
    Tool.arrow ||
    Tool.more => true,
    _ => false,
  };
}

/// The three eraser types from the concept.
enum EraserMode {
  part('Part eraser', 'Removes a whole stroke or shape'),
  lasso('Lasso eraser', 'Removes what you draw a loop around'),
  pixel('Pixel eraser', 'Rubs out lines and shapes where it touches');

  const EraserMode(this.label, this.detail);

  final String label;
  final String detail;
}

/// What the shapes tool draws: the concept's grid of 12, then "All shapes".
/// Lines and arrows become [LineItem]s, everything else [ShapeItem]s.
enum ShapeTool {
  rectangle(ShapeKind.rectangle),
  diamond(ShapeKind.diamond),
  ellipse(ShapeKind.ellipse),
  parallelogram(ShapeKind.parallelogram),
  triangle(ShapeKind.triangle),
  star(ShapeKind.star),
  heart(ShapeKind.heart),
  cloud(ShapeKind.cloud),
  line.connector('Line'),
  arrow.connector('Arrow', endTip: true),
  curvedArrow.connector('Curved arrow', endTip: true, curve: 0.25),
  blockArrow(ShapeKind.blockArrow),
  roundedRectangle(ShapeKind.roundedRectangle),
  rightTriangle(ShapeKind.rightTriangle),
  trapezoid(ShapeKind.trapezoid),
  pentagon(ShapeKind.pentagon),
  hexagon(ShapeKind.hexagon),
  octagon(ShapeKind.octagon),
  cross(ShapeKind.cross),
  speechBubble(ShapeKind.speechBubble);

  const ShapeTool(ShapeKind this.kind)
    : _label = null,
      endTip = false,
      curve = 0;
  const ShapeTool.connector(
    String this._label, {
    this.endTip = false,
    this.curve = 0,
  }) : kind = null;

  /// The closed shape, or null for lines and arrows.
  final ShapeKind? kind;
  final String? _label;
  final bool endTip;
  final double curve;

  String get label => _label ?? kind!.label;

  /// The first 12, shown in the panel; the rest appear under "All shapes".
  static List<ShapeTool> get grid => values.sublist(0, 12);
  static List<ShapeTool> get more => values.sublist(12);
}

/// Select tool modes (concept: "Choose from lasso select or part select").
enum SelectMode {
  part('Tap or drag a box to select'),
  lasso('Lasso: cut out what you circle');

  const SelectMode(this.label);
  final String label;
}

/// Everything the tools and their panels remember: which tool is chosen, colours,
/// widths and styles. Every change notifies, so the toolbar and panels redraw.
class ToolController extends ChangeNotifier {
  ToolController({
    this._penColor = defaultPenColour,
    this._markerColor = defaultHighlighterColour,
  });

  /// The pen is ready when the app opens, so a teacher can write straight away.
  Tool _tool = Tool.pen;
  Color _penColor;
  Color _markerColor;
  double _penWidth = 3;
  double _markerWidth = 22;
  EraserMode _eraserMode = EraserMode.part;
  final List<Color> _customColours = [...penCustomDefaults];
  ShapeTool _shape = ShapeTool.rectangle;
  bool _shapeFilled = false;
  double _arrowWidth = 4;
  bool _arrowBothEnds = false;
  Color _arrowColor = const Color(0xFFE53935);
  TextItemStyle _textStyle = const TextItemStyle(size: 28);
  SelectMode _selectMode = SelectMode.part;
  Tool? _eyedropperFor;

  static const double minPenWidth = 1, maxPenWidth = 20;
  static const double minMarkerWidth = 8, maxMarkerWidth = 60;
  static const double minArrowWidth = 1, maxArrowWidth = 20;
  static const int maxCustomColours = 8;

  /// The arrow panel's colours (concept: red, blue, green, and more).
  /// The text panel's colours.
  static const List<Color> textColours = [
    Color(0xFF000000),
    Color(0xFF1E88E5),
    Color(0xFFE53935),
    Color(0xFF43A047),
    Color(0xFF8E24AA),
  ];

  /// Text sizes the panel steps through.
  static const List<double> textSizes = [
    12,
    14,
    16,
    18,
    20,
    24,
    28,
    32,
    40,
    48,
    64,
    80,
    96,
  ];

  static const List<Color> arrowColours = [
    Color(0xFFE53935),
    Color(0xFF1E88E5),
    Color(0xFF43A047),
    Color(0xFF000000),
  ];

  Tool get tool => _tool;
  Color get penColor => _penColor;
  Color get markerColor => _markerColor;

  /// Line widths in page units (pixels at 100% zoom).
  double get penWidth => _penWidth;
  double get markerWidth => _markerWidth;
  EraserMode get eraserMode => _eraserMode;
  List<Color> get customColours => List.unmodifiable(_customColours);
  ShapeTool get shape => _shape;
  bool get shapeFilled => _shapeFilled;
  double get arrowWidth => _arrowWidth;
  bool get arrowBothEnds => _arrowBothEnds;
  Color get arrowColor => _arrowColor;
  TextItemStyle get textStyle => _textStyle;
  SelectMode get selectMode => _selectMode;

  /// Waiting for a tap on the board to pick the colour for this tool's ink.
  Tool? get eyedropperFor => _eyedropperFor;

  void _set(void Function() change) {
    change();
    notifyListeners();
  }

  void choose(Tool tool) {
    if (tool == _tool) return;
    _set(() {
      _tool = tool;
      _eyedropperFor = null;
    });
  }

  set penColor(Color v) => v == _penColor ? null : _set(() => _penColor = v);
  set markerColor(Color v) =>
      v == _markerColor ? null : _set(() => _markerColor = v);
  set penWidth(double v) =>
      _set(() => _penWidth = v.clamp(minPenWidth, maxPenWidth));
  set markerWidth(double v) =>
      _set(() => _markerWidth = v.clamp(minMarkerWidth, maxMarkerWidth));
  set eraserMode(EraserMode v) =>
      v == _eraserMode ? null : _set(() => _eraserMode = v);
  set shape(ShapeTool v) => _set(() => _shape = v);
  set shapeFilled(bool v) => _set(() => _shapeFilled = v);
  set arrowWidth(double v) =>
      _set(() => _arrowWidth = v.clamp(minArrowWidth, maxArrowWidth));
  set arrowBothEnds(bool v) => _set(() => _arrowBothEnds = v);
  set arrowColor(Color v) => _set(() => _arrowColor = v);
  set textStyle(TextItemStyle v) => _set(() => _textStyle = v);
  set selectMode(SelectMode v) => _set(() => _selectMode = v);
  set eyedropperFor(Tool? v) => _set(() => _eyedropperFor = v);

  /// The ink colour of [tool] (pen, marker, arrow, shapes and text use the pen's).
  Color colourOf(Tool tool) => switch (tool) {
    Tool.marker => _markerColor,
    Tool.arrow => _arrowColor,
    _ => _penColor,
  };

  void setColourOf(Tool tool, Color colour) {
    switch (tool) {
      case Tool.marker:
        markerColor = colour;
      case Tool.arrow:
        arrowColor = colour;
      case Tool.text:
        textStyle = _textStyle.copyWith(color: colour);
      default:
        penColor = colour;
    }
  }

  /// Adds a colour to the custom row (newest first, no duplicates, at most 8).
  void addCustomColour(Color colour) => _set(() {
    _customColours
      ..remove(colour)
      ..insert(0, colour);
    if (_customColours.length > maxCustomColours) _customColours.removeLast();
  });
}
