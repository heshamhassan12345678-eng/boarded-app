import 'dart:io';

import 'package:boarded/app.dart';
import 'package:boarded/pdf/pdf_library.dart';
import 'package:boarded/pdf/pdf_notes_store.dart';
import 'package:boarded/storage/board_store.dart';
import 'package:boarded/storage/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../pdf/fake_pdf.dart';

late Directory temp;

Future<MemoryBoardStore> pumpApp(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final store = MemoryBoardStore();
  final pdf = File('${temp.path}/Lesson.pdf')
    ..writeAsStringSync('%PDF-1.4 lesson');
  await tester.pumpWidget(
    BoardedApp(
      store: store,
      settings: MemorySettingsStore(),
      pdfLibrary: MemoryPdfLibrary(onDevice: [pdf.path]),
      pdfNotes: MemoryPdfNotesStore(),
      pdfOpener: (path) async => FakePdf(),
    ),
  );
  await tester.pump();
  return store;
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
}

Future<void> action(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(const ValueKey('actions-handle')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

Future<void> openBackgroundPanel(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('tool-more')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('more-background')));
  await tester.pumpAndSettle();
  expect(find.byKey(const ValueKey('panel-background')), findsOneWidget);
}

/// The saved background of page [page], after autosave.
Future<Map<String, dynamic>> savedBackground(
  WidgetTester tester,
  MemoryBoardStore store, {
  int page = 0,
}) async {
  await tester.pump(const Duration(milliseconds: 1200));
  final pages = store.saved!['pages'] as List;
  return Map<String, dynamic>.from((pages[page] as Map)['background'] as Map);
}

Finder inPanel(Finder f) => find.descendant(
  of: find.byKey(const ValueKey('panel-background')),
  matching: f,
);

void main() {
  setUpAll(() => temp = Directory.systemTemp.createTempSync('boarded-bg'));
  tearDownAll(() => temp.deleteSync(recursive: true));

  testWidgets('the 3-dot menu opens "Page background"; it replaces the menu', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('tool-more')));
    await tester.pumpAndSettle();
    expect(find.text('Page background'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('more-background')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('panel-background')), findsOneWidget);
    expect(find.byKey(const ValueKey('panel-more')), findsNothing);
  });

  testWidgets('a page colour, without opacity (the panel says why)', (
    tester,
  ) async {
    final store = await pumpApp(tester);
    await openBackgroundPanel(tester);
    await tester.tap(find.byKey(const ValueKey('bg-colour-5')));
    await tester.pump();
    expect((await savedBackground(tester, store))['color'], '#FF2E4A3B');
    expect(find.byKey(const ValueKey('bg-colour-opacity')), findsNothing);
    expect(inPanel(find.textContaining('no opacity')), findsOneWidget);
  });

  testWidgets('a paper style and its size; plain has neither size nor lines', (
    tester,
  ) async {
    final store = await pumpApp(tester);
    await openBackgroundPanel(tester);
    expect(find.byKey(const ValueKey('bg-size')), findsNothing);
    expect(find.byKey(const ValueKey('bg-line-auto')), findsNothing);
    for (final name in [
      'plain',
      'lines',
      'squares',
      'dots',
      'graph',
      'handwriting',
      'isometric',
    ]) {
      expect(find.byKey(ValueKey('bg-style-$name')), findsOneWidget);
    }
    await tester.tap(find.byKey(const ValueKey('bg-style-squares')));
    await tester.pump();
    expect(inPanel(find.textContaining('Squares')), findsOneWidget);
    expect(find.byKey(const ValueKey('bg-size')), findsOneWidget);
    await tester.drag(
      find.byKey(const ValueKey('bg-size')),
      const Offset(60, 0),
    );
    await tester.pump();
    final saved = await savedBackground(tester, store);
    expect(saved['style'], 'squares');
    expect(saved['size'] as num, greaterThan(40));
  });

  testWidgets(
    'line colour: a colour keeps the opacity; auto follows the page',
    (tester) async {
      final store = await pumpApp(tester);
      await openBackgroundPanel(tester);
      await tester.tap(find.byKey(const ValueKey('bg-style-lines')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('bg-line-2')));
      await tester.pump();
      final red = (await savedBackground(tester, store))['lineColor'] as String;
      expect(red, startsWith('#FF'), reason: 'auto lines on white are opaque');
      await tester.drag(
        find.byKey(const ValueKey('bg-line-opacity')),
        const Offset(-60, 0),
      );
      await tester.pump();
      final faded =
          (await savedBackground(tester, store))['lineColor'] as String;
      expect(faded.substring(3), red.substring(3), reason: 'same colour');
      expect(faded.substring(0, 3), isNot('#FF'), reason: 'less opaque');
      await tester.tap(find.byKey(const ValueKey('bg-line-auto')));
      await tester.pump();
      expect(
        (await savedBackground(tester, store)).containsKey('lineColor'),
        isFalse,
      );
    },
  );

  testWidgets('"Use on every page" gives every page this background', (
    tester,
  ) async {
    final store = await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('page-next')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('page-next')));
    await tester.pump();
    await openBackgroundPanel(tester);
    await tester.tap(find.byKey(const ValueKey('bg-style-dots')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('bg-every-page')));
    await tester.pump();
    expect(find.text('Background used on all 3 pages.'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      expect(
        (await savedBackground(tester, store, page: i))['style'],
        'dots',
        reason: 'page $i',
      );
    }
  });

  testWidgets('the eyedropper takes the page colour from the board', (
    tester,
  ) async {
    final store = await pumpApp(tester);
    // A thick red line to pick from.
    await tester.tap(find.byKey(const ValueKey('tool-pen'))); // chosen: opens
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('panel-pen')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('pen-colour-10'))); // red
    await tester.pump();
    final g = await tester.startGesture(const Offset(500, 300));
    await g.moveTo(const Offset(600, 300));
    await g.moveTo(const Offset(700, 300));
    await g.up();
    await tester.pump();
    await openBackgroundPanel(tester);
    await tester.tap(find.byKey(const ValueKey('bg-colour-eyedropper')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('panel-background')), findsNothing);
    await tester.tapAt(const Offset(600, 301));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
    expect((await savedBackground(tester, store))['color'], '#FFFE0000');
  });

  testWidgets('touching the board closes the panel', (tester) async {
    await pumpApp(tester);
    await openBackgroundPanel(tester);
    await tester.tapAt(const Offset(900, 500));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('panel-background')), findsNothing);
  });

  testWidgets('split screen: it changes the board side', (tester) async {
    final store = await pumpApp(tester);
    await action(tester, 'action-split-left');
    await settle(tester);
    await openBackgroundPanel(tester);
    await tester.tap(find.byKey(const ValueKey('bg-colour-6')));
    await tester.pump();
    expect((await savedBackground(tester, store))['color'], '#FF1B2B48');
  });

  testWidgets('PDF only: no page background in the 3-dot menu', (tester) async {
    await pumpApp(tester);
    await action(tester, 'action-pdf-mode');
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('pdf-tile-0')));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('tool-more')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('panel-more')), findsOneWidget);
    expect(find.byKey(const ValueKey('more-background')), findsNothing);
  });
}
