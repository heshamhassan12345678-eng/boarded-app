import 'dart:ui';

import 'package:boarded/slides/drawingml.dart';
import 'package:boarded/slides/preset_geometry.dart';
import 'package:boarded/slides/slide_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

Path shape(String name, Size size, [Map<String, double> adjust = const {}]) =>
    geometryPath(PresetGeometry(name, adjust), size);

void main() {
  test('a rectangle fills its box', () {
    expect(
      shape('rect', const Size(100, 50)).getBounds(),
      const Rect.fromLTWH(0, 0, 100, 50),
    );
  });

  test('an ellipse: the middle in, the corner out', () {
    final p = shape('ellipse', const Size(100, 50));
    expect(p.contains(const Offset(50, 25)), isTrue);
    expect(p.contains(const Offset(2, 2)), isFalse);
    expect(p.getBounds().width, closeTo(100, 0.5));
  });

  test('a rounded rectangle rounds its corners by the default adjust', () {
    // adj 16667: radius = ss * 16667 / 100000 = 50 * 0.16667 = 8.33.
    final p = shape('roundRect', const Size(100, 50));
    expect(p.getBounds(), const Rect.fromLTWH(0, 0, 100, 50));
    expect(p.contains(const Offset(1, 1)), isFalse);
    expect(p.contains(const Offset(8.4, 0.5)), isTrue);
    expect(p.contains(const Offset(2.4, 2.4)), isFalse); // outside the arc
    expect(p.contains(const Offset(3, 3)), isTrue); // inside the arc
  });

  test('a right arrow: shaft and head where the adjust values put them', () {
    // 120 x 80: head from x = w - ss * adj2 / 100000 = 120 - 40 = 80;
    // shaft half height = h * adj1 / 200000 = 20.
    final p = shape('rightArrow', const Size(120, 80), {
      'adj1': 50000,
      'adj2': 50000,
    });
    expect(p.contains(const Offset(10, 25)), isTrue);
    expect(p.contains(const Offset(10, 15)), isFalse);
    expect(p.contains(const Offset(79, 10)), isFalse);
    expect(p.contains(const Offset(81, 10)), isTrue);
    expect(p.contains(const Offset(119, 40)), isTrue);
  });

  test('a five-pointed star has ten corners', () {
    final star = presetDefinition('star5')!;
    expect(star.paths.single.commands.whereType<MoveTo>(), hasLength(1));
    expect(star.paths.single.commands.whereType<LineTo>(), hasLength(9));
  });

  test('every preset builds a finite outline, wide or tall', () {
    expect(presetNames, hasLength(187));
    for (final name in presetNames) {
      for (final size in const [Size(120, 80), Size(80, 120)]) {
        final parts = geometryPaths(PresetGeometry(name), size);
        expect(parts, isNotEmpty, reason: name);
        for (final (path, _, _, _) in parts) {
          final b = path.getBounds();
          expect(
            b.left.isFinite &&
                b.top.isFinite &&
                b.right.isFinite &&
                b.bottom.isFinite,
            isTrue,
            reason: '$name at $size: $b',
          );
        }
        final all = parts
            .map((p) => p.$1.getBounds())
            .reduce((a, b) => a.expandToInclude(b));
        expect(all.width > 0 || all.height > 0, isTrue, reason: name);
        expect(all.left, greaterThanOrEqualTo(-size.width), reason: name);
        expect(all.right, lessThanOrEqualTo(size.width * 2), reason: name);
      }
    }
  });

  test('which parts are filled and which only stroked', () {
    // A callout's line is stroked, its box filled.
    final parts = geometryPaths(
      const PresetGeometry('borderCallout1'),
      const Size(100, 60),
    );
    expect(parts.where((p) => p.$2), isNotEmpty);
    expect(parts.where((p) => !p.$2 && p.$3), isNotEmpty);
  });

  test("a shape's own paths, with guides and its own coordinates", () {
    final xml = XmlDocument.parse(
      '<a:custGeom xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">'
      '<a:avLst/><a:gdLst><a:gd name="mid" fmla="*/ w 1 2"/></a:gdLst>'
      '<a:pathLst><a:path w="10" h="10">'
      '<a:moveTo><a:pt x="0" y="10"/></a:moveTo>'
      '<a:lnTo><a:pt x="5" y="0"/></a:lnTo>'
      '<a:lnTo><a:pt x="10" y="10"/></a:lnTo><a:close/>'
      '</a:path><a:path fill="none">'
      '<a:moveTo><a:pt x="mid" y="t"/></a:moveTo>'
      '<a:lnTo><a:pt x="mid" y="b"/></a:lnTo>'
      '</a:path></a:pathLst></a:custGeom>',
    ).rootElement;
    final parts = geometryPaths(
      CustomGeometry(shapeDefinitionOf(xml)),
      const Size(200, 100),
    );
    expect(parts.first.$1.getBounds(), const Rect.fromLTWH(0, 0, 200, 100));
    expect(parts.first.$1.contains(const Offset(100, 50)), isTrue);
    expect(parts.first.$1.contains(const Offset(10, 10)), isFalse);
    expect(parts.last.$2, isFalse, reason: 'fill="none"');
    expect(parts.last.$1.getBounds(), const Rect.fromLTWH(100, 0, 0, 100));
  });

  test("a full-turn arc draws a whole circle (the smiley's face and eyes)", () {
    final parts = geometryPaths(
      const PresetGeometry('smileyFace'),
      const Size(100, 100),
    );
    final face = parts.first.$1;
    expect(face.contains(const Offset(50, 50)), isTrue);
    expect(face.contains(const Offset(50, 3)), isTrue);
    expect(face.getBounds().width, closeTo(100, 1));
    final eyes = parts[1].$1;
    expect(eyes.getBounds().width, greaterThan(20));
  });
}
