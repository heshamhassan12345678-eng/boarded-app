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

  testWidgets('the eraser panel sets the size of the chosen eraser', (
    tester,
  ) async {
    await pumpApp(tester);
    await openPanel(tester, 'eraser');
    await tester.tap(find.text('Pixel eraser'));
    await tester.pumpAndSettle();
    await openPanel(tester, 'eraser');
    final size = find.byKey(const ValueKey('eraser-size'));
    expect(size, findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('panel-eraser')),
        matching: find.text('28 px'),
      ),
      findsOneWidget,
    );
    await tester.drag(size, const Offset(60, 0));
    await tester.pump();
    expect(find.text('28 px'), findsNothing, reason: 'the pixel eraser grew');
    expect(
      find.byKey(const ValueKey('panel-eraser')),
      findsOneWidget,
      reason: 'the panel stays open while the slider moves',
    );
    // The part eraser kept its own size.
    await tester.tap(find.text('Part eraser'));
    await tester.pumpAndSettle();
    await openPanel(tester, 'eraser');
    expect(find.text('20 px'), findsOneWidget);
    // The lasso eraser has no size.
    await tester.tap(find.text('Lasso eraser'));
    await tester.pumpAndSettle();
    await openPanel(tester, 'eraser');
    expect(find.byKey(const ValueKey('eraser-size')), findsNothing);
  });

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

Future<void> tapShape(WidgetTester tester, String name) async {
  final key = find.byKey(ValueKey('shape-$name'));
  await tester.ensureVisible(key);
  await tester.pumpAndSettle();
  await tester.tap(key);
  await tester.pumpAndSettle();
}

void shapesAndArrows() {
  testWidgets('the hand tool is gone from the toolbar', (tester) async {
    await pumpApp(tester);
    expect(find.byKey(const ValueKey('tool-hand')), findsNothing);
    expect(find.byKey(const ValueKey('tool-select')), findsOneWidget);
  });

  testWidgets('the shape panel has groups that fold; Basic shapes is open', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('tool-shapes')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('panel-shapes')), findsOneWidget);
    expect(find.byKey(const ValueKey('shape-cube')), findsOneWidget);
    expect(find.byKey(const ValueKey('shape-database')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('shape-group-flowchart')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('shape-database')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('shape-group-basic')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('shape-cube')), findsNothing);
  });

  testWidgets(
    'shape style: line colour, dashed, fill colour with its opacity',
    (tester) async {
      final store = await pumpApp(tester);
      await tester.tap(find.byKey(const ValueKey('tool-shapes')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('shape-tab-style')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('shape-colour-2'))); // red
      await tester.tap(find.byKey(const ValueKey('shape-line-dashed')));
      await tester.tap(find.byKey(const ValueKey('shape-fill')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('shape-fill-colour-5')),
      ); // green
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('shape-tab-shapes')));
      await tester.pumpAndSettle();
      await tapShape(tester, 'star');
      expect(
        find.byKey(const ValueKey('panel-shapes')),
        findsNothing,
        reason: 'choosing closes the panel',
      );
      await dragOnBoard(tester, const Offset(500, 200), const Offset(650, 340));
      final item = await lastSaved(tester, store);
      expect((item['type'], item['shape']), ('shape', 'star'));
      expect(item['color'], '#FFE53935');
      expect(item['line'], 'dashed');
      expect(item['fill'], '#4043A047', reason: 'green at the default 25%');
      expect(item['a'], [500, 200]);
      expect(item['b'], [650, 340]);
    },
  );

  testWidgets('a tap with the shapes tool places a shape of standard size', (
    tester,
  ) async {
    final store = await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('tool-shapes')));
    await tester.pumpAndSettle();
    await tapShape(tester, 'ellipse');
    await tester.tapAt(const Offset(600, 400));
    await tester.pump();
    final item = await lastSaved(tester, store);
    expect(item['a'], [540, 340]);
    expect(item['b'], [660, 460]);
  });

  testWidgets('connectors: the elbow arrow draws steps with an arrow head', (
    tester,
  ) async {
    final store = await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('tool-shapes')));
    await tester.pumpAndSettle();
    final group = find.byKey(const ValueKey('shape-group-connectors'));
    await tester.ensureVisible(group);
    await tester.pumpAndSettle();
    await tester.tap(group);
    await tester.pumpAndSettle();
    await tapShape(tester, 'elbowArrow');
    await dragOnBoard(tester, const Offset(500, 300), const Offset(700, 400));
    final item = await lastSaved(tester, store);
    expect(
      (item['type'], item['end'], item['elbow']),
      ('line', 'triangle', true),
    );
  });

  testWidgets('arrow tool: a tip for each end, dotted, colour and thickness', (
    tester,
  ) async {
    final store = await pumpApp(tester);
    await openPanel(tester, 'arrow');
    await tester.tap(find.byKey(const ValueKey('arrow-start-dot')));
    await tester.tap(find.byKey(const ValueKey('arrow-end-diamond')));
    await tester.tap(find.byKey(const ValueKey('arrow-line-dotted')));
    await tester.tap(find.byKey(const ValueKey('arrow-colour-1'))); // blue
    await tester.drag(
      find.byKey(const ValueKey('arrow-weight')),
      const Offset(80, 0),
    );
    await tester.pump();
    await dragOnBoard(tester, const Offset(500, 300), const Offset(700, 360));
    final item = await lastSaved(tester, store);
    expect(
      (item['type'], item['start'], item['end'], item['line']),
      ('line', 'dot', 'diamond', 'dotted'),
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

  testWidgets('pen opacity: the ink can be made see-through', (tester) async {
    final store = await pumpApp(tester);
    await openPanel(tester, 'pen');
    await tester.drag(
      find.byKey(const ValueKey('pen-opacity')),
      const Offset(-100, 0),
    );
    await tester.pump();
    await drawLine(tester);
    final colour = (await lastSaved(tester, store))['color'] as String;
    expect(int.parse(colour.substring(1, 3), radix: 16), lessThan(0xFF));
  });

  testWidgets('the eyedropper works for shape colours too', (tester) async {
    final store = await pumpApp(tester);
    await openPanel(tester, 'pen');
    await tester.tap(find.byKey(const ValueKey('pen-colour-7'))); // green
    await tester.pump();
    await drawLine(tester, y: 400);
    await tester.tap(find.byKey(const ValueKey('tool-shapes')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shape-tab-style')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shape-colour-eyedropper')));
    await tester.pump();
    expect(find.byKey(const ValueKey('panel-shapes')), findsNothing);
    expect(find.text('Tap the board to pick a color.'), findsOneWidget);
    await tester.tapAt(const Offset(600, 402)); // the green line
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
    await dragOnBoard(tester, const Offset(300, 150), const Offset(450, 250));
    expect(
      (await lastSaved(tester, store))['color'],
      '#FF${penColours[7].toARGB32().toRadixString(16).substring(2).toUpperCase()}',
    );
  });

  testWidgets(
    'selected shapes: the Style button changes colour and fill, one undo step each',
    (tester) async {
      final store = await pumpApp(tester);
      await tester.tap(find.byKey(const ValueKey('tool-shapes')));
      await tester.pumpAndSettle();
      await tapShape(tester, 'rectangle');
      await dragOnBoard(tester, const Offset(400, 200), const Offset(600, 320));
      await tester.tap(find.byKey(const ValueKey('tool-select')));
      await tester.pump();
      await tester.tapAt(const Offset(500, 260)); // inside the rectangle
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('select-style')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('select-style-panel')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('style-colour-6'))); // blue
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('style-fill')));
      await tester.pump();
      var item = await lastSaved(tester, store);
      expect(item['color'], '#FF1E88E5');
      expect(item['fill'], '#401E88E5');
      await tester.tap(find.byKey(const ValueKey('undo')));
      await tester.pump();
      item = await lastSaved(tester, store);
      expect(item['color'], '#FF1E88E5');
      expect(item['fill'], isNull);
    },
  );

  testWidgets('selected ink: opacity from the Style popup, and the eyedropper', (
    tester,
  ) async {
    final store = await pumpApp(tester);
    await openPanel(tester, 'pen');
    await tester.tap(find.byKey(const ValueKey('pen-colour-7'))); // green
    await tester.pump();
    await drawLine(tester, y: 450);
    await openPanel(tester, 'pen');
    await tester.tap(find.byKey(const ValueKey('pen-colour-5'))); // black
    await tester.pump();
    await drawLine(tester, y: 250);
    await tester.tap(find.byKey(const ValueKey('tool-select')));
    await tester.pump();
    await tester.tapAt(const Offset(600, 250)); // the black line
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('select-style')));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const ValueKey('style-ink-opacity')),
      const Offset(-100, 0),
    );
    await tester.pumpAndSettle();
    var colour = (await lastSaved(tester, store))['color'] as String;
    expect(colour.substring(3), '000000');
    final alpha = int.parse(colour.substring(1, 3), radix: 16);
    expect(alpha, lessThan(0xFF));
    // The eyedropper takes the green from the other line, keeping the opacity.
    await tester.tap(find.byKey(const ValueKey('style-ink-eyedropper')));
    await tester.pump();
    await tester.tapAt(const Offset(600, 452));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
    colour = (await lastSaved(tester, store))['color'] as String;
    expect(
      colour.substring(3),
      penColours[7].toARGB32().toRadixString(16).substring(2).toUpperCase(),
    );
    expect(int.parse(colour.substring(1, 3), radix: 16), alpha);
  });

  testWidgets(
    'sticky notes: pick a colour while typing; the next note uses it',
    (tester) async {
      final store = await pumpApp(tester);
      Future<void> addNote(String text) async {
        await tester.tap(find.byKey(const ValueKey('tool-more')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('more-note')));
        await tester.pump();
        await tester.pump();
        await tester.enterText(find.byKey(const ValueKey('text-editor')), text);
        await tester.pump();
      }

      await addNote('Blue');
      await tester.tap(find.byKey(const ValueKey('note-colour-4'))); // blue
      await tester.pump();
      await tester.tapAt(const Offset(1150, 80));
      await tester.pump();
      expect((await lastSaved(tester, store))['color'], '#FFB3E5FC');
      await addNote('Also blue');
      await tester.tapAt(const Offset(1150, 80));
      await tester.pump();
      expect((await lastSaved(tester, store))['color'], '#FFB3E5FC');
    },
  );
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
