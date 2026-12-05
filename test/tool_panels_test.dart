import 'package:boarded/app.dart';
import 'package:boarded/drawing/colour_sampler.dart';
import 'package:boarded/drawing/items.dart';
import 'package:boarded/storage/board_store.dart';
import 'package:boarded/tools/palette.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<MemoryBoardStore> pumpApp(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final store = MemoryBoardStore();
  await tester.pumpWidget(BoardedApp(store: store));
  await tester.pump();
  return store;
}

Future<void> drawLine(WidgetTester tester, {double y = 300}) async {
  final g = await tester.startGesture(Offset(500, y));
  await g.moveTo(Offset(600, y));
  await g.moveTo(Offset(700, y));
  await g.up();
  await tester.pump();
}

/// The last item saved, after autosave.
Future<Map<String, dynamic>> lastSaved(
  WidgetTester tester,
  MemoryBoardStore store,
) async {
  await tester.pump(const Duration(milliseconds: 1200));
  final page = (store.saved!['pages'] as List).first as Map;
  return Map<String, dynamic>.from((page['items'] as List).last as Map);
}

Future<void> openPanel(WidgetTester tester, String tool) async {
  await tester.tap(find.byKey(ValueKey('tool-$tool')));
  await tester.pumpAndSettle();
  if (find.byKey(ValueKey('panel-$tool')).evaluate().isEmpty) {
    await tester.tap(find.byKey(ValueKey('tool-$tool')));
    await tester.pumpAndSettle();
  }
  expect(find.byKey(ValueKey('panel-$tool')), findsOneWidget);
}

void main() {
  group('shapes and arrows', shapesAndArrows);
  group('select', selectOnBoard);

  testWidgets(
    'pen panel: the 24 standard colours; choosing one colours the ink',
    (tester) async {
      final store = await pumpApp(tester);
      await openPanel(tester, 'pen');
      expect(find.text('Standard colors'), findsOneWidget);
      expect(find.byKey(const ValueKey('pen-colour-23')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('pen-colour-10'))); // red
      await tester.pump();
      await drawLine(tester);
      expect((await lastSaved(tester, store))['color'], '#FFFE0000');
    },
  );

  testWidgets('the weight slider makes the pen thicker', (tester) async {
    final store = await pumpApp(tester);
    await openPanel(tester, 'pen');
    await tester.drag(
      find.byKey(const ValueKey('pen-weight')),
      const Offset(120, 0),
    );
    await tester.pump();
    await drawLine(tester);
    expect((await lastSaved(tester, store))['width'] as num, greaterThan(3));
  });

  testWidgets('marker panel shows the six highlighter inks', (tester) async {
    await pumpApp(tester);
    await openPanel(tester, 'marker');
    expect(find.byKey(const ValueKey('marker-colour-5')), findsOneWidget);
    expect(find.byKey(const ValueKey('marker-colour-6')), findsNothing);
  });

  testWidgets('"+" opens a colour picker; the new colour is added and used', (
    tester,
  ) async {
    final store = await pumpApp(tester);
    await openPanel(tester, 'pen');
    await tester.tap(find.byKey(const ValueKey('custom-add')));
    await tester.pumpAndSettle();
    await tester.tapAt(
      tester.getCenter(find.byKey(const ValueKey('picker-hue'))) +
          const Offset(40, 0),
    );
    await tester.tapAt(
      tester.getTopRight(find.byKey(const ValueKey('picker-shade'))) +
          const Offset(-4, 4),
    );
    await tester.pump();
    await tester.tap(find.text('Add color'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('custom-colour-0')), findsOneWidget);
    await drawLine(tester);
    final colour = (await lastSaved(tester, store))['color'] as String;
    expect(colour, isNot('#FF000000'));
  });

  testWidgets('the eyedropper picks a colour from the board', (tester) async {
    final store = await pumpApp(tester);
    await openPanel(tester, 'pen');
    await tester.tap(find.byKey(const ValueKey('pen-colour-7'))); // green
    await tester.pump();
    await drawLine(tester, y: 400); // drawing closes the panel
    await openPanel(tester, 'pen');
    await tester.tap(
      find.byKey(const ValueKey('pen-colour-5')),
    ); // back to black
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('custom-eyedropper')));
    await tester.pump();
    await tester.tapAt(const Offset(600, 402)); // near the green line
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
    await drawLine(tester, y: 200);
    expect(
      (await lastSaved(tester, store))['color'],
      '#FF${penColours[7].toARGB32().toRadixString(16).substring(2).toUpperCase()}',
    );
  });

  test('sampling finds the ink nearest the tap, not the background', () async {
    final items = <BoardItem>[
      Stroke(
        kind: StrokeKind.pen,
        color: const Color(0xFF0072C5),
        width: 4,
        points: const [Offset(0, 50), Offset(100, 50)],
      ),
    ];
    expect(
      await sampleColour(items, const Offset(50, 53)),
      const Color(0xFF0072C5),
    );
    expect(
      await sampleColour(items, const Offset(50, 90)),
      const Color(0xFFFFFFFF),
    );
  });
}

// ---------------------------------------------------------------------------
// Shapes and arrows

Future<void> dragOnBoard(WidgetTester tester, Offset from, Offset to) async {
  final g = await tester.startGesture(from);
  await g.moveTo(Offset.lerp(from, to, 0.5)!);
  await g.moveTo(to);
  await g.up();
  await tester.pump();
}

void shapesAndArrows() {
  testWidgets('the shapes tool opens its grid of 12; All shapes shows 8 more', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('tool-shapes')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('panel-shapes')), findsOneWidget);
    expect(find.byKey(const ValueKey('shape-blockArrow')), findsOneWidget);
    expect(find.byKey(const ValueKey('shape-hexagon')), findsNothing);
    await tester.tap(find.text('All shapes'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('shape-hexagon')), findsOneWidget);
  });

  testWidgets('choose a star, fill it, drag: a filled star in the pen colour', (
    tester,
  ) async {
    final store = await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('tool-shapes')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shape-fill')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('shape-star')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('panel-shapes')),
      findsNothing,
      reason: 'choosing closes the panel',
    );
    await dragOnBoard(tester, const Offset(500, 200), const Offset(650, 340));
    final item = await lastSaved(tester, store);
    expect(
      (item['type'], item['shape'], item['filled']),
      ('shape', 'star', true),
    );
    expect(item['a'], [500, 200]);
    expect(item['b'], [650, 340]);
  });

  testWidgets('a tap with the shapes tool places a shape of standard size', (
    tester,
  ) async {
    final store = await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('tool-shapes')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shape-ellipse')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(600, 400));
    await tester.pump();
    final item = await lastSaved(tester, store);
    expect(item['a'], [540, 340]);
    expect(item['b'], [660, 460]);
  });

  testWidgets('the arrow in the shape grid draws an arrow line', (
    tester,
  ) async {
    final store = await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('tool-shapes')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shape-arrow')));
    await tester.pumpAndSettle();
    await dragOnBoard(tester, const Offset(500, 300), const Offset(700, 300));
    final item = await lastSaved(tester, store);
    expect((item['type'], item['endTip']), ('line', true));
  });

  testWidgets('arrow tool: settings for both ends, colour and thickness', (
    tester,
  ) async {
    final store = await pumpApp(tester);
    await openPanel(tester, 'arrow');
    await tester.tap(find.byKey(const ValueKey('arrow-both')));
    await tester.tap(find.byKey(const ValueKey('arrow-colour-1'))); // blue
    await tester.drag(
      find.byKey(const ValueKey('arrow-weight')),
      const Offset(80, 0),
    );
    await tester.pump();
    await dragOnBoard(tester, const Offset(500, 300), const Offset(700, 360));
    final item = await lastSaved(tester, store);
    expect(
      (item['type'], item['startTip'], item['endTip']),
      ('line', true, true),
    );
    expect(item['color'], '#FF1E88E5');
    expect(item['width'] as num, greaterThan(4));
  });

  testWidgets('a tap with the arrow tool draws nothing', (tester) async {
    final store = await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('tool-arrow')));
    await tester.pump();
    await tester.tapAt(const Offset(600, 400));
    await tester.pump(const Duration(milliseconds: 1200));
    expect(store.saves, 0);
  });
}

void selectOnBoard() {
  testWidgets('the select panel switches between tap and lasso', (
    tester,
  ) async {
    await pumpApp(tester);
    await openPanel(tester, 'select');
    expect(find.byKey(const ValueKey('select-mode-lasso')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('select-mode-lasso')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('panel-select')), findsNothing);
    await openPanel(tester, 'select');
    final lasso = tester.widget<Container>(
      find.descendant(
        of: find.byKey(const ValueKey('select-mode-lasso')),
        matching: find.byType(Container),
      ),
    );
    expect(
      (lasso.decoration as BoxDecoration).color,
      isNotNull,
      reason: 'lasso is highlighted',
    );
  });

  testWidgets('the Delete key removes what is selected', (tester) async {
    final store = await pumpApp(tester);
    await drawLine(tester);
    await tester.tap(find.byKey(const ValueKey('tool-select')));
    await tester.pump();
    await tester.tapAt(const Offset(600, 300));
    await tester.pump();
    expect(find.byKey(const ValueKey('select-delete')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pump(const Duration(milliseconds: 1200));
    final page = (store.saved!['pages'] as List).first as Map;
    expect(page['items'], isEmpty);
  });
}
