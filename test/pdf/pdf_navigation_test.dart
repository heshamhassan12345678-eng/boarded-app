import 'dart:io';

import 'package:boarded/app.dart';
import 'package:boarded/pdf/page_button.dart';
import 'package:boarded/pdf/pdf_library.dart';
import 'package:boarded/pdf/pdf_notes_store.dart';
import 'package:boarded/pdf/pdf_pane.dart';
import 'package:boarded/storage/board_store.dart';
import 'package:boarded/storage/settings_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_pdf.dart';
import 'pdf_test.dart' show action, settle;

late Directory temp;
late String twelve;

/// The app with one 12-page PDF on the device.
Future<void> pumpApp(
  WidgetTester tester, {
  Size size = const Size(1280, 800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    BoardedApp(
      store: MemoryBoardStore(),
      settings: MemorySettingsStore(),
      pdfLibrary: MemoryPdfLibrary(onDevice: [twelve]),
      pdfNotes: MemoryPdfNotesStore(),
      pdfOpener: (path) async => FakePdf(pages: 12),
    ),
  );
  await tester.pump();
}

Future<void> openPdf(
  WidgetTester tester, {
  String mode = 'action-pdf-mode',
}) async {
  await action(tester, mode);
  await settle(tester);
  await tester.tap(find.byKey(const ValueKey('pdf-tile-0')));
  await settle(tester);
  await tester.pumpAndSettle();
}

PdfPaneState pane(WidgetTester tester) =>
    tester.state<PdfPaneState>(find.byType(PdfPane));

/// Where the top of [page] (from 0) is on screen.
double topOnScreen(WidgetTester tester, int page) {
  final session = pane(tester).widget.session;
  final view = session.viewport;
  return session.layout.pages[page].top * view.scale + view.offset.dy;
}

void main() {
  setUpAll(() {
    temp = Directory.systemTemp.createTempSync('boarded-nav-test');
    twelve = (File(
      '${temp.path}/Twelve pages.pdf',
    )..writeAsStringSync('%PDF-1.4 twelve')).path;
  });
  tearDownAll(() => temp.deleteSync(recursive: true));

  test('page numbers are read in any digits, and only real pages', () {
    expect(parsePageNumber('3', 12), 3);
    expect(parsePageNumber('٣', 12), 3, reason: 'Arabic-Indic');
    expect(parsePageNumber('۷', 12), 7, reason: 'Eastern Arabic-Indic');
    expect(parsePageNumber('١٢', 12), 12);
    expect(parsePageNumber(' 7 ', 12), 7);
    expect(parsePageNumber('', 12), isNull);
    expect(parsePageNumber('0', 12), isNull);
    expect(parsePageNumber('13', 12), isNull);
    expect(parsePageNumber('abc', 12), isNull);
    expect(parsePageNumber('2.5', 12), isNull);
  });

  testWidgets('the button shows the page and moves', (tester) async {
    await pumpApp(tester);
    await openPdf(tester);
    expect(find.text('Page 1 / 12'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('page-next')),
      findsNothing,
      reason: 'no "new page" in PDF mode',
    );
    await tester.tap(find.byKey(const ValueKey('pdf-page-next')));
    await tester.pumpAndSettle();
    expect(find.text('Page 2 / 12'), findsOneWidget);
    expect(topOnScreen(tester, 1), closeTo(32, 1));
    await tester.tap(find.byKey(const ValueKey('pdf-page-prev')));
    await tester.pumpAndSettle();
    expect(find.text('Page 1 / 12'), findsOneWidget);
    expect(topOnScreen(tester, 0), closeTo(32, 1));
  });

  testWidgets('Go to page', (tester) async {
    await pumpApp(tester);
    await openPdf(tester);
    await tester.tap(find.byKey(const ValueKey('pdf-page')));
    await tester.pumpAndSettle();
    expect(find.text('Go to page'), findsOneWidget);
    expect(find.text('of 12'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('pdf-goto-field')), '99');
    await tester.tap(find.byKey(const ValueKey('pdf-goto-go')));
    await tester.pumpAndSettle();
    expect(find.text('Type a page from 1 to 12'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('pdf-goto-field')), '٧');
    await tester.tap(find.byKey(const ValueKey('pdf-goto-go')));
    await tester.pumpAndSettle();
    expect(find.text('Go to page'), findsNothing);
    expect(find.text('Page 7 / 12'), findsOneWidget);
    expect(topOnScreen(tester, 6), closeTo(32, 1));
  });

  testWidgets('keys move pages on the PDF side', (tester) async {
    await pumpApp(tester);
    await openPdf(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
    await tester.pumpAndSettle();
    expect(find.text('Page 2 / 12'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(find.text('Page 3 / 12'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(find.text('Page 2 / 12'), findsOneWidget);
  });

  testWidgets('in split screen the board keeps its own page switcher', (
    tester,
  ) async {
    await pumpApp(tester);
    await openPdf(tester, mode: 'action-split-left');
    final pdf = tester.getRect(find.byKey(const ValueKey('pdf-pane')));
    final board = tester.getRect(find.byKey(const ValueKey('page-next')));
    final button = tester.getRect(find.byKey(const ValueKey('pdf-page')));
    expect(board.right, lessThan(pdf.left), reason: 'board side');
    expect(pdf.contains(button.center), isTrue, reason: 'PDF side');
  });

  testWidgets('on a narrow pane the page button stays clear of zoom and undo', (
    tester,
  ) async {
    await pumpApp(tester, size: const Size(520, 800));
    await openPdf(tester);
    final button = tester.getRect(
      find.byKey(const ValueKey('pdf-page-next')).first,
    );
    final undo = tester.getRect(find.byKey(const ValueKey('undo')));
    expect(button.overlaps(undo), isFalse);
    final page = tester.getRect(find.byKey(const ValueKey('pdf-page')));
    final pills = tester.getRect(find.byKey(const ValueKey('redo')));
    expect(page.overlaps(pills), isFalse);
  });
}
