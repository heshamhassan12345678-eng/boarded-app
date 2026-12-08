import 'dart:math' as math;

import 'package:boarded/drawing/items.dart';
import 'package:boarded/geometry/geometry_painter.dart';
import 'package:boarded/geometry/geometry_tool.dart';
import 'package:boarded/tools/tool.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Color, MaterialApp, SizedBox;

import 'geometry_rig.dart';

const double deg = math.pi / 180;

/// A stylus line through [path].
Future<void> pen(
  WidgetTester tester,
  List<Offset> path, {
  int pointer = 7,
}) async {
  final g = await tester.startGesture(
    path.first,
    kind: PointerDeviceKind.stylus,
    pointer: pointer,
  );
  for (final p in path.skip(1)) {
    await g.moveTo(p);
  }
  await g.up();
  await tester.pump();
}

void expectPoint(Offset actual, Offset expected) =>
    expect((actual - expected).distance, lessThan(1e-9), reason: '$actual');

// Ruler at (400, 300), not turned: its top edge is at y = 300 - 1.6 * 40 = 236.
GeometryRig ruler({double angle = 0}) =>
    GeometryRig()
      ..place(GeometryKind.ruler, const Offset(400, 300), angle: angle);

void main() {
  testWidgets('the pen draws a straight line against the top edge', (
    tester,
  ) async {
    final r = ruler();
    await r.pump(tester);
    // 10 px above the edge, wobbling on the way.
    final g = await tester.startGesture(
      const Offset(300, 226),
      kind: PointerDeviceKind.stylus,
    );
    await g.moveTo(const Offset(410, 231));
    await g.moveTo(const Offset(520, 222));
    await tester.pump();
    expect(r.geometry.feedback?.label, '5.5 cm');
    await g.up();
    await tester.pump();
    final s = r.content.items.single as Stroke;
    expect(s.kind, StrokeKind.pen);
    expect(s.color, r.tools.penColor);
    expect(s.width, 3);
    expect(s.pressures, isNull);
    expect(s.points, hasLength(2));
    expectPoint(s.points.first, const Offset(300, 234.5));
    expectPoint(s.points.last, const Offset(520, 234.5));
    expect(r.geometry.feedback, isNull);
    r.content.undo();
    expect(r.content.items, isEmpty, reason: 'one undo step');
    expect(r.of(GeometryKind.ruler).centre, const Offset(400, 300));
  });

  testWidgets('drawing along a ruler repaints the line, not the tools', (
    tester,
  ) async {
    final r = ruler();
    await r.pump(tester);
    final g = await tester.startGesture(
      const Offset(300, 226),
      kind: PointerDeviceKind.stylus,
    );
    await tester.pump();
    final before = r.geometry.paints;
    for (final x in const [340.0, 380.0, 420.0, 460.0]) {
      await g.moveTo(Offset(x, 226));
      await tester.pump();
    }
    expect(r.geometry.feedback?.label, '4.0 cm');
    expect(r.geometry.paints, before, reason: 'the ruler did not change');
    await g.up();
    await tester.pump();
  });

  testWidgets('along a turned ruler the line keeps its angle, wobble or not', (
    tester,
  ) async {
    final r = ruler(angle: 30 * deg);
    await r.pump(tester);
    final t = r.of(GeometryKind.ruler);
    Offset outside(double cm, double px) =>
        toPage(t, Offset(cm, -1.6), 40) +
        Offset(math.sin(30 * deg), -math.cos(30 * deg)) * px;
    await pen(tester, [
      outside(-6, 10),
      outside(-2, 4),
      outside(1, 15),
      outside(5, 7),
    ]);
    final s = r.content.items.single as Stroke;
    final d = s.points.last - s.points.first;
    expect(d.dy / d.dx, closeTo(math.tan(30 * deg), 1e-9));
  });

  testWidgets('the highlighter draws its own ink along the edge', (
    tester,
  ) async {
    final r = ruler()..tools.choose(Tool.marker);
    await r.pump(tester);
    await pen(tester, const [Offset(300, 226), Offset(420, 226)]);
    final s = r.content.items.single as Stroke;
    expect(s.kind, StrokeKind.highlighter);
    expect(s.color, r.tools.markerColor);
    expect(s.width, r.tools.markerWidth);
    expectPoint(s.points.first, Offset(300, 236 - r.tools.markerWidth / 2));
  });

  testWidgets('a finger holds the ruler while the stylus draws along it', (
    tester,
  ) async {
    final r = ruler();
    await r.pump(tester);
    final hold = await tester.startGesture(const Offset(400, 300), pointer: 1);
    await tester.pump();
    await pen(tester, const [Offset(300, 230), Offset(500, 228)], pointer: 2);
    await hold.up();
    await tester.pump();
    expect(r.of(GeometryKind.ruler).centre, const Offset(400, 300));
    final s = r.content.items.single as Stroke;
    expectPoint(s.points.first, const Offset(300, 234.5));
    expectPoint(s.points.last, const Offset(500, 234.5));
  });

  testWidgets('fingers only: one holds, the other draws along the edge', (
    tester,
  ) async {
    final r = ruler();
    await r.pump(tester);
    final hold = await tester.startGesture(const Offset(400, 300), pointer: 1);
    final draw = await tester.startGesture(const Offset(300, 226), pointer: 2);
    await draw.moveTo(const Offset(450, 226));
    await draw.up();
    await hold.up();
    await tester.pump();
    expect(r.of(GeometryKind.ruler).centre, const Offset(400, 300));
    final s = r.content.items.single as Stroke;
    expectPoint(s.points.first, const Offset(300, 234.5));
    expectPoint(s.points.last, const Offset(450, 234.5));
  });

  testWidgets('a pen starting at the end by the × draws, it does not '
      'take the ruler away', (tester) async {
    // Its right end (x = 120 + 620 = 740), the × just past it.
    final r = GeometryRig()..place(GeometryKind.ruler, const Offset(120, 300));
    await r.pump(tester);
    final x = closeButtonAt(r.of(GeometryKind.ruler), 40, r.viewport);
    expect(x.dx, closeTo(762, 1e-9));
    expect(x.dy, closeTo(300, 1e-9));
    // Just above the top edge at its very end, drawing right to left.
    const start = Offset(739, 236 - 4);
    await pen(tester, [start, start - const Offset(200, 0)]);
    expect(r.geometry.of(GeometryKind.ruler), isNotNull);
    final s = r.content.items.single as Stroke;
    expectPoint(s.points.first, const Offset(739, 234.5));
    expectPoint(s.points.last, const Offset(539, 234.5));
  });

  testWidgets('a tap near an edge adds nothing', (tester) async {
    final r = ruler();
    await r.pump(tester);
    await pen(tester, const [Offset(300, 230)]);
    expect(r.content.items, isEmpty);
    expect(r.content.canUndo, isFalse);
  });

  testWidgets('with the eraser or select chosen, near an edge does their job', (
    tester,
  ) async {
    final r = ruler();
    // A short line 16 px above the ruler.
    r.content.add(
      Stroke(
        kind: StrokeKind.pen,
        color: const Color(0xFF000000),
        width: 3,
        points: const [Offset(300, 220), Offset(340, 220)],
      ),
    );
    r.tools.choose(Tool.select);
    await r.pump(tester);
    // A box around the line, starting 10 px above the edge.
    await pen(tester, const [
      Offset(290, 226),
      Offset(330, 210),
      Offset(360, 200),
    ]);
    expect(r.selection.items, hasLength(1));
    expect(r.content.items, hasLength(1));

    r.tools.choose(Tool.eraser);
    await tester.pump();
    await pen(tester, const [Offset(320, 226), Offset(320, 214)]);
    expect(r.content.items, isEmpty, reason: 'erased');

    // The body still slides the ruler.
    await pen(tester, const [Offset(400, 300), Offset(400, 320)]);
    expect(r.of(GeometryKind.ruler).centre, const Offset(400, 320));
  });

  testWidgets('set square and protractor edges draw along their sides', (
    tester,
  ) async {
    // One at a time: a 16 cm protractor would lie over the set square.
    final r = GeometryRig()
      ..place(GeometryKind.setSquare45, const Offset(250, 300));
    await r.pump(tester);
    // The 45° set square's long side runs from (10, 5) to (-5, -10) cm.
    final sq = r.of(GeometryKind.setSquare45);
    final n = const Offset(1, -1) / math.sqrt2;
    await pen(tester, [
      toPage(sq, const Offset(5, 0), 40) + n * 10,
      toPage(sq, const Offset(-1, -6), 40) + n * 6,
    ]);
    final s = r.content.items.single as Stroke;
    final d = s.points.last - s.points.first;
    expect(d.dy / d.dx, closeTo(1, 1e-9));

    r.geometry.remove(GeometryKind.setSquare45);
    r.place(GeometryKind.protractor, const Offset(600, 300));
    await tester.pump();
    // The protractor's bottom edge is 0.8 cm under its centre.
    await pen(tester, const [Offset(560, 340), Offset(660, 345)]);
    final b = r.content.items.last as Stroke;
    expectPoint(b.points.first, const Offset(560, 333.5));
    expectPoint(b.points.last, const Offset(660, 333.5));
  });

  testWidgets('after a stylus, a finger near an edge moves the board', (
    tester,
  ) async {
    final r = ruler();
    await r.pump(tester);
    await pen(tester, const [Offset(100, 550), Offset(150, 560)]);
    final f = await tester.startGesture(const Offset(300, 226));
    await f.moveTo(const Offset(300, 200));
    await f.up();
    await tester.pump();
    expect(r.viewport.offset, const Offset(0, -26));
    expect(r.content.items, hasLength(1));
  });

  group('protractor arcs', () {
    // Protractor at (500, 400): marks are read as on a school protractor, 0°
    // at the right end of the baseline, counting anticlockwise on screen.
    Offset mark(double degrees, {double out = 10}) =>
        const Offset(500, 400) +
        Offset(math.cos(-degrees * deg), math.sin(-degrees * deg)) *
            (320 + out);

    GeometryRig protractor() =>
        GeometryRig()..place(GeometryKind.protractor, const Offset(500, 400));

    testWidgets('the curved edge draws an arc against it', (tester) async {
      final r = protractor();
      await r.pump(tester);
      final g = await tester.startGesture(
        mark(150),
        kind: PointerDeviceKind.stylus,
      );
      for (final m in const [130.0, 100.0, 75.0, 60.0]) {
        await g.moveTo(mark(m, out: m % 20));
      }
      await tester.pump();
      expect(r.geometry.feedback?.label, '90°');
      await g.up();
      await tester.pump();
      final s = r.content.items.single as Stroke;
      expect(s.points, hasLength(91));
      for (final p in s.points) {
        expect((p - const Offset(500, 400)).distance, closeTo(321.5, 1e-6));
      }
      expectPoint(
        s.points.first,
        const Offset(500, 400) +
            Offset(math.cos(-150 * deg), math.sin(-150 * deg)) * 321.5,
      );
      expectPoint(
        s.points.last,
        const Offset(500, 400) +
            Offset(math.cos(-60 * deg), math.sin(-60 * deg)) * 321.5,
      );
      expect(r.of(GeometryKind.protractor).centre, const Offset(500, 400));
    });

    testWidgets('the arc stops at the ends of the scale', (tester) async {
      final r = protractor();
      await r.pump(tester);
      await pen(tester, [mark(30), mark(10), mark(-5), mark(-20)]);
      final s = r.content.items.single as Stroke;
      expect(s.points, hasLength(31));
      expectPoint(s.points.last, const Offset(821.5, 400));
    });

    testWidgets('going back to the start draws nothing', (tester) async {
      final r = protractor();
      await r.pump(tester);
      await pen(tester, [mark(120), mark(100), mark(120)]);
      expect(r.content.items, isEmpty);
    });
  });

  testWidgets('the length disappears when the page goes away mid-line', (
    tester,
  ) async {
    final r = ruler();
    await r.pump(tester);
    final g = await tester.startGesture(
      const Offset(300, 230),
      kind: PointerDeviceKind.stylus,
    );
    await g.moveTo(const Offset(400, 230));
    await tester.pump();
    expect(
      r.geometry.feedback?.label,
      isNotNull,
      reason: 'shown while drawing',
    );
    // Another page (its own surface) replaces this one before the pen lifts.
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    expect(r.geometry.feedback, isNull);
    await g.up();
  });
}
