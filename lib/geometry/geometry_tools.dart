import 'dart:ui' show Color, Offset, Size;

import 'package:flutter/foundation.dart';

import 'geometry_tool.dart';

/// What is shown while a tool is used: the line being drawn along it (page
/// coordinates, [width] page units) and a label such as "7.4 cm" near [labelAt].
typedef GeometryFeedback = ({
  List<Offset> ink,
  Color colour,
  double width,
  String? label,
  Offset? labelAt,
});

/// The geometry tools lying on one page (a board page, or an open PDF), at most
/// one of each kind, the last one added (or touched) on top. Kept in memory
/// only: they are not part of the drawing.
class GeometryTools extends ChangeNotifier {
  GeometryTools({required this.unitsPerCm});

  /// On the board, 1 cm is one square of the default squares paper.
  static const double boardUnitsPerCm = 40;

  /// Page units in one centimetre of the tools' scales.
  final double unitsPerCm;

  final List<GeometryTool> _tools = [];
  GeometryFeedback? _feedback;

  /// The tools in the order they are drawn (the last one on top).
  List<GeometryTool> get tools => List.unmodifiable(_tools);

  bool get isEmpty => _tools.isEmpty;

  GeometryTool? of(GeometryKind kind) {
    for (final t in _tools) {
      if (t.kind == kind) return t;
    }
    return null;
  }

  /// Lays [kind] with its middle at [middle] (page coordinates; each tool
  /// already there moves the new one 1.5 cm right and down), or takes it away.
  void toggle(GeometryKind kind, Offset middle) {
    if (of(kind) != null) {
      remove(kind);
      return;
    }
    final shift =
        const Offset(1.5, 1.5) * unitsPerCm * _tools.length.toDouble();
    _tools.add(GeometryTool(kind: kind, centre: middle + shift));
    notifyListeners();
  }

  void remove(GeometryKind kind) {
    final before = _tools.length;
    _tools.removeWhere((t) => t.kind == kind);
    if (_tools.length != before) notifyListeners();
  }

  /// [tool] replaces the tool of its kind and comes to the top.
  void update(GeometryTool tool) {
    _tools
      ..removeWhere((t) => t.kind == tool.kind)
      ..add(tool);
    notifyListeners();
  }

  /// The line being drawn along a tool and its label: they change on every
  /// move, so they notify [live], not this, and the tools are not repainted.
  GeometryFeedback? get feedback => _feedback;

  set feedback(GeometryFeedback? value) {
    if (value == null && _feedback == null) return;
    _feedback = value;
    _live.ping();
  }

  final _Signal _live = _Signal();

  /// Fires when [feedback] changes.
  Listenable get live => _live;

  int _paints = 0;

  /// How often the tools were painted (tests check nothing repaints idly).
  @visibleForTesting
  int get paints => _paints;

  /// The painter drew them once more.
  void painted() => _paints++;
}

/// Page units per cm on a PDF laid out [layoutWidth] units wide, so the tools
/// measure the printed page: from its first page's width in points (1/72 inch).
double pdfUnitsPerCm(List<Size> pageSizesInPoints, double layoutWidth) {
  const pointsPerCm = 72 / 2.54;
  final width = pageSizesInPoints.isEmpty ? 0.0 : pageSizesInPoints.first.width;
  if (width <= 0) return GeometryTools.boardUnitsPerCm;
  return layoutWidth / (width / pointsPerCm);
}

class _Signal extends ChangeNotifier {
  void ping() => notifyListeners();
}
