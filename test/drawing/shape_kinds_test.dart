import 'dart:ui' as ui;

import 'package:boarded/board/board_document.dart';
import 'package:boarded/drawing/item_painter.dart';
import 'package:boarded/drawing/items.dart';
import 'package:boarded/drawing/shape_paths.dart';
import 'package:boarded/tools/tool.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const black = Color(0xFF000000);

/// Paints [item] on a transparent 200 x 120 image and returns its RGBA bytes.
Future<(int Function(int x, int y) alpha, int Function(int x, int y) red)>
render(BoardItem item) async {
  final recorder = ui.PictureRecorder();
  paintItem(Canvas(recorder), item);
  final image = recorder.endRecording().toImageSync(200, 120);
  final bytes = (await image.toByteData(
    format: ui.ImageByteFormat.rawStraightRgba,
  ))!;
  return (
    (int x, int y) => bytes.getUint8((y * 200 + x) * 4 + 3),
    (int x, int y) => bytes.getUint8((y * 200 + x) * 4),
  );
}

/// The area a path really covers (its quick bounds include curve control points).
Rect drawnBounds(Path path) {
  Rect? r;
  for (final m in path.computeMetrics()) {
    for (var d = 0.0; d <= m.length; d += 0.5) {
      final p = m.getTangentForOffset(d)!.position;
      final dot = Rect.fromPoints(p, p);
      r = r == null ? dot : r.expandToInclude(dot);
    }
  }
  return r ?? Rect.zero;
}

void main() {
  const box = Rect.fromLTWH(10, 20, 160, 90);

  test('every shape is drawn inside its box, mirrored or not', () {
    for (final kind in ShapeKind.values) {
      for (final flip in [false, true]) {
        final outline = shapePath(kind, box, flipX: flip, flipY: flip);
        final b = drawnBounds(outline);
        expect(b.width, greaterThan(20), reason: '$kind');
        expect(box.inflate(1.5).contains(b.topLeft), isTrue, reason: '$kind');
        expect(
          box.inflate(1.5).contains(b.bottomRight),
          isTrue,
          reason: '$kind',
        );
        final inner = shapeInner(kind, box, flipX: flip, flipY: flip);
        if (inner != null) {
          final i = drawnBounds(inner);
          expect(box.inflate(1.5).contains(i.topLeft), isTrue, reason: '$kind');
          expect(
            box.inflate(1.5).contains(i.bottomRight),
            isTrue,
            reason: '$kind',
          );
        }
      }
    }
  });

  test('every entry of the shape panel has a group and a name', () {
    for (final group in ShapeGroup.values) {
      expect(ShapeTool.inGroup(group), isNotEmpty, reason: '$group');
    }
    expect(ShapeTool.inGroup(ShapeGroup.flowchart), hasLength(25));
    expect(ShapeTool.inGroup(ShapeGroup.connectors), hasLength(4));
    for (final s in ShapeTool.values) {
      expect(s.label, isNotEmpty);
    }
  });

  test('braces and axes are lines only: they cannot be filled', () {
    for (final kind in [
      ShapeKind.leftBrace,
      ShapeKind.rightBrace,
      ShapeKind.axes,
    ]) {
      expect(kind.fillable, isFalse);
      final s = ShapeItem(
        kind: kind,
        a: box.topLeft,
        b: box.bottomRight,
        color: black,
        width: 3,
        fill: black,
      );
      expect(s.filled, isFalse);
    }
    expect(ShapeKind.cylinder.fillable, isTrue);
  });

  test('a database shows its rim; a table its grid', () {
    expect(shapeInner(ShapeKind.cylinder, box), isNotNull);
    expect(shapeInner(ShapeKind.tableRows, box), isNotNull);
    expect(shapeInner(ShapeKind.rectangle, box), isNull);
  });

  test('an elbow line goes across, down, then across', () {
    const line = LineItem(
      a: Offset(0, 0),
      b: Offset(100, 60),
      color: black,
      width: 3,
      elbow: true,
    );
    expect(line.samples(), const [
      Offset(0, 0),
      Offset(50, 0),
      Offset(50, 60),
      Offset(100, 60),
    ]);
    expect(line.endDirection, const Offset(1, 0));
    expect(line.startDirection, const Offset(-1, 0));
  });

  test('dashed and dotted lines leave gaps; solid ones do not', () async {
    Future<int> gaps(LineStyle style) async {
      final (alpha, _) = await render(
        LineItem(
          a: const Offset(10, 60),
          b: const Offset(190, 60),
          color: black,
          width: 4,
          line: style,
        ),
      );
      var n = 0;
      for (var x = 12; x < 188; x++) {
        if (alpha(x, 60) == 0) n++;
      }
      return n;
    }

    expect(await gaps(LineStyle.solid), 0);
    expect(await gaps(LineStyle.dashed), greaterThan(30));
    expect(await gaps(LineStyle.dotted), greaterThan(60));
  });

  test('the fill is painted in its colour and opacity', () async {
    final (alpha, red) = await render(
      ShapeItem(
        kind: ShapeKind.rectangle,
        a: box.topLeft,
        b: box.bottomRight,
        color: black,
        width: 2,
        fill: const Color(0x80FF0000),
      ),
    );
    expect(alpha(90, 65), closeTo(128, 3));
    expect(red(90, 65), greaterThan(240));
  });

  test('every tip style paints at the end of the line', () async {
    for (final tip in TipStyle.values) {
      final (alpha, _) = await render(
        LineItem(
          a: const Offset(20, 60),
          b: const Offset(150, 60),
          color: black,
          width: 3,
          end: tip,
        ),
      );
      // Around the end but off the line itself: only a tip paints there.
      var painted = 0;
      for (var x = 134; x <= 158; x++) {
        for (var y = 48; y <= 72; y++) {
          if ((y - 60).abs() > 2 && alpha(x, y) > 0) painted++;
        }
      }
      expect(painted > 0, tip != TipStyle.none, reason: '$tip');
    }
  });

  test('highlighter ink from older boards keeps its see-through look', () {
    final doc = BoardDocument.fromJson({
      'format': 'boarded-board',
      'version': 2,
      'pageIndex': 0,
      'pages': [
        {
          'view': {'scale': 1, 'x': 0, 'y': 0},
          'items': [
            {
              'type': 'stroke',
              'kind': 'highlighter',
              'color': '#FFFFEB3B',
              'width': 20,
              'points': [0, 0, 100, 0],
            },
          ],
        },
      ],
    });
    final stroke = doc.currentPage.content.items.single as Stroke;
    expect(stroke.color.a, closeTo(0.405, 0.01));
  });
}
