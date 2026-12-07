import 'dart:math' as math;
import 'dart:ui' show Offset, PointerDeviceKind;

import 'package:boarded/drawing/erasers.dart';
import 'package:boarded/drawing/items.dart';
import 'package:boarded/drawing/lasso_cut.dart';
import 'package:boarded/drawing/stroke_painter.dart';
import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Color;

import 'drawing_surface_test.dart' show drag, pumpSurface;

// A line is drawn as a smooth curve through its points. When the page keeps
// fewer points than were drawn, the curve must stay where it was while
// drawing: a mouse-drawn square must not come out as a blob.

/// Points along the smooth line through [pts], about every 0.25 px.
List<Offset> curve(List<Offset> pts) {
  final out = <Offset>[];
  for (final m in centreLinePieces(pts, 1, pts.length).computeMetrics()) {
    for (var d = 0.0; d <= m.length; d += 0.25) {
      out.add(m.getTangentForOffset(d)!.position);
    }
  }
  return out;
}

/// The furthest any point of [a] is from the line [b] (sampled).
double furthest(List<Offset> a, List<Offset> b) {
  var worst = 0.0;
  for (final p in a) {
    var best = double.infinity;
    for (final q in b) {
      best = math.min(best, (p - q).distanceSquared);
    }
    worst = math.max(worst, math.sqrt(best));
  }
  return worst;
}

/// From [a] to [b] and back.
double apart(List<Offset> a, List<Offset> b) =>
    math.max(furthest(a, b), furthest(b, a));

/// A polygon's outline, a point every [step] px (a mouse moving steadily).
List<Offset> outline(List<Offset> corners, {double step = 1}) {
  final out = <Offset>[corners.first];
  for (var i = 1; i < corners.length; i++) {
    final a = corners[i - 1], b = corners[i];
    final n = ((b - a).distance / step).ceil();
    for (var k = 1; k <= n; k++) {
      out.add(Offset.lerp(a, b, k / n)!);
    }
  }
  return out;
}

const square = [
  Offset(200, 150),
  Offset(400, 150),
  Offset(400, 350),
  Offset(200, 350),
  Offset(200, 160),
];

Future<Stroke> drawWithMouse(WidgetTester tester, List<Offset> path) async {
  final r = await pumpSurface(tester);
  await drag(
    tester,
    path,
    kind: PointerDeviceKind.mouse,
    buttons: kPrimaryButton,
  );
  return r.content.items.single as Stroke;
}

void main() {
  testWidgets('a square drawn with the mouse keeps its corners', (
    tester,
  ) async {
    final drawn = outline(square);
    final s = await drawWithMouse(tester, drawn);
    expect(
      apart(curve(s.points), curve(drawn)),
      lessThan(0.5),
      reason: 'the finished line is where it was while drawing',
    );
    expect(s.points.length, lessThan(30), reason: 'straight runs still drop');
  });

  testWidgets('a zigzag and a triangle keep their points', (tester) async {
    for (final corners in const [
      [
        Offset(100, 300),
        Offset(160, 150),
        Offset(220, 300),
        Offset(280, 150),
        Offset(340, 300),
      ],
      [Offset(300, 100), Offset(450, 380), Offset(150, 380), Offset(298, 104)],
    ]) {
      final drawn = outline(corners);
      final s = await drawWithMouse(tester, drawn);
      expect(apart(curve(s.points), curve(drawn)), lessThan(0.5));
    }
  });

  testWidgets('handwriting keeps its shape and still drops points', (
    tester,
  ) async {
    // A wavy line with a hand's small wobble, a point every ~2 px.
    final drawn = [
      for (var i = 0; i <= 200; i++)
        Offset(
          100 + i * 2.0,
          300 +
              60 * math.sin(i / 14) +
              0.4 * math.sin(i * 1.7) +
              (i % 3 - 1) * 0.3,
        ),
    ];
    final s = await drawWithMouse(tester, drawn);
    expect(apart(curve(s.points), curve(drawn)), lessThan(0.5));
    expect(s.points.length, lessThan(drawn.length));
  });

  group('cutting a square keeps the rest of it where it was', () {
    Stroke sharpSquare() => Stroke(
      kind: StrokeKind.pen,
      color: const Color(0xFF000000),
      width: 3,
      // As the board keeps a mouse-drawn square (each corner with the points
      // next to it).
      points: const [
        Offset(200, 150),
        Offset(399, 150),
        Offset(400, 150),
        Offset(400, 151),
        Offset(400, 349),
        Offset(400, 350),
        Offset(399, 350),
        Offset(201, 350),
        Offset(200, 350),
        Offset(200, 349),
        Offset(200, 160),
      ],
    );

    test('pixel eraser', () {
      final s = sharpSquare();
      final whole = curve(s.points);
      // Rub through the middle of the top side.
      final left = eraseAlong(
        [s],
        const Offset(300, 140),
        const Offset(300, 160),
        10,
      );
      expect(left, hasLength(2), reason: 'the top side cut in two');
      for (final piece in left.cast<Stroke>()) {
        expect(furthest(curve(piece.points), whole), lessThan(0.5));
      }
    });

    test('lasso select', () {
      final s = sharpSquare();
      final whole = curve(s.points);
      // A loop around the right half.
      final cut = cutWithLoop(
        [s],
        const [
          Offset(300, 100),
          Offset(500, 100),
          Offset(500, 400),
          Offset(300, 400),
        ],
      );
      expect(cut.items, hasLength(3));
      for (final piece in cut.items.cast<Stroke>()) {
        expect(furthest(curve(piece.points), whole), lessThan(0.5));
      }
    });
  });
}
