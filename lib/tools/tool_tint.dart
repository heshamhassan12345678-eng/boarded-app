import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Which parts of a tool's SVG take the chosen colour, and how much lighter or
/// darker each part is. The SVG marks those parts with ids starting "tint-".
/// Light and shade are drawn over the colours in the SVG (tool/assets/draw_tools.py),
/// so the body takes the colour as it is; the collar and tip are a touch darker and lighter.
const Map<String, double> penShading = {'tint-stripe': 1.0, 'tint-cap': 1.0};
const Map<String, double> markerShading = {
  'tint-body': 1.0,
  'tint-collar': 0.93,
  'tint-tip': 1.08,
};

/// Multiplies the colour's red, green and blue by [factor], clamped to the valid range.
Color scaleColor(Color color, double factor) => Color.from(
  alpha: color.a,
  red: (color.r * factor).clamp(0.0, 1.0),
  green: (color.g * factor).clamp(0.0, 1.0),
  blue: (color.b * factor).clamp(0.0, 1.0),
);

/// Recolours the "tint-" parts of a tool SVG while it is parsed.
///
/// flutter_svg uses the mapper as part of its cache key, so it is immutable and
/// compares by value: each colour is parsed once and then reused.
@immutable
class ToolTint extends ColorMapper {
  const ToolTint(this.color, this.shading);

  final Color color;
  final Map<String, double> shading;

  @override
  Color substitute(
    String? id,
    String elementName,
    String attributeName,
    Color color,
  ) {
    if (id == null || attributeName != 'fill') return color;
    final factor = shading[id];
    return factor == null ? color : scaleColor(this.color, factor);
  }

  @override
  bool operator ==(Object other) =>
      other is ToolTint &&
      other.color == color &&
      identical(other.shading, shading);

  @override
  int get hashCode => Object.hash(color, identityHashCode(shading));
}
