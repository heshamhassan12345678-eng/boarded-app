import 'package:boarded/drawing/geometry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'distance to a segment: perpendicular, beyond the ends, zero-length',
    () {
      expect(
        distanceToSegment(const Offset(5, 3), Offset.zero, const Offset(10, 0)),
        3,
      );
      expect(
        distanceToSegment(
          const Offset(13, 4),
          Offset.zero,
          const Offset(10, 0),
        ),
        5,
      );
      expect(
        distanceToSegment(const Offset(3, 4), Offset.zero, Offset.zero),
        5,
      );
    },
  );

  test('distance between segments is zero when they cross', () {
    expect(
      segmentDistance(
        Offset.zero,
        const Offset(10, 10),
        const Offset(0, 10),
        const Offset(10, 0),
      ),
      0,
    );
    expect(
      segmentDistance(
        Offset.zero,
        const Offset(10, 0),
        const Offset(0, 4),
        const Offset(10, 4),
      ),
      4,
    );
  });

  test('point in polygon (square, concave L)', () {
    const square = [Offset(0, 0), Offset(10, 0), Offset(10, 10), Offset(0, 10)];
    expect(pointInPolygon(const Offset(5, 5), square), isTrue);
    expect(pointInPolygon(const Offset(15, 5), square), isFalse);
    const l = [
      Offset(0, 0),
      Offset(10, 0),
      Offset(10, 4),
      Offset(4, 4),
      Offset(4, 10),
      Offset(0, 10),
    ];
    expect(pointInPolygon(const Offset(2, 8), l), isTrue);
    expect(pointInPolygon(const Offset(8, 8), l), isFalse);
  });

  test(
    'simplify keeps the ends and the corners, drops points on straight runs',
    () {
      final pts = [
        for (var x = 0; x <= 10; x++) Offset(x.toDouble(), 0),
        for (var y = 1; y <= 10; y++) Offset(10, y.toDouble()),
      ];
      expect(simplifyIndices(pts, 0.1), [0, 10, 20]);
      expect(simplifyIndices([Offset.zero], 0.1), [0]);
    },
  );
}
