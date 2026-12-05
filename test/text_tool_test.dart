import 'package:boarded/app.dart';
import 'package:boarded/drawing/items.dart';
import 'package:boarded/storage/board_store.dart';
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

Future<List<Map<String, dynamic>>> savedItems(
  WidgetTester tester,
  MemoryBoardStore store,
) async {
  await tester.pump(const Duration(milliseconds: 1200));
  final page = (store.saved!['pages'] as List).first as Map;
  return [
    for (final i in page['items'] as List) Map<String, dynamic>.from(i as Map),
  ];
}

Future<void> chooseText(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('tool-text')));
  await tester.pump();
}

/// Types [text] into the board's text field and taps the board to finish.
Future<void> type(
  WidgetTester tester,
  String text, {
  Offset finishAt = const Offset(1100, 700),
}) async {
  expect(find.byKey(const ValueKey('text-editor')), findsOneWidget);
  await tester.enterText(find.byKey(const ValueKey('text-editor')), text);
  await tester.pump();
  await tester.tapAt(finishAt);
  await tester.pump();
}

void main() {
  testWidgets('tap with the text tool, type, tap away: text on the board', (
    tester,
  ) async {
    final store = await pumpApp(tester);
    await chooseText(tester);
    await tester.tapAt(const Offset(500, 300));
    await tester.pump();
    await type(tester, 'Hello class');
    expect(find.byKey(const ValueKey('text-editor')), findsNothing);
    final items = await savedItems(tester, store);
    expect(items.single['type'], 'text');
    expect(items.single['text'], 'Hello class');
    expect(items.single['at'], [500, 300]);
  });

  testWidgets('Arabic is typed right to left', (tester) async {
    final store = await pumpApp(tester);
    await chooseText(tester);
    await tester.tapAt(const Offset(800, 300));
    await tester.pump();
    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('text-editor')),
    );
    expect(field.textDirection, isNot(TextDirection.rtl));
    await tester.enterText(find.byKey(const ValueKey('text-editor')), 'مرحبا');
    await tester.pump();
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('text-editor')))
          .textDirection,
      TextDirection.rtl,
    );
    await tester.tapAt(const Offset(1100, 700));
    await tester.pump();
    final item = TextItem.fromJson((await savedItems(tester, store)).single);
    expect(item.direction, TextDirection.rtl);
  });

  testWidgets('nothing typed, nothing added', (tester) async {
    final store = await pumpApp(tester);
    await chooseText(tester);
    await tester.tapAt(const Offset(500, 300));
    await tester.pump();
    await tester.tapAt(const Offset(1100, 700));
    await tester.pump(const Duration(milliseconds: 1200));
    expect(store.saves, 0);
  });

  testWidgets('the text panel sets bold, size and colour for new text', (
    tester,
  ) async {
    final store = await pumpApp(tester);
    await chooseText(tester);
    await tester.tap(find.byKey(const ValueKey('tool-text')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('panel-text')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('text-bold')));
    await tester.tap(find.byKey(const ValueKey('text-size-up')));
    await tester.tap(find.byKey(const ValueKey('text-colour-2'))); // red
    await tester.pump();
    await tester.tapAt(const Offset(500, 300)); // closes the panel
    await tester.pump();
    await tester.tapAt(const Offset(500, 300));
    await tester.pump();
    await type(tester, 'Big');
    final style = (await savedItems(tester, store)).single['style'] as Map;
    expect(style['bold'], true);
    expect(style['size'] as num, greaterThan(28));
    expect(style['color'], '#FFE53935');
  });

  testWidgets('tapping existing text edits it instead of adding more', (
    tester,
  ) async {
    final store = await pumpApp(tester);
    await chooseText(tester);
    await tester.tapAt(const Offset(500, 300));
    await tester.pump();
    await type(tester, 'Helo');
    await tester.tapAt(const Offset(510, 312)); // on the word
    await tester.pump();
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('text-editor')))
          .controller!
          .text,
      'Helo',
    );
    await type(tester, 'Hello');
    final items = await savedItems(tester, store);
    expect(items.single['text'], 'Hello');
  });

  testWidgets('selected text has an Edit button', (tester) async {
    await pumpApp(tester);
    await chooseText(tester);
    await tester.tapAt(const Offset(500, 300));
    await tester.pump();
    await type(tester, 'Edit me');
    await tester.tap(find.byKey(const ValueKey('tool-select')));
    await tester.pump();
    await tester.tapAt(const Offset(515, 315));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('select-edit')));
    await tester.pump();
    expect(find.byKey(const ValueKey('text-editor')), findsOneWidget);
  });
}
