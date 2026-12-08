import 'dart:ui' show Color, Offset;

import 'package:boarded/drawing/erasers.dart';
import 'package:boarded/drawing/items.dart';
import 'package:flutter_test/flutter_test.dart';

Stroke hline(double y, {double x0 = 0, double x1 = 100, double width = 2}) =>
    Stroke(
      kind: StrokeKind.pen,
      color: const Color(0xFF000000),
      width: width,
      points: [Offset(x0, y), Offset(x1, y)],
      pressures: const [0.5, 0.5],
    );

void main() {
  group('part eraser (whole stroke or shape)', () {
    test('removes every stroke it touches, keeps the others', () {
      final items = [hline(10), hline(50)];
      final out = eraseWhole(
        items,
        const Offset(40, 0),
        const Offset(40, 20),
        5,
      );
      expect(out, hasLength(1));
      expect((out.single as Stroke).points.first.dy, 50);
    });

    test('counts the stroke width', () {
      final thick = [hline(10, width: 10)];
      expect(
        eraseWhole(thick, const Offset(40, 18), const Offset(60, 18), 4),
        isEmpty,
      );
      expect(
        eraseWhole(thick, const Offset(40, 21), const Offset(60, 21), 4),
        hasLength(1),
      );
    });

    test('returns the same list when nothing was hit', () {
      final items = [hline(10)];
      expect(
        identical(
          eraseWhole(items, const Offset(0, 80), const Offset(10, 80), 5),
          items,
        ),
        isTrue,
      );
    });
  });

  group('lasso eraser', () {
    const lasso = [
      Offset(-5, -5),
      Offset(60, -5),
      Offset(60, 30),
      Offset(-5, 30),
    ];
    test('removes strokes inside the loop, keeps those outside', () {
      final items = [hline(10, x1: 50), hline(80)];
      final out = eraseInside(items, lasso);
      expect(out.map((s) => (s as Stroke).points.first.dy), [80]);
    });

    test('like the select lasso: a crossing stroke loses only its inside', () {
      final items = [hline(10, x0: 40, x1: 200)];
      final out = eraseInside(items, lasso);
      expect(out, hasLength(1));
      final left = (out.single as Stroke).points;
      expect(left.first.dx, closeTo(60, 1), reason: 'cut at the loop');
      expect(left.last.dx, 200);
      expect(left.every((p) => p.dx >= 59), isTrue);
    });

    test('nothing inside the loop: the very same list', () {
      final items = [hline(80)];
      expect(identical(eraseInside(items, lasso), items), isTrue);
    });
  });

  group('pixel eraser', () {
    test('cuts a gap where it passes and keeps both ends', () {
      final out = eraseAlong(
        [hline(10)],
        const Offset(50, 0),
        const Offset(50, 20),
        4,
      );
      expect(out, hasLength(2));
      final left = out.cast<Stroke>().firstWhere((s) => s.points.first.dx == 0);
      final right = out.cast<Stroke>().firstWhere(
        (s) => s.points.last.dx == 100,
      );
      // gap = eraser radius + half the stroke width on each side of x = 50
      expect(left.points.last.dx, lessThanOrEqualTo(45));
      expect(left.points.last.dx, greaterThan(42));
      expect(right.points.first.dx, greaterThanOrEqualTo(55));
      expect(right.points.first.dx, lessThan(58));
    });

    test('pieces keep colour, width, kind and pressure', () {
      final out = eraseAlong(
        [hline(10)],
        const Offset(50, 0),
        const Offset(50, 20),
        4,
      );
      for (final s in out.cast<Stroke>()) {
        expect(s.color, const Color(0xFF000000));
        expect(s.width, 2);
        expect(s.kind, StrokeKind.pen);
        expect(s.pressures, isNotNull);
        expect(s.pressures!.length, s.points.length);
      }
    });

    test('rubbing over the end shortens the stroke', () {
      final out = eraseAlong(
        [hline(10)],
        const Offset(98, 0),
        const Offset(98, 20),
        4,
      );
      expect(out, hasLength(1));
      expect((out.single as Stroke).points.last.dx, lessThan(94));
    });

    test(
      'rubbing over the whole stroke removes it; missing it changes nothing',
      () {
        expect(
          eraseAlong(
            [hline(10, x1: 6)],
            const Offset(3, 0),
            const Offset(3, 20),
            6,
          ),
          isEmpty,
        );
        final items = [hline(10)];
        expect(
          identical(
            eraseAlong(items, const Offset(0, 50), const Offset(100, 50), 4),
            items,
          ),
          isTrue,
        );
      },
    );
  });
}
