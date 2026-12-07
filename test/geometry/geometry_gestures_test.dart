import 'dart:math' as math;

import 'package:boarded/geometry/geometry_tool.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';

import 'geometry_rig.dart';

const double deg = math.pi / 180;

void main() {
  testWidgets('one finger on a tool slides it', (tester) async {
    final r = GeometryRig()..place(GeometryKind.ruler, const Offset(400, 300));
    await r.pump(tester);
    final g = await tester.startGesture(const Offset(400, 300));
    await g.moveTo(const Offset(430, 315));
    await g.moveTo(const Offset(460, 330));
    await g.up();
    await tester.pump();
    expect(r.of(GeometryKind.ruler).centre, const Offset(460, 330));
    expect(r.of(GeometryKind.ruler).angle, 0);
    expect(r.content.items, isEmpty, reason: 'sliding draws nothing');
  });

  testWidgets('two fingers on a tool turn it, clicking into 30°', (
    tester,
  ) async {
    final r = GeometryRig()..place(GeometryKind.ruler, const Offset(400, 300));
    await r.pump(tester);
    final a = await tester.startGesture(const Offset(350, 300), pointer: 1);
    final b = await tester.startGesture(const Offset(450, 300), pointer: 2);
    await b.moveTo(const Offset(450, 340));
    await tester.pump();
    expect(r.of(GeometryKind.ruler).angle, closeTo(math.atan2(40, 100), 1e-9));
    expect(r.geometry.feedback?.label, '22°');
    // The point under the first finger stays under it.
    final local = toLocal(
      r.of(GeometryKind.ruler),
      const Offset(350, 300),
      r.geometry.unitsPerCm,
    );
    expect((local - const Offset(-1.25, 0)).distance, lessThan(1e-9));

    await b.moveTo(Offset(450, 300 + 100 * math.tan(29 * deg)));
    await tester.pump();
    expect(r.of(GeometryKind.ruler).angle, closeTo(30 * deg, 1e-9));
    expect(r.geometry.feedback?.label, '30°');
    await b.up();
    await a.up();
    await tester.pump();
    expect(r.geometry.feedback, isNull);
    expect(r.viewport.scale, 1, reason: 'the board did not zoom');
  });

  testWidgets('two fingers away from the tools still zoom the board', (
    tester,
  ) async {
    final r = GeometryRig()..place(GeometryKind.ruler, const Offset(400, 100));
    await r.pump(tester);
    final a = await tester.startGesture(const Offset(300, 450), pointer: 1);
    final b = await tester.startGesture(const Offset(500, 450), pointer: 2);
    await a.moveTo(const Offset(250, 450));
    await b.moveTo(const Offset(550, 450));
    await a.up();
    await b.up();
    await tester.pump();
    expect(r.viewport.scale, closeTo(1.5, 1e-6));
    expect(r.of(GeometryKind.ruler).centre, const Offset(400, 100));
  });

  testWidgets('the tool on top gets the touch', (tester) async {
    final r = GeometryRig()
      ..place(GeometryKind.ruler, const Offset(400, 300))
      ..place(GeometryKind.protractor, const Offset(400, 420));
    await r.pump(tester);
    final g = await tester.startGesture(const Offset(400, 330));
    await g.moveTo(const Offset(420, 330));
    await g.up();
    await tester.pump();
    expect(r.of(GeometryKind.protractor).centre, const Offset(420, 420));
    expect(r.of(GeometryKind.ruler).centre, const Offset(400, 300));
  });

  testWidgets('a mouse slides a tool with the left button; right pans', (
    tester,
  ) async {
    final r = GeometryRig()..place(GeometryKind.ruler, const Offset(400, 300));
    await r.pump(tester);
    final left = await tester.startGesture(
      const Offset(400, 310),
      kind: PointerDeviceKind.mouse,
    );
    await left.moveTo(const Offset(440, 310));
    await left.up();
    await tester.pump();
    expect(r.of(GeometryKind.ruler).centre, const Offset(440, 300));

    final right = await tester.startGesture(
      const Offset(440, 310),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryButton,
    );
    await right.moveTo(const Offset(500, 310));
    await right.up();
    await tester.pump();
    expect(r.viewport.offset, const Offset(60, 0));
    expect(r.of(GeometryKind.ruler).centre, const Offset(440, 300));
  });

  testWidgets('after a stylus: a finger still slides a tool; off it, it pans', (
    tester,
  ) async {
    final r = GeometryRig()..place(GeometryKind.ruler, const Offset(400, 300));
    await r.pump(tester);
    // The stylus writes once somewhere else.
    final pen = await tester.startGesture(
      const Offset(100, 550),
      kind: PointerDeviceKind.stylus,
    );
    await pen.moveTo(const Offset(150, 560));
    await pen.up();
    await tester.pump();
    expect(r.content.items, hasLength(1));

    final f = await tester.startGesture(const Offset(400, 300));
    await f.moveTo(const Offset(400, 340));
    await f.up();
    await tester.pump();
    expect(r.of(GeometryKind.ruler).centre, const Offset(400, 340));

    final pan = await tester.startGesture(const Offset(400, 520));
    await pan.moveTo(const Offset(400, 560));
    await pan.up();
    await tester.pump();
    expect(r.viewport.offset, const Offset(0, 40));
    expect(r.content.items, hasLength(1), reason: 'fingers do not draw');
  });
}
