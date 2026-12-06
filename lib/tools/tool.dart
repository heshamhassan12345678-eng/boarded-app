import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';

import '../drawing/items.dart';
import 'palette.dart';

/// The tools on the left toolbar, top to bottom as in the concept.
enum Tool {
  select('Select'),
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

/// The groups of the shape panel; each can be folded away.
enum ShapeGroup {
  basic('Basic shapes'),
  flowchart('Flowchart'),
  callouts('Callouts'),
  equations('Equations'),
  quadrant('Quadrant chart'),
  containers('Containers'),
  connectors('Connectors');

  const ShapeGroup(this.label);

  final String label;
}

/// What the shapes tool draws, group by group. Lines and arrows (connectors)
/// become [LineItem]s, everything else [ShapeItem]s. A few entries reuse a shape
/// under the name a flowchart or container uses for it.
enum ShapeTool {
  // Basic shapes
  rectangle(ShapeKind.rectangle),
  ellipse(ShapeKind.ellipse),
  diamond(ShapeKind.diamond),
  parallelogram(ShapeKind.parallelogram),
  triangle(ShapeKind.triangle),
  hexagon(ShapeKind.hexagon),
  cloud(ShapeKind.cloud),
  doubleArrow(ShapeKind.doubleArrow),
  blockArrow(ShapeKind.blockArrow),
  leftArrow(ShapeKind.leftArrow),
  octagon(ShapeKind.octagon),
  star(ShapeKind.star),
  pentagon(ShapeKind.pentagon),
  heart(ShapeKind.heart),
  decagon(ShapeKind.decagon),
  cube(ShapeKind.cube),
  cross(ShapeKind.cross),
  trapezoid(ShapeKind.trapezoid),
  leftBrace(ShapeKind.leftBrace),
  rightBrace(ShapeKind.rightBrace),
  roundedRectangle(ShapeKind.roundedRectangle),
  rightTriangle(ShapeKind.rightTriangle),
  // Flowchart
  process(ShapeKind.rectangle, group: ShapeGroup.flowchart, label: 'Process'),
  decision(ShapeKind.diamond, group: ShapeGroup.flowchart, label: 'Decision'),
  data(ShapeKind.parallelogram, group: ShapeGroup.flowchart, label: 'Data'),
  database(ShapeKind.cylinder, group: ShapeGroup.flowchart),
  delay(ShapeKind.delay, group: ShapeGroup.flowchart),
  storedData(ShapeKind.storedData, group: ShapeGroup.flowchart),
  document(ShapeKind.document, group: ShapeGroup.flowchart),
  manualInput(ShapeKind.manualInput, group: ShapeGroup.flowchart),
  merge(ShapeKind.merge, group: ShapeGroup.flowchart),
  documents(ShapeKind.multipleDocuments, group: ShapeGroup.flowchart),
  offPage(ShapeKind.offPage, group: ShapeGroup.flowchart),
  predefinedProcess(ShapeKind.predefinedProcess, group: ShapeGroup.flowchart),
  preparation(
    ShapeKind.hexagon,
    group: ShapeGroup.flowchart,
    label: 'Preparation',
  ),
  terminator(ShapeKind.terminator, group: ShapeGroup.flowchart),
  orJunction(ShapeKind.orJunction, group: ShapeGroup.flowchart),
  summingJunction(ShapeKind.summingJunction, group: ShapeGroup.flowchart),
  manualOperation(ShapeKind.manualOperation, group: ShapeGroup.flowchart),
  card(ShapeKind.card, group: ShapeGroup.flowchart),
  directAccess(ShapeKind.directAccess, group: ShapeGroup.flowchart),
  internalStorage(ShapeKind.internalStorage, group: ShapeGroup.flowchart),
  display(ShapeKind.display, group: ShapeGroup.flowchart),
  loopLimit(ShapeKind.loopLimit, group: ShapeGroup.flowchart),
  collate(ShapeKind.collate, group: ShapeGroup.flowchart),
  tableRows(ShapeKind.tableRows, group: ShapeGroup.flowchart),
  tableColumns(ShapeKind.tableColumns, group: ShapeGroup.flowchart),
  // Callouts
  rectangleCallout(ShapeKind.rectangleCallout, group: ShapeGroup.callouts),
  ovalCallout(ShapeKind.ovalCallout, group: ShapeGroup.callouts),
  cloudCallout(ShapeKind.cloudCallout, group: ShapeGroup.callouts),
  speechBubble(ShapeKind.speechBubble, group: ShapeGroup.callouts),
  burstCallout(ShapeKind.burstCallout, group: ShapeGroup.callouts),
  // Equations
  plus(ShapeKind.cross, group: ShapeGroup.equations),
  minus(ShapeKind.minus, group: ShapeGroup.equations),
  times(ShapeKind.multiply, group: ShapeGroup.equations),
  divide(ShapeKind.divide, group: ShapeGroup.equations),
  equals(ShapeKind.equals, group: ShapeGroup.equations),
  notEqual(ShapeKind.notEqual, group: ShapeGroup.equations),
  // Quadrant chart
  quadrant(ShapeKind.quadrant, group: ShapeGroup.quadrant),
  axes(ShapeKind.axes, group: ShapeGroup.quadrant),
  dot(ShapeKind.ellipse, group: ShapeGroup.quadrant, label: 'Dot', solid: true),
  // Containers
  container(
    ShapeKind.rectangle,
    group: ShapeGroup.containers,
    label: 'Container',
  ),
  containerEllipse(
    ShapeKind.ellipse,
    group: ShapeGroup.containers,
    label: 'Oval container',
  ),
  dashedContainer(
    ShapeKind.rectangle,
    group: ShapeGroup.containers,
    label: 'Dashed container',
    lineStyle: LineStyle.dashed,
  ),
  dashedEllipse(
    ShapeKind.ellipse,
    group: ShapeGroup.containers,
    label: 'Dashed oval',
    lineStyle: LineStyle.dashed,
  ),
  lane(ShapeKind.swimlane, group: ShapeGroup.containers),
  frame(ShapeKind.frame, group: ShapeGroup.containers),
  frameAngled(ShapeKind.frameAngled, group: ShapeGroup.containers),
  fragment(ShapeKind.fragment, group: ShapeGroup.containers),
  // Connectors
  line.connector('Line'),
  arrow.connector('Arrow', end: TipStyle.triangle),
  curvedArrow.connector('Curved arrow', end: TipStyle.triangle, curve: 0.25),
  elbowArrow.connector('Elbow arrow', end: TipStyle.triangle, elbow: true);

  const ShapeTool(
    ShapeKind this.kind, {
    this.group = ShapeGroup.basic,
    String? label,
    this.lineStyle,
    this.solid = false,
  }) : _label = label, // ignore: prefer_initializing_formals (private)
       end = TipStyle.none,
       curve = 0,
       elbow = false;
  const ShapeTool.connector(
    String this._label, {
    this.end = TipStyle.none,
    this.curve = 0,
    this.elbow = false,
  }) : kind = null,
       group = ShapeGroup.connectors,
       lineStyle = null,
       solid = false;

  /// The shape, or null for lines and arrows.
  final ShapeKind? kind;
  final ShapeGroup group;
  final String? _label;

  /// A line style this entry always uses (the dashed containers).
  final LineStyle? lineStyle;

  /// Filled solid with the line colour (the quadrant chart's dot).
  final bool solid;

  /// Connectors: the tip at the end, the bend, and elbow steps.
  final TipStyle end;
  final double curve;
  final bool elbow;

  String get label => _label ?? kind!.label;

  static List<ShapeTool> inGroup(ShapeGroup group) => [
    for (final s in values)
      if (s.group == group) s,
  ];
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
    Color markerColor = defaultHighlighterColour,
  }) : _markerColor = markerColor.withValues(alpha: highlighterOpacity);

  /// The pen is ready when the app opens, so a teacher can write straight away.
  Tool _tool = Tool.pen;
  Color _penColor;
  Color _markerColor;
  double _penWidth = 3;
  double _markerWidth = 22;
  EraserMode _eraserMode = EraserMode.part;
  double _partEraserSize = defaultPartEraserSize;
  double _pixelEraserSize = defaultPixelEraserSize;
  final List<Color> _customColours = [...penCustomDefaults];
  ShapeTool _shape = ShapeTool.rectangle;
  Color _shapeColor = const Color(0xFF000000);
  double _shapeWidth = 3;
  LineStyle _shapeLine = LineStyle.solid;
  bool _shapeFilled = false;
  Color _shapeFillColor = const Color(0x401E88E5);
  final Set<ShapeGroup> _openShapeGroups = {ShapeGroup.basic};
  double _arrowWidth = 4;
  TipStyle _arrowStart = TipStyle.none;
  TipStyle _arrowEnd = TipStyle.triangle;
  LineStyle _arrowLine = LineStyle.solid;
  Color _arrowColor = const Color(0xFFE53935);
  Color _noteColor = NoteItem.colours.first;
  TextItemStyle _textStyle = const TextItemStyle(size: 28);
  SelectMode _selectMode = SelectMode.part;
  ValueChanged<Color>? _eyedropper;

  static const double minPenWidth = 1, maxPenWidth = 20;
  static const double minMarkerWidth = 8, maxMarkerWidth = 60;
  static const double minArrowWidth = 1, maxArrowWidth = 20;
  static const double minShapeWidth = 1, maxShapeWidth = 20;

  /// Eraser sizes: the diameter on screen, whatever the zoom.
  static const double minEraserSize = 8, maxEraserSize = 160;
  static const double defaultPartEraserSize = 20, defaultPixelEraserSize = 28;

  /// Colours offered for shape lines and fills, arrows and restyling.
  static const List<Color> styleColours = [
    Color(0xFF000000),
    Color(0xFF757575),
    Color(0xFFE53935),
    Color(0xFFFB8C00),
    Color(0xFFFDD835),
    Color(0xFF43A047),
    Color(0xFF1E88E5),
    Color(0xFF8E24AA),
    Color(0xFF6D4C41),
    Color(0xFFFFFFFF),
  ];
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

  /// How big [mode] rubs, in screen pixels across; null for the lasso eraser,
  /// which has no size. Each eraser keeps its own size.
  double? eraserSizeOf(EraserMode mode) => switch (mode) {
    EraserMode.part => _partEraserSize,
    EraserMode.pixel => _pixelEraserSize,
    EraserMode.lasso => null,
  };

  void setEraserSize(EraserMode mode, double size) {
    final v = size.clamp(minEraserSize, maxEraserSize).toDouble();
    switch (mode) {
      case EraserMode.part:
        _set(() => _partEraserSize = v);
      case EraserMode.pixel:
        _set(() => _pixelEraserSize = v);
      case EraserMode.lasso:
        break;
    }
  }

  List<Color> get customColours => List.unmodifiable(_customColours);
  ShapeTool get shape => _shape;
  Color get shapeColor => _shapeColor;
  double get shapeWidth => _shapeWidth;
  LineStyle get shapeLine => _shapeLine;
  bool get shapeFilled => _shapeFilled;

  /// The fill colour, with its opacity.
  Color get shapeFillColor => _shapeFillColor;

  /// The fill new shapes get, or null for none.
  Color? get shapeFill => _shapeFilled ? _shapeFillColor : null;

  /// The shape panel's open groups (Basic shapes at first).
  Set<ShapeGroup> get openShapeGroups => Set.unmodifiable(_openShapeGroups);
  double get arrowWidth => _arrowWidth;
  TipStyle get arrowStart => _arrowStart;
  TipStyle get arrowEnd => _arrowEnd;
  LineStyle get arrowLine => _arrowLine;
  Color get arrowColor => _arrowColor;
  Color get noteColor => _noteColor;
  TextItemStyle get textStyle => _textStyle;
  SelectMode get selectMode => _selectMode;

  /// Waiting for a tap on the board: the colour found there goes to this.
  ValueChanged<Color>? get eyedropper => _eyedropper;

  /// Picks the next colour from the board for [apply] (it gets the colour
  /// without opacity; callers keep their own).
  void startEyedropper(ValueChanged<Color> apply) =>
      _set(() => _eyedropper = apply);

  void cancelEyedropper() =>
      _eyedropper == null ? null : _set(() => _eyedropper = null);

  void _set(void Function() change) {
    change();
    notifyListeners();
  }

  void choose(Tool tool) {
    if (tool == _tool) return;
    _set(() {
      _tool = tool;
      _eyedropper = null;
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
  set shapeColor(Color v) => _set(() => _shapeColor = v);
  set shapeWidth(double v) =>
      _set(() => _shapeWidth = v.clamp(minShapeWidth, maxShapeWidth));
  set shapeLine(LineStyle v) => _set(() => _shapeLine = v);
  set shapeFilled(bool v) => _set(() => _shapeFilled = v);
  set shapeFillColor(Color v) => _set(() {
    _shapeFillColor = v;
    _shapeFilled = true;
  });
  void toggleShapeGroup(ShapeGroup group) => _set(() {
    if (!_openShapeGroups.remove(group)) _openShapeGroups.add(group);
  });
  set arrowWidth(double v) =>
      _set(() => _arrowWidth = v.clamp(minArrowWidth, maxArrowWidth));
  set arrowStart(TipStyle v) => _set(() => _arrowStart = v);
  set arrowEnd(TipStyle v) => _set(() => _arrowEnd = v);
  set arrowLine(LineStyle v) => _set(() => _arrowLine = v);
  set arrowColor(Color v) => _set(() => _arrowColor = v);
  set noteColor(Color v) => _set(() => _noteColor = v);
  set textStyle(TextItemStyle v) => _set(() => _textStyle = v);
  set selectMode(SelectMode v) => _set(() => _selectMode = v);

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
