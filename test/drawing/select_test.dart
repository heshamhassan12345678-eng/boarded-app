import 'package:boarded/drawing/drawing_surface.dart';
import 'package:boarded/drawing/items.dart';
import 'package:boarded/drawing/page_content.dart';
import 'package:boarded/drawing/selection.dart';
import 'package:boarded/drawing/zoom_pan.dart';
import 'package:boarded/tools/tool.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class Rig {
  final content = PageContent();
  final viewport = ZoomPan();
  final tools = ToolController()..choose(Tool.select);
  final selection = Selection();
}

Stroke hline(double y) => Stroke(
  kind: StrokeKind.pen,
  color: const Color(0xFF000000),
  width: 3,
  points: [Offset(100, y), Offset(300, y)],
);

Future<Rig> pump(
  WidgetTester tester, {
  List<BoardItem> items = const [],
}) async {
  final r = Rig();
  for (final i in items) {
    r.content.add(i);
  }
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
              selection: r.selection,
            ),
          ),
        ],
      ),
    ),
  );
  return r;
}

Future<void> drag(WidgetTester tester, List<Offset> path) async {
  final g = await tester.startGesture(path.first);
  for (final p in path.skip(1)) {
    await g.moveTo(p);
  }
  await g.up();
  await tester.pump();
}

void main() {
  testWidgets(
    'tap selects the item under the finger; Delete is one undo step',
    (tester) async {
      final r = await pump(tester, items: [hline(100), hline(300)]);
      await tester.tapAt(const Offset(200, 101));
      await tester.pump();
      expect(r.selection.items, {r.content.items.first});
      await tester.tap(find.byKey(const ValueKey('select-delete')));
      await tester.pump();
      expect(r.content.items, hasLength(1));
      expect(r.selection.items, isEmpty);
      r.content.undo();
      expect(r.content.items, hasLength(2));
    },
  );

  testWidgets('dragging the selection moves it', (tester) async {
    final r = await pump(tester, items: [hline(100)]);
    await tester.tapAt(const Offset(200, 100));
    await tester.pump();
    await drag(tester, const [
      Offset(200, 100),
      Offset(220, 130),
      Offset(250, 160),
    ]);
    final moved = r.content.items.single as Stroke;
    expect(moved.points.first, const Offset(150, 160));
    expect(r.selection.items, {moved}, reason: 'the moved item stays selected');
    r.content.undo();
    expect(
      (r.content.items.single as Stroke).points.first,
      const Offset(100, 100),
    );
  });

  testWidgets('the corner handle resizes the selection', (tester) async {
    final r = await pump(tester, items: [hline(100)]);
    await tester.tapAt(const Offset(200, 100));
    await tester.pump();
    final handle = tester.getCenter(
      find.byKey(const ValueKey('select-resize')),
    );
    await drag(tester, [
      handle,
      handle + const Offset(100, 0),
      handle + const Offset(200, 0),
    ]);
    final grown = r.content.items.single as Stroke;
    expect(grown.points.last.dx - grown.points.first.dx, greaterThan(300));
  });

  testWidgets('duplicate puts a copy next to the selection and selects it', (
    tester,
  ) async {
    final r = await pump(tester, items: [hline(100)]);
    await tester.tapAt(const Offset(200, 100));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('select-duplicate')));
    await tester.pump();
    expect(r.content.items, hasLength(2));
    final copy = r.content.items.last as Stroke;
    expect(copy.points.first, const Offset(124, 124));
    expect(r.selection.items, {copy});
  });

  testWidgets('dragging over empty space selects what the box covers', (
    tester,
  ) async {
    final r = await pump(tester, items: [hline(100), hline(400)]);
    await drag(tester, const [
      Offset(50, 50),
      Offset(200, 120),
      Offset(350, 150),
    ]);
    expect(r.selection.items, {r.content.items.first});
  });

  testWidgets('lasso mode selects what the loop goes around', (tester) async {
    final r = await pump(tester, items: [hline(100), hline(400)]);
    r.tools.selectMode = SelectMode.lasso;
    await drag(tester, const [
      Offset(80, 360),
      Offset(330, 360),
      Offset(330, 440),
      Offset(80, 440),
      Offset(80, 365),
    ]);
    expect(r.selection.items, {r.content.items.last});
  });

  testWidgets('a tap on empty space or another tool clears the selection', (
    tester,
  ) async {
    final r = await pump(tester, items: [hline(100)]);
    await tester.tapAt(const Offset(200, 100));
    await tester.pump();
    expect(r.selection.items, isNotEmpty);
    await tester.tapAt(const Offset(600, 500));
    await tester.pump();
    expect(r.selection.items, isEmpty);
    await tester.tapAt(const Offset(200, 100));
    await tester.pump();
    r.tools.choose(Tool.pen);
    await tester.pump();
    expect(r.selection.items, isEmpty);
  });

  testWidgets(
    'the lasso cuts a line at the loop and moves only that part; one undo puts it back',
    (tester) async {
      final original = Stroke(
        kind: StrokeKind.pen,
        color: const Color(0xFF000000),
        width: 3,
        points: const [Offset(100, 300), Offset(500, 300)],
      );
      final r = await pump(tester, items: [original]);
      r.tools.selectMode = SelectMode.lasso;
      await drag(tester, const [
        Offset(250, 250),
        Offset(350, 250),
        Offset(350, 350),
        Offset(250, 350),
        Offset(250, 255),
      ]);
      expect(r.content.items, hasLength(3));
      final chosen = r.selection.items.single as Stroke;
      expect(chosen.points.first.dx, closeTo(250, 2));
      expect(chosen.points.last.dx, closeTo(350, 2));
      await drag(tester, const [
        Offset(300, 300),
        Offset(300, 340),
        Offset(300, 400),
      ]);
      final moved = r.selection.items.single as Stroke;
      expect(moved.points.first.dy, closeTo(400, 1));
      expect(r.content.items, hasLength(3));
      r.content.undo();
      expect(r.content.items.single, same(original));
      r.content.undo(); // the step that put the line on the page: no other step
      expect(r.content.items, isEmpty);
    },
  );

  testWidgets(
    'letting go of a lasso cut without changing it leaves the line whole',
    (tester) async {
      final original = Stroke(
        kind: StrokeKind.pen,
        color: const Color(0xFF000000),
        width: 3,
        points: const [Offset(100, 300), Offset(500, 300)],
      );
      final r = await pump(tester, items: [original]);
      r.tools.selectMode = SelectMode.lasso;
      await drag(tester, const [
        Offset(250, 250),
        Offset(350, 250),
        Offset(350, 350),
        Offset(250, 350),
        Offset(250, 255),
      ]);
      expect(r.content.items, hasLength(3));
      await tester.tapAt(const Offset(700, 100));
      await tester.pump();
      expect(r.content.items.single, same(original));
      r.content.undo(); // the step that put the line on the page: no other step
      expect(r.content.items, isEmpty);
    },
  );
}
