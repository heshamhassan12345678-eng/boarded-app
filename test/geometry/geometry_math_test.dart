import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:boarded/geometry/edge_drawing.dart';
import 'package:boarded/geometry/geometry_tool.dart';
import 'package:flutter_test/flutter_test.dart';

const double deg = math.pi / 180;

void expectOffset(Offset actual, Offset expected, {double within = 1e-9}) {
  expect((actual - expected).distance, lessThan(within), reason: '$actual');
}

/// The inside angle at [b] between [a] and [c], in degrees.
double cornerAngle(Offset a, Offset b, Offset c) {
  final u = a - b, v = c - b;
  return math.acos((u.dx * v.dx + u.dy * v.dy) / (u.distance * v.distance)) /
      deg;
}

List<StraightEdge> straight(GeometryKind kind) =>
    edgesOf(kind).whereType<StraightEdge>().toList();

void main() {
  test('turning clicks into multiples of 30° and 45° within 2°', () {
    expect(snapAngle(29 * deg), closeTo(30 * deg, 1e-12));
    expect(snapAngle(31.9 * deg), closeTo(30 * deg, 1e-12));
    expect(snapAngle(44.1 * deg), closeTo(45 * deg, 1e-12));
    expect(snapAngle(37 * deg), closeTo(37 * deg, 1e-12));
    expect(snapAngle(-1 * deg), closeTo(0, 1e-12));
    expect(snapAngle(-136 * deg), closeTo(-135 * deg, 1e-12));
  });

  test('page and tool coordinates turn into each other', () {
    const t = GeometryTool(
      kind: GeometryKind.ruler,
      centre: Offset(300, 200),
      angle: 0.7,
    );
    for (final p in const [Offset(1, 2), Offset(-15.5, 1.6), Offset.zero]) {
      expectOffset(toLocal(t, toPage(t, p, 40), 40), p);
    }
    // 1 cm along the ruler is 40 units, turned by the ruler's angle.
    expectOffset(
      toPage(t, const Offset(1, 0), 40),
      const Offset(300, 200) + Offset(math.cos(0.7), math.sin(0.7)) * 40,
    );
  });

  test('the ruler draws along both long edges, outwards', () {
    final edges = straight(GeometryKind.ruler);
    expect(edges, hasLength(2));
    final body = bodyOf(GeometryKind.ruler);
    for (final e in edges) {
      expect((e.b - e.a).distance, closeTo(31, 1e-9));
      final mid = Offset.lerp(e.a, e.b, 0.5)!;
      expect(body.contains(mid + e.outward * 0.1), isFalse);
      expect(body.contains(mid - e.outward * 0.1), isTrue);
      expect(e.outward.distance, closeTo(1, 1e-12));
    }
  });

  test(
    'set squares: 15 cm legs at 90/45/45, and 10 and 17.32 cm at 90/60/30',
    () {
      for (final (kind, legs, angles) in [
        (GeometryKind.setSquare45, [15.0, 15.0], [90.0, 45.0, 45.0]),
        (
          GeometryKind.setSquare60,
          [10.0, 10 * math.sqrt(3)],
          [90.0, 60.0, 30.0],
        ),
      ]) {
        final edges = straight(kind);
        expect(edges, hasLength(3), reason: kind.name);
        final corners = [for (final e in edges) e.a];
        final lengths = [for (final e in edges) (e.b - e.a).distance]..sort();
        expect(lengths[0], closeTo(([...legs]..sort())[0], 1e-9));
        expect(lengths[1], closeTo(([...legs]..sort())[1], 1e-9));
        final found = [
          for (var i = 0; i < 3; i++)
            cornerAngle(corners[(i + 2) % 3], corners[i], corners[(i + 1) % 3]),
        ]..sort();
        final want = [...angles]..sort();
        for (var i = 0; i < 3; i++) {
          expect(found[i], closeTo(want[i], 1e-9), reason: kind.name);
        }
        final body = bodyOf(kind);
        for (final e in edges) {
          final mid = Offset.lerp(e.a, e.b, 0.5)!;
          expect(body.contains(mid + e.outward * 0.1), isFalse);
        }
      }
    },
  );

  test('the protractor: a straight bottom edge and the curved edge', () {
    final edges = edgesOf(GeometryKind.protractor);
    final line = edges.whereType<StraightEdge>().single;
    expect(line.outward, const Offset(0, 1));
    expect((line.b - line.a).distance, closeTo(16, 1e-9));
    final arc = edges.whereType<ArcEdge>().single;
    expect(arc.centre, Offset.zero);
    expect(arc.radius, 8);
    // The upper half (y < 0 on screen): marks 0..180 run from θ = 0 to -π.
    expect({arc.from, arc.to}, {-math.pi, 0.0});
    expect(edgesOf(GeometryKind.compass), isEmpty);
  });

  group('drawing along an edge', () {
    const ruler = GeometryTool(
      kind: GeometryKind.ruler,
      centre: Offset(500, 400),
    );
    final top = straight(GeometryKind.ruler)
        .firstWhere((e) => e.outward.dy < 0);

    test('the ink lies against the edge, from start to now', () {
      final line = lineAlong(
        top,
        ruler,
        40,
        const Offset(300, 330),
        const Offset(420, 320),
        4,
      )!;
      expectOffset(line.$1, const Offset(300, 334));
      expectOffset(line.$2, const Offset(420, 334));
    });

    test('it stops at the end of the ruler', () {
      final line = lineAlong(
        top,
        ruler,
        40,
        const Offset(300, 330),
        const Offset(1500, 320),
        4,
      )!;
      expectOffset(line.$2, const Offset(500 + 15.5 * 40, 334));
    });

    test('a move under a pixel draws nothing', () {
      expect(
        lineAlong(
          top,
          ruler,
          40,
          const Offset(300, 330),
          const Offset(300.5, 330),
          4,
        ),
        isNull,
      );
    });

    test('distance to an edge: plus outside, minus inside', () {
      // The top edge is at y = 400 - 1.6 * 40 = 336.
      expect(
        edgeDistance(top, ruler, 40, const Offset(500, 326)),
        closeTo(10, 1e-9),
      );
      expect(
        edgeDistance(top, ruler, 40, const Offset(500, 346)),
        closeTo(-10, 1e-9),
      );
    });
  });

  test('arcs: a point every degree, both ends included', () {
    const c = Offset(50, 60);
    final arc = arcAlong(c, 100, 0, 90 * deg);
    expect(arc, hasLength(91));
    expectOffset(arc.first, const Offset(100, 0) + c);
    expectOffset(arc.last, const Offset(0, 100) + c, within: 1e-9);
    for (final p in arc) {
      expect((p - c).distance, closeTo(100, 1e-9));
    }
  });
}
