import 'dart:ui' show Canvas, Color, Rect;

import 'package:flutter/foundation.dart';

import '../drawing/drawing_surface.dart' show SurfaceBackground;
import '../drawing/items.dart' show colorFromJson, colorToJson;
import '../drawing/paper.dart';

/// The paper a page is drawn on.
enum PaperStyle {
  plain('Plain'),
  lines('Lines'),
  squares('Squares'),
  dots('Dots'),
  graph('Graph paper'),
  handwriting('Handwriting lines'),
  isometric('Isometric');

  const PaperStyle(this.label);
  final String label;
}

/// A page's colour and paper. The page colour has no opacity (nothing lies
/// behind the page); the lines have colour and opacity, and follow the page
/// colour while [lineColour] is null.
@immutable
class PageBackground {
  const PageBackground({
    this._colour = white,
    this.style = PaperStyle.plain,
    this._size = defaultSize,
    this.lineColour,
  });

  final Color _colour;
  final double _size;
  final PaperStyle style;

  /// The lines' colour with its opacity, or null to follow the page colour.
  final Color? lineColour;

  /// Always opaque.
  Color get colour => _colour.withAlpha(255);

  /// The spacing in page units: of lines, squares and dots; the big square of
  /// graph paper; the gap between handwriting lines; an isometric triangle's side.
  double get size => _size.clamp(minSize, maxSize).toDouble();

  static const Color white = Color(0xFFFFFFFF);
  static const double defaultSize = 40, minSize = 16, maxSize = 160;

  /// The page colours the panel offers, in order.
  static const List<(String, Color)> colours = [
    ('White', white),
    ('Cream', Color(0xFFFAF3E0)),
    ('Light grey', Color(0xFFE6E6E6)),
    ('Dark grey', Color(0xFF3C3F43)),
    ('Black', Color(0xFF000000)),
    ('Chalkboard green', Color(0xFF2E4A3B)),
    ('Navy', Color(0xFF1B2B48)),
  ];

  /// Lines on light pages (grey-blue) and on dark ones (white at 25%).
  static const Color lightLines = Color(0xFFA3B8CC);
  static const Color darkLines = Color(0x40FFFFFF);

  bool get isDark => colour.computeLuminance() < 0.3;

  /// The colour the lines are drawn in.
  Color get lineColourShown => lineColour ?? (isDark ? darkLines : lightLines);

  PageBackground copyWith({
    Color? colour,
    PaperStyle? style,
    double? size,
    Color? lineColour,
    bool autoLines = false,
  }) => PageBackground(
    colour: colour ?? this.colour,
    style: style ?? this.style,
    size: (size ?? this.size).clamp(minSize, maxSize).toDouble(),
    lineColour: autoLines ? null : lineColour ?? this.lineColour,
  );

  Map<String, dynamic> toJson() => {
    'color': colorToJson(colour),
    'style': style.name,
    'size': size,
    if (lineColour case final line?) 'lineColor': colorToJson(line),
  };

  /// Reads what [toJson] wrote. A broken field takes its default, so a page
  /// background can never make a board unreadable.
  factory PageBackground.fromJson(Object? json) {
    if (json is! Map) return const PageBackground();
    Color? colourAt(String key) {
      try {
        return colorFromJson(json[key]);
      } on FormatException {
        return null;
      }
    }

    final size = json['size'];
    return PageBackground(
      colour: colourAt('color') ?? white,
      style: PaperStyle.values.asNameMap()[json['style']] ?? PaperStyle.plain,
      size: size is num
          ? size.toDouble().clamp(minSize, maxSize).toDouble()
          : defaultSize,
      lineColour: colourAt('lineColor'),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PageBackground &&
      other.colour == colour &&
      other.style == style &&
      other.size == size &&
      other.lineColour == lineColour;

  @override
  int get hashCode => Object.hash(colour, style, size, lineColour);

  @override
  String toString() =>
      'PageBackground(${colorToJson(colour)}, ${style.name}, $size, '
      '${lineColour == null ? 'auto' : colorToJson(lineColour!)})';
}

/// One page's background; changing it is saved like zoom (not an undo step).
/// The board's surface draws it under the ink.
class PageBackgroundNotifier extends ValueNotifier<PageBackground>
    implements SurfaceBackground {
  PageBackgroundNotifier([super.value = const PageBackground()]);

  @override
  Color get paper => value.colour;

  /// Round dots and slanted lines cost the most to draw; the rest are straight
  /// lines on whole pixels, cheap enough for every frame (see docs/perf.md).
  @override
  bool get pictureWhileMoving =>
      value.style == PaperStyle.dots || value.style == PaperStyle.isometric;

  /// A plain white page (most pages) draws nothing: the app behind the board
  /// is the same white, so moving the page costs no more than before 0.4.2.
  @override
  void paint(
    Canvas canvas,
    Rect visible,
    double pixelsPerUnit,
    double devicePixelRatio,
  ) {
    final bg = value;
    if (bg.style == PaperStyle.plain && bg.colour == PageBackground.white) {
      return;
    }
    paintPaper(
      canvas,
      visible,
      pixelsPerUnit / devicePixelRatio,
      bg,
      dpr: devicePixelRatio,
    );
  }
}
