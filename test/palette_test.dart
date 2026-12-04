import 'dart:ui' show Color;

import 'package:boarded/tools/palette.dart';
import 'package:boarded/tools/tool.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'pen palette matches the reference panel: 6 rows of 4, black default',
    () {
      expect(penColours, hasLength(24));
      expect(penColours.first, const Color(0xFFFFFFFF));
      expect(defaultPenColour, const Color(0xFF000000));
      expect(penColours, contains(defaultPenColour));
    },
  );

  test('highlighter inks are saturated and see-through', () {
    expect(highlighterColours, hasLength(6));
    expect(highlighterOpacity, inInclusiveRange(0.25, 0.6));
    for (final c in highlighterColours) {
      final channels = [c.r, c.g, c.b];
      final spread =
          channels.reduce((a, b) => a > b ? a : b) -
          channels.reduce((a, b) => a < b ? a : b);
      expect(
        spread,
        greaterThan(0.35),
        reason: '$c should be a vivid ink, not a grey',
      );
    }
  });

  test('tools start with the default colours', () {
    final tools = ToolController();
    expect(tools.penColor, defaultPenColour);
    expect(tools.markerColor, defaultHighlighterColour);
  });
}
