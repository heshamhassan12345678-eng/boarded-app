import 'dart:ui' show Color;

import 'package:boarded/tools/tool_tint.dart';
import 'package:flutter_test/flutter_test.dart';

int _byte(double v) => (v * 255).round();
List<int> _rgb(Color c) => [_byte(c.r), _byte(c.g), _byte(c.b)];

void main() {
  group('scaleColor', () {
    test('multiplies each channel', () {
      // The measured highlight of the yellow highlighter art is about (234, 250, 64).
      expect(_rgb(scaleColor(const Color(0xFFDCEE38), 1.064)), [234, 253, 60]);
    });

    test('clamps at white and keeps alpha', () {
      final c = scaleColor(const Color(0x80FFFFFF), 1.08);
      expect(_rgb(c), [255, 255, 255]);
      expect(_byte(c.a), 128);
    });

    test('darkens for factors below 1', () {
      expect(_rgb(scaleColor(const Color(0xFFDCEE38), 0.93)), [205, 221, 52]);
    });
  });

  group('ToolTint', () {
    const red = Color(0xFFFF0000);
    const original = Color(0xFFFEFEFE);

    test('recolours fills of tint ids by their factor', () {
      const tint = ToolTint(red, markerShading);
      expect(tint.substitute('tint-body', 'path', 'fill', original), red);
      expect(
        tint.substitute('tint-collar', 'rect', 'fill', original),
        scaleColor(red, 0.93),
      );
    });

    test('leaves other elements and attributes alone', () {
      const tint = ToolTint(red, penShading);
      expect(tint.substitute(null, 'path', 'fill', original), original);
      expect(tint.substitute('shaft', 'rect', 'fill', original), original);
      expect(tint.substitute('tint-cap', 'path', 'stroke', original), original);
    });

    test('pen tints the stripe and the cap', () {
      expect(penShading.keys, containsAll(<String>['tint-stripe', 'tint-cap']));
    });

    test('is equal for the same colour and shading (svg cache key)', () {
      expect(const ToolTint(red, penShading), const ToolTint(red, penShading));
      expect(
        const ToolTint(red, penShading).hashCode,
        const ToolTint(red, penShading).hashCode,
      );
      expect(
        const ToolTint(red, penShading),
        isNot(const ToolTint(red, markerShading)),
      );
      expect(
        const ToolTint(red, penShading),
        isNot(const ToolTint(original, penShading)),
      );
    });
  });
}
