import 'dart:io';
import 'dart:ui';

import 'package:boarded/slides/pptx_parser.dart';
import 'package:boarded/slides/slide_model.dart';
import 'package:flutter_test/flutter_test.dart';

Deck parse(String name) =>
    parsePptx(File('test/slides/data/$name.pptx').readAsBytesSync());

Matcher solid(int argb) =>
    isA<SolidFill>().having((f) => f.color.toARGB32(), 'colour', argb);

Matcher nearColour(int argb) => predicate<Color>((c) {
  int ch(double v) => (v * 255).round();
  final w = Color(argb);
  return (ch(c.r) - ch(w.r)).abs() <= 1 &&
      (ch(c.g) - ch(w.g)).abs() <= 1 &&
      (ch(c.b) - ch(w.b)).abs() <= 1;
}, 'near ${argb.toRadixString(16)}');

void main() {
  test('shapes: kinds, boxes, fills, no outline', () {
    final slide = parse('shapes').slides.first;
    final shapes = slide.elements.cast<ShapeElement>();
    expect(shapes.map((s) => (s.geometry as PresetGeometry).name), [
      'rect',
      'ellipse',
      'roundRect',
      'rightArrow',
      'star5',
      'wedgeRectCallout',
    ]);
    expect(
      shapes.first.box,
      const Rect.fromLTWH(457200, 914400, 1600200, 1143000),
    );
    expect(shapes.first.fill, solid(0xFFFF0000));
    expect(shapes.elementAt(1).fill, solid(0xFF0070C0));
    expect(shapes.first.outline?.fill, anyOf(isNull, isA<NoFill>()));
  });

  test('turned and flipped, dashed, gradient, arrow line, group', () {
    final e = parse('shapes').slides[1].elements;
    final turned = e[0] as ShapeElement;
    expect(turned.rotation, 30);
    expect(turned.flipH, isTrue);
    expect(turned.flipV, isFalse);
    // From the theme through the shape's style: fill 3 and line 1.
    expect(turned.fill, isA<GradientFill>());
    expect(turned.outline!.widthEmu, 9525);

    final dashed = e[1] as ShapeElement;
    expect(dashed.fill, isA<NoFill>());
    expect(dashed.outline!.widthEmu, 28575);
    expect(dashed.outline!.dash, DashStyle.dash);
    expect(dashed.outline!.fill, solid(0xFF000000));

    final shaded = (e[2] as ShapeElement).fill as GradientFill;
    expect(shaded.angle, 0);
    expect(shaded.radial, isFalse);
    expect(shaded.stops.map((s) => s.$1), [0, 1]);
    expect(shaded.stops.map((s) => s.$2.toARGB32()), [0xFFFFFFFF, 0xFF0000FF]);

    final arrow = e[3] as ShapeElement;
    expect((arrow.geometry as PresetGeometry).name, 'line');
    expect(arrow.box.height, 0);
    expect(arrow.fill, anyOf(isNull, isA<NoFill>()));
    expect(arrow.outline!.widthEmu, 38100);
    expect(arrow.outline!.tail, LineEnd.triangle);
    expect(arrow.outline!.head, LineEnd.none);

    final group = e[4] as GroupElement;
    expect(group.box, const Rect.fromLTWH(6400800, 3657600, 2514600, 1143000));
    expect(group.childBox, group.box);
    expect(group.children, hasLength(2));
    final child = group.children.first as ShapeElement;
    expect(child.fill, solid(0xFF008000));
    expect(child.outline!.widthEmu, 9525);
  });

  test('theme colours and backgrounds', () {
    final deck = parse('theme');
    final first = deck.slides[0];
    final rects = first.elements.whereType<ShapeElement>().where(
      (s) =>
          (s.geometry as PresetGeometry).name == 'rect' && s.fill is SolidFill,
    );
    expect(rects.map((r) => (r.fill as SolidFill).color), [
      nearColour(0xFF4F81BD),
      nearColour(0xFF376092),
      nearColour(0xFF95B3D7),
    ]);
    // The layout's gradient shows behind slide 1.
    final behind = first.background as GradientFill;
    expect(behind.angle, 270); // python-pptx wrote 90° anticlockwise
    expect(behind.stops.last.$2, nearColour(0xFFDDEEFF));
    // Slide 2 has its own picture.
    final picture = deck.slides[1].background as PictureFill;
    expect(deck.images[picture.image], isNotNull);
  });

  test('the master background through its theme; placeholders of the '
      'layout and master are not drawn', () {
    final deck = parse('text');
    expect(deck.slides[0].background, solid(0xFFFFFFFF));
    // Slide 3 is blank: its three text boxes only.
    expect(deck.slides[2].elements, hasLength(3));
    expect(deck.size, const Size(12192000, 6858000));
  });
}
