import 'dart:ui' show Color, Offset, PointerDeviceKind;

import 'package:boarded/drawing/drawing_surface.dart';
import 'package:boarded/drawing/page_content.dart';
import 'package:boarded/drawing/items.dart';
import 'package:boarded/drawing/zoom_pan.dart';
import 'package:boarded/tools/tool.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class Rig {
  final content = PageContent();
  final viewport = ZoomPan();
  final tools = ToolController();
}

Future<Rig> pumpSurface(WidgetTester tester, {Rig? rig}) async {
  final r = rig ?? Rig();
  tester.view.physicalSize = const Size(800, 600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Stack(
        children: [
          Positioned.fill(
            child: DrawingSurface(
              content: r.content,
              viewport: r.viewport,
              tools: r.tools,
            ),
          ),
        ],
      ),
    ),
  );
  return r;
}

Future<void> drag(
  WidgetTester tester,
  List<Offset> path, {
  PointerDeviceKind kind = PointerDeviceKind.touch,
  int buttons = kPrimaryButton,
  int pointer = 1,
}) async {
  final g = await tester.startGesture(
    path.first,
    kind: kind,
    buttons: buttons,
    pointer: pointer,
  );
  for (final p in path.skip(1)) {
    await g.moveTo(p);
  }
  await g.up();
  await tester.pump();
}

Stroke hline(double y) => Stroke(
  kind: StrokeKind.pen,
  color: const Color(0xFF000000),
  width: 3,
  points: [Offset(100, y), Offset(300, y)],
);

void main() {
  testWidgets('one finger draws a pen stroke where it moves', (tester) async {
    final r = await pumpSurface(tester);
    await drag(tester, const [
      Offset(100, 100),
      Offset(140, 120),
      Offset(200, 150),
    ]);
    final s = r.content.items.single as Stroke;
    expect(s.kind, StrokeKind.pen);
    expect(s.color, r.tools.penColor);
    expect(s.points.first, const Offset(100, 100));
    expect(s.points.last, const Offset(200, 150));
    expect(s.pressures, isNull, reason: 'fingers have no real pressure');
  });

  testWidgets('a tap makes a dot', (tester) async {
    final r = await pumpSurface(tester);
    await tester.tapAt(const Offset(50, 60));
    await tester.pump();
    expect((r.content.items.single as Stroke).points, const [Offset(50, 60)]);
  });

  testWidgets(
    'the marker draws highlighter strokes; a stylus records pressure',
    (tester) async {
      final r = await pumpSurface(tester);
      r.tools.choose(Tool.marker);
      await drag(tester, const [Offset(10, 10), Offset(90, 10)]);
      expect((r.content.items.single as Stroke).kind, StrokeKind.highlighter);
      r.tools.choose(Tool.pen);
      await drag(tester, const [
        Offset(10, 50),
        Offset(90, 50),
      ], kind: PointerDeviceKind.stylus);
      expect((r.content.items.last as Stroke).pressures, isNotNull);
    },
  );

  testWidgets('drawing is drawn in page coordinates when zoomed and moved', (
    tester,
  ) async {
    final r = Rig();
    r.viewport.setView(2, const Offset(100, 0));
    await pumpSurface(tester, rig: r);
    await drag(tester, const [Offset(300, 200), Offset(400, 200)]);
    expect(
      (r.content.items.single as Stroke).points.first,
      const Offset(100, 100),
    );
  });

  testWidgets('two fingers zoom and move without drawing', (tester) async {
    final r = await pumpSurface(tester);
    final a = await tester.startGesture(const Offset(300, 300), pointer: 1);
    final b = await tester.startGesture(const Offset(400, 300), pointer: 2);
    await a.moveTo(const Offset(250, 300));
    await b.moveTo(const Offset(450, 300));
    await a.up();
    await b.up();
    await tester.pump();
    expect(r.viewport.scale, closeTo(2, 0.01));
    expect(
      r.content.items,
      isEmpty,
      reason: 'the first finger\'s line is dropped',
    );
  });

  testWidgets(
    'after a stylus is used, a finger moves the board instead of drawing',
    (tester) async {
      final r = await pumpSurface(tester);
      await drag(
        tester,
        const [Offset(10, 10), Offset(50, 10)],
        kind: PointerDeviceKind.stylus,
        pointer: 7,
      );
      await drag(tester, const [
        Offset(300, 300),
        Offset(340, 330),
      ], pointer: 8);
      expect(r.content.items, hasLength(1));
      expect(r.viewport.offset, const Offset(40, 30));
    },
  );

  testWidgets('the back of a stylus erases', (tester) async {
    final r = Rig();
    r.content.add(hline(100));
    await pumpSurface(tester, rig: r);
    await drag(tester, const [
      Offset(200, 80),
      Offset(200, 120),
    ], kind: PointerDeviceKind.invertedStylus);
    expect(r.content.items, isEmpty);
  });

  testWidgets('part eraser removes whole strokes in one undo step', (
    tester,
  ) async {
    final r = Rig();
    r.content
      ..add(hline(100))
      ..add(hline(200));
    r.tools.choose(Tool.eraser);
    await pumpSurface(tester, rig: r);
    await drag(tester, const [Offset(150, 80), Offset(150, 220)]);
    expect(r.content.items, isEmpty);
    r.content.undo();
    expect(r.content.items, hasLength(2));
  });

  group('eraser size', () {
    testWidgets('a bigger pixel eraser reaches further', (tester) async {
      final r = Rig();
      r.content.add(hline(100));
      r.tools
        ..choose(Tool.eraser)
        ..eraserMode = EraserMode.pixel;
      expect(r.tools.eraserSizeOf(EraserMode.pixel), 28);
      await pumpSurface(tester, rig: r);
      // 30 px from the line: out of reach of the standard 28 px eraser.
      await drag(tester, const [Offset(200, 60), Offset(200, 70)]);
      expect(r.content.items, hasLength(1), reason: 'not touched at 28 px');
      r.tools.setEraserSize(EraserMode.pixel, 80);
      await drag(tester, const [Offset(200, 60), Offset(200, 70)]);
      expect(r.content.items, hasLength(2), reason: 'cut in two at 80 px');
    });

    testWidgets('the part eraser keeps its own size', (tester) async {
      final r = Rig();
      r.content.add(hline(100));
      r.tools
        ..choose(Tool.eraser)
        ..eraserMode = EraserMode.part
        ..setEraserSize(EraserMode.pixel, 160);
      expect(r.tools.eraserSizeOf(EraserMode.part), 20);
      await pumpSurface(tester, rig: r);
      // 25 px from the line.
      await drag(tester, const [Offset(150, 75), Offset(160, 75)]);
      expect(r.content.items, hasLength(1), reason: 'part eraser is still 20');
      r.tools.setEraserSize(EraserMode.part, 60);
      await drag(tester, const [Offset(150, 75), Offset(160, 75)]);
      expect(r.content.items, isEmpty);
    });

    test('sizes are kept within 8 to 160 px; the lasso has none', () {
      final tools = ToolController()
        ..setEraserSize(EraserMode.pixel, 2)
        ..setEraserSize(EraserMode.part, 900);
      expect(
        tools.eraserSizeOf(EraserMode.pixel),
        ToolController.minEraserSize,
      );
      expect(tools.eraserSizeOf(EraserMode.part), ToolController.maxEraserSize);
      expect(ToolController.minEraserSize, 8);
      expect(ToolController.maxEraserSize, 160);
      expect(tools.eraserSizeOf(EraserMode.lasso), isNull);
    });
  });

  testWidgets('lasso eraser removes what the loop goes around, on release', (
    tester,
  ) async {
    final r = Rig();
    r.content
      ..add(hline(100))
      ..add(hline(400));
    r.tools
      ..choose(Tool.eraser)
      ..eraserMode = EraserMode.lasso;
    await pumpSurface(tester, rig: r);
    await drag(tester, const [
      Offset(80, 60),
      Offset(330, 60),
      Offset(330, 140),
      Offset(80, 140),
      Offset(80, 70),
    ]);
    expect((r.content.items.single as Stroke).points.first.dy, 400);
  });

  testWidgets('pixel eraser cuts a stroke in two', (tester) async {
    final r = Rig();
    r.content.add(hline(100));
    r.tools
      ..choose(Tool.eraser)
      ..eraserMode = EraserMode.pixel;
    await pumpSurface(tester, rig: r);
    await drag(tester, const [Offset(200, 80), Offset(200, 120)]);
    expect(r.content.items, hasLength(2));
  });

  testWidgets(
    'a tool still to come and the right mouse button move the board',
    (tester) async {
      final r = await pumpSurface(tester);
      r.tools.choose(Tool.ruler);
      await drag(tester, const [Offset(100, 100), Offset(130, 110)]);
      expect(r.viewport.offset, const Offset(30, 10));
      r.tools.choose(Tool.pen);
      await drag(
        tester,
        const [Offset(100, 100), Offset(90, 100)],
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      expect(r.viewport.offset, const Offset(20, 10));
      expect(r.content.items, isEmpty);
    },
  );

  testWidgets('mouse wheel scrolls; with Ctrl it zooms', (tester) async {
    final r = await pumpSurface(tester);
    await tester.sendEventToBinding(
      const PointerScrollEvent(
        position: Offset(200, 200),
        scrollDelta: Offset(0, 50),
      ),
    );
    expect(r.viewport.offset, const Offset(0, -50));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendEventToBinding(
      const PointerScrollEvent(
        position: Offset(200, 200),
        scrollDelta: Offset(0, -100),
      ),
    );
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(r.viewport.scale, greaterThan(1));
  });

  testWidgets('a cancelled touch leaves nothing behind', (tester) async {
    final r = await pumpSurface(tester);
    final g = await tester.startGesture(const Offset(10, 10));
    await g.moveTo(const Offset(60, 60));
    await g.cancel();
    await tester.pump();
    expect(r.content.items, isEmpty);
  });
}
