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
    // The highlighter's colour carries its see-through look.
    expect(
      tools.markerColor,
      defaultHighlighterColour.withValues(alpha: highlighterOpacity),
    );
  });

  test('starting colours can be given', () {
    final tools = ToolController(
      penColor: penColours[6],
      markerColor: highlighterColours[2],
    );
    expect(tools.penColor, penColours[6]);
    expect(
      tools.markerColor,
      highlighterColours[2].withValues(alpha: highlighterOpacity),
    );
  });

  test('changing a colour redraws the toolbar once, and only on a change', () {
    final tools = ToolController();
    var notified = 0;
    tools.addListener(() => notified++);
    tools.penColor = penColours[10];
    expect(tools.penColor, penColours[10]);
    expect(notified, 1);
    tools.penColor = penColours[10];
    expect(notified, 1, reason: 'same colour, nothing to redraw');
    tools.markerColor = highlighterColours[3];
    expect(tools.markerColor, highlighterColours[3]);
    expect(notified, 2);
  });
}
