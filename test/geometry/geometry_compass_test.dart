import 'dart:math' as math;

import 'package:boarded/drawing/items.dart';
import 'package:boarded/geometry/geometry_painter.dart';
import 'package:boarded/geometry/geometry_tool.dart';
import 'package:boarded/tools/tool.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';

import 'geometry_rig.dart';

const double deg = math.pi / 180;
const Offset needle = Offset(400, 550);

void expectPoint(Offset actual, Offset expected) =>
    expect((actual - expected).distance, lessThan(1e-6), reason: '$actual');

/// A compass with its needle at [needle], open 4 cm, pencil to the right.
GeometryRig compass() => GeometryRig()..place(GeometryKind.compass, needle);

Offset turn(Offset p, double radians) {
  final d = p - needle;
  final c = math.cos(radians), s = math.sin(radians);
  return needle + Offset(d.dx * c - d.dy * s, d.dx * s + d.dy * c);
}

/// Drags the compass handle round the needle by [degrees], in 10° steps.
Future<void> turnHandle(
  WidgetTester tester,
  GeometryRig r,
  double degrees, {
  PointerDeviceKind kind = PointerDeviceKind.stylus,
}) async {
  final handle = compassParts(r.of(GeometryKind.compass), 40).handle;
  final g = await tester.startGesture(handle, kind: kind);
  final steps = (degrees.abs() / 10).ceil();
  for (var i = 1; i <= steps; i++) {
    await g.moveTo(turn(handle, degrees * deg * i / steps));
  }
  await g.up();
  await tester.pump();
}

void main() {
  testWidgets('dragging the pencil leg opens and closes the compass', (
    tester,
  ) async {
    final r = compass();
    await r.pump(tester);
    final g = await tester.startGesture(const Offset(560, 550));
    await g.moveTo(const Offset(580, 550));
    await g.moveTo(const Offset(600, 550));
    await tester.pump();
    expect(r.of(GeometryKind.compass).radius, closeTo(5, 1e-9));
    expect(r.geometry.feedback?.label, 'r = 5.0 cm');
    await g.moveTo(const Offset(1400, 550));
    expect(r.of(GeometryKind.compass).radius, 20);
    await g.moveTo(needle + const Offset(3, 0));
    expect(r.of(GeometryKind.compass).radius, 0.5);
    await g.moveTo(const Offset(600, 550));
    await g.up();
    await tester.pump();
    expect(r.of(GeometryKind.compass).radius, closeTo(5, 1e-9));
    expect(r.of(GeometryKind.compass).centre, needle);
    expect(r.content.items, isEmpty);
    expect(r.geometry.feedback, isNull);
  });

  testWidgets('turning the handle draws an arc with the pencil', (
    tester,
  ) async {
    final r = compass();
    await r.pump(tester);
    await turnHandle(tester, r, 90);
    final s = r.content.items.single as Stroke;
    expect(s.kind, StrokeKind.pen);
    expect(s.color, r.tools.penColor);
    expect(s.points, hasLength(91));
    for (final p in s.points) {
      expect((p - needle).distance, closeTo(160, 1e-6));
    }
    expectPoint(s.points.first, const Offset(560, 550));
    expectPoint(s.points.last, const Offset(400, 710));
    expect(r.of(GeometryKind.compass).pencilAngle, closeTo(90 * deg, 1e-6));
    expect(r.of(GeometryKind.compass).centre, needle);
  });

  testWidgets('grabbing the handle on its × side still turns it', (
    tester,
  ) async {
    final r = compass();
    await r.pump(tester);
    final parts = compassParts(r.of(GeometryKind.compass), 40);
    // 20 px from the handle's middle, towards the ×: still the handle.
    final x = closeButtonAt(r.of(GeometryKind.compass), 40, r.viewport);
    final towards = (x - parts.handle) / (x - parts.handle).distance;
    final grab = parts.handle + towards * 20;
    final g = await tester.startGesture(grab);
    for (var d = 10; d <= 60; d += 10) {
      await g.moveTo(turn(grab, d * deg));
    }
    await g.up();
    await tester.pump();
    expect(r.geometry.of(GeometryKind.compass), isNotNull);
    expect(r.content.items, hasLength(1));
  });

  testWidgets('a full turn draws a closed circle, and no more', (tester) async {
    final r = compass();
    await r.pump(tester);
    await turnHandle(tester, r, 400);
    final s = r.content.items.single as Stroke;
    expect(s.points, hasLength(361));
    expectPoint(s.points.first, s.points.last);
  });

  testWidgets('turning back to the start draws nothing', (tester) async {
    final r = compass();
    await r.pump(tester);
    final handle = compassParts(r.of(GeometryKind.compass), 40).handle;
    final g = await tester.startGesture(handle);
    await g.moveTo(turn(handle, 20 * deg));
    await g.moveTo(turn(handle, 0));
    await g.up();
    await tester.pump();
    expect(r.content.items, isEmpty);
  });

  testWidgets('the needle and the legs slide the whole compass', (
    tester,
  ) async {
    final r = compass();
    await r.pump(tester);
    final g = await tester.startGesture(needle);
    await g.moveTo(needle + const Offset(20, -10));
    await g.up();
    await tester.pump();
    expect(r.of(GeometryKind.compass).centre, needle + const Offset(20, -10));
    expect(r.of(GeometryKind.compass).radius, 4);
    // A leg, halfway up.
    final parts = compassParts(r.of(GeometryKind.compass), 40);
    final leg = Offset.lerp(parts.needle, parts.hinge, 0.5)!;
    final h = await tester.startGesture(leg);
    await h.moveTo(leg + const Offset(-20, 10));
    await h.up();
    await tester.pump();
    expect(r.of(GeometryKind.compass).centre, needle);
    expect(r.content.items, isEmpty);
  });

  testWidgets('with the highlighter chosen it draws highlighter ink', (
    tester,
  ) async {
    final r = compass()..tools.choose(Tool.marker);
    await r.pump(tester);
    await turnHandle(tester, r, 45);
    final s = r.content.items.single as Stroke;
    expect(s.kind, StrokeKind.highlighter);
    expect(s.width, r.tools.markerWidth);
  });
}
