import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:boarded/pdf/pdf_pane.dart';
import 'package:boarded/app.dart';
import 'package:boarded/board/board_document.dart';
import 'package:boarded/drawing/items.dart';
import 'package:boarded/pdf/pdf_layout.dart';
import 'package:boarded/pdf/pdf_library.dart';
import 'package:boarded/pdf/pdf_notes_store.dart';
import 'package:boarded/pdf/pdf_pages.dart';
import 'package:boarded/pdf/pdf_session.dart';
import 'package:boarded/storage/board_store.dart';
import 'package:boarded/storage/settings_store.dart';
import 'package:boarded/widgets/controls.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_pdf.dart';

late Directory temp;
late String lesson, worksheet;

String writePdf(String name, String contents) {
  final f = File('${temp.path}/$name')..writeAsStringSync(contents);
  return f.path;
}

Stroke line(double y) => Stroke(
  kind: StrokeKind.pen,
  color: const Color(0xFF000000),
  width: 3,
  points: [Offset(100, y), Offset(400, y)],
);

class Rig {
  final store = MemoryBoardStore();
  final notes = MemoryPdfNotesStore();
  late final library = MemoryPdfLibrary(onDevice: [lesson, worksheet]);
  final opened = <FakePdf>[];
}

/// Lets real file work (fingerprints) finish between frames.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
}

Future<Rig> pumpApp(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final rig = Rig();
  await tester.pumpWidget(
    BoardedApp(
      store: rig.store,
      settings: MemorySettingsStore(),
      pdfLibrary: rig.library,
      pdfNotes: rig.notes,
      pdfOpener: (path) async {
        final pdf = FakePdf();
        rig.opened.add(pdf);
        return pdf;
      },
    ),
  );
  await tester.pump();
  return rig;
}

Future<void> action(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(const ValueKey('actions-handle')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

Future<void> drawAt(WidgetTester tester, double x, double y) async {
  final g = await tester.startGesture(Offset(x, y));
  await g.moveTo(Offset(x + 60, y));
  await g.moveTo(Offset(x + 120, y + 5));
  await g.up();
  await tester.pump();
}

void main() {
  setUpAll(() {
    temp = Directory.systemTemp.createTempSync('boarded-pdf-test');
    lesson = writePdf('Lesson 4.pdf', '%PDF-1.4 lesson');
    worksheet = writePdf('Worksheet.pdf', '%PDF-1.4 worksheet');
  });
  tearDownAll(() => temp.deleteSync(recursive: true));

  group('layout and pages', () {
    test('pages are stacked one under the other, all the same width', () {
      final layout = PdfLayout(const [Size(600, 800), Size(800, 600)]);
      expect(
        layout.pages[0],
        const Rect.fromLTWH(0, 0, 1000, 1000 * 800 / 600),
      );
      expect(layout.pages[1].top, layout.pages[0].bottom + layout.gap);
      expect(layout.pages[1].height, closeTo(750, 1e-9));
      expect(layout.visible(Rect.fromLTWH(0, 1400, 1000, 50)).toList(), [1]);
      expect(layout.pageAt(10), 0);
      expect(layout.pageAt(1500), 1);
    });

    test('a page is drawn as sharp as needed, once', () async {
      final pdf = FakePdf(pages: 4);
      final pages = PdfPageImages(pdf);
      expect(pages.imageFor(0, 500), isNull);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(pdf.renders, [(0, 960)]);
      expect(pages.imageFor(0, 300)!.width, 960, reason: 'sharp enough');
      expect(pdf.renders, hasLength(1));
      pages.imageFor(0, 2000);
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(pdf.renders, [(0, 960), (0, 2400)]);
      pages.dispose();
    });
  });

  group('notes on a PDF', () {
    test('are saved per PDF and come back, wherever the file is', () async {
      final notes = MemoryPdfNotesStore();
      final first = await PdfSession.open(
        lesson,
        opener: (_) async => FakePdf(),
        notes: notes,
      );
      expect(first.restoredView, isFalse);
      first.content.add(line(100));
      await first.close();
      expect(notes.saved, hasLength(1));

      final copy = writePdf('copy of lesson.pdf', '%PDF-1.4 lesson');
      final again = await PdfSession.open(
        copy,
        opener: (_) async => FakePdf(),
        notes: notes,
      );
      expect(again.content.items.single, isA<Stroke>());
      expect(again.restoredView, isTrue);
      await again.close();
    });

    test('notes are saved as before, encoding only what is new', () async {
      final notes = MemoryPdfNotesStore();
      final s = await PdfSession.open(
        lesson,
        opener: (_) async => FakePdf(),
        notes: notes,
      );
      for (var i = 0; i < 50; i++) {
        s.content.add(line(100.0 + i));
      }
      expect(s.encode(), jsonEncode(s.toJson()));
      final before = BoardDocument.debugItemsEncoded;
      s.content.add(line(500));
      await s.flush();
      expect(BoardDocument.debugItemsEncoded, before + 1);
      expect(notes.saved.values.single, jsonDecode(jsonEncode(s.toJson())));
      await s.close();
    });

    test('a PDF never written on gets no notes file', () async {
      final notes = MemoryPdfNotesStore();
      final s = await PdfSession.open(
        worksheet,
        opener: (_) async => FakePdf(),
        notes: notes,
      );
      await s.close();
      expect(notes.saved, isEmpty);
    });

    test('the device scan finds PDFs, newest first, not in hidden folders', () {
      final root = Directory('${temp.path}/scan')..createSync();
      Directory('${root.path}/Class 7/Maths').createSync(recursive: true);
      Directory('${root.path}/.cache').createSync();
      File('${root.path}/Class 7/Maths/old.pdf')
        ..writeAsStringSync('x')
        ..setLastModifiedSync(DateTime(2024));
      File('${root.path}/Class 7/new.PDF').writeAsStringSync('x');
      File('${root.path}/.cache/hidden.pdf').writeAsStringSync('x');
      File('${root.path}/notes.txt').writeAsStringSync('x');
      final found = findPdfs([root.path]).map((p) => p.split('/').last);
      expect(found, ['new.PDF', 'old.pdf']);
    });
  });

  group('PDF mode', () {
    testWidgets('the picker shows the PDFs; one opens with the same tools', (
      tester,
    ) async {
      final rig = await pumpApp(tester);
      await action(tester, 'action-pdf-mode');
      await settle(tester);
      expect(find.byKey(const ValueKey('pdf-picker')), findsOneWidget);
      expect(find.text('Lesson 4.pdf'), findsOneWidget);
      expect(find.text('Worksheet.pdf'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('pdf-tile-0')));
      await settle(tester);
      expect(find.byKey(const ValueKey('pdf-pane')), findsOneWidget);
      expect(rig.library.recentPaths, [lesson]);

      await drawAt(tester, 400, 300); // the pen, on the PDF
      await tester.pump(const Duration(milliseconds: 1200));
      await settle(tester);
      final saved = rig.notes.saved.values.single;
      expect((saved['items'] as List).single['type'], 'stroke');
      expect(rig.store.saves, 0, reason: 'the board is untouched');

      await action(tester, 'action-board');
      await settle(tester);
      expect(find.byKey(const ValueKey('pdf-pane')), findsNothing);
      // The open PDF and the picker's thumbnails are all let go.
      expect(rig.opened.every((pdf) => pdf.disposed), isTrue);
    });

    testWidgets(
      'full PDF mode: no tools over the chooser; they come with a PDF',
      (tester) async {
        await pumpApp(tester);
        await action(tester, 'action-pdf-mode');
        await settle(tester);
        expect(find.byKey(const ValueKey('pdf-picker')), findsOneWidget);
        expect(find.byKey(const ValueKey('tool-pen')), findsNothing);
        expect(find.byType(ZoomPill), findsNothing);
        expect(find.byType(UndoRedoPill), findsNothing);
        // The chooser takes the room the toolbar had.
        expect(
          tester.getTopLeft(find.text('Choose a PDF or PowerPoint')).dx,
          lessThan(40),
        );

        await tester.tap(find.byKey(const ValueKey('pdf-tile-0')));
        await settle(tester);
        expect(find.byKey(const ValueKey('tool-pen')), findsOneWidget);
        expect(find.byType(ZoomPill), findsOneWidget);
        expect(find.byType(UndoRedoPill), findsOneWidget);

        await action(tester, 'action-pdf-other');
        await settle(tester);
        expect(find.byKey(const ValueKey('pdf-picker')), findsOneWidget);
        expect(find.byKey(const ValueKey('tool-pen')), findsNothing);
      },
    );

    testWidgets('full PDF mode: keys do not change the hidden board while '
        'the chooser shows', (tester) async {
      final rig = await pumpApp(tester);
      await drawAt(tester, 200, 300);
      await drawAt(tester, 200, 400);
      await tester.pump(const Duration(milliseconds: 1200));
      int boardItems() =>
          (((rig.store.saved!['pages'] as List).first as Map)['items'] as List)
              .length;
      expect(boardItems(), 2);

      Future<void> press(LogicalKeyboardKey key, {bool shift = false}) async {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(key);
        if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pump();
      }

      await action(tester, 'action-pdf-mode');
      await settle(tester);
      expect(find.byKey(const ValueKey('pdf-picker')), findsOneWidget);
      await press(LogicalKeyboardKey.keyZ);
      await press(LogicalKeyboardKey.keyZ);
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pump(const Duration(milliseconds: 1200));
      await settle(tester);

      await action(tester, 'action-board');
      await settle(tester);
      await tester.pump(const Duration(milliseconds: 1200));
      expect(boardItems(), 2, reason: 'nothing undone behind the chooser');
      // On the board the keys work as before.
      await press(LogicalKeyboardKey.keyZ);
      await tester.pump(const Duration(milliseconds: 1200));
      expect(boardItems(), 1);
      await press(LogicalKeyboardKey.keyZ, shift: true);
      await tester.pump(const Duration(milliseconds: 1200));
      expect(boardItems(), 2);
    });

    testWidgets('split screen: the toolbar stays beside the chooser', (
      tester,
    ) async {
      await pumpApp(tester);
      await action(tester, 'action-split-right'); // the chooser on the left
      await settle(tester);
      expect(find.byKey(const ValueKey('pdf-picker')), findsOneWidget);
      expect(find.byKey(const ValueKey('tool-pen')), findsOneWidget);
      expect(find.byType(ZoomPill), findsOneWidget);
      // Under the toolbar: the chooser keeps clear of it.
      expect(
        tester.getTopLeft(find.text('Choose a PDF or PowerPoint')).dx,
        greaterThanOrEqualTo(84),
      );
    });

    testWidgets('"Open a PDF..." opens a file from the system dialog', (
      tester,
    ) async {
      final rig = await pumpApp(tester);
      rig.library.picked = worksheet;
      await action(tester, 'action-pdf-mode');
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('pdf-open-file')));
      await settle(tester);
      expect(find.byKey(const ValueKey('pdf-pane')), findsOneWidget);
      expect(rig.library.recentPaths, [worksheet]);
    });

    testWidgets(
      'split screen: board on one side, PDF on the other, a divider between',
      (tester) async {
        final rig = await pumpApp(tester);
        await action(tester, 'action-split-left');
        await settle(tester);
        final picker = tester.getRect(find.byKey(const ValueKey('pdf-picker')));
        expect(picker.left, greaterThan(600));
        await tester.tap(find.byKey(const ValueKey('pdf-tile-1')));
        await settle(tester);
        final pane = find.byKey(const ValueKey('pdf-pane'));
        expect(tester.getRect(pane).left, greaterThan(600));

        await drawAt(tester, 200, 300); // board side
        await drawAt(tester, 900, 300); // PDF side
        await tester.pump(const Duration(milliseconds: 1200));
        await settle(tester);
        final board = (rig.store.saved!['pages'] as List).first as Map;
        expect(board['items'] as List, hasLength(1));
        expect((rig.notes.saved.values.single['items'] as List), hasLength(1));

        // Undo goes to the side touched last: the PDF.
        await tester.tap(find.byKey(const ValueKey('undo')));
        await tester.pump(const Duration(milliseconds: 1200));
        await settle(tester);
        expect(rig.notes.saved.values.single['items'] as List, isEmpty);
        expect(
          ((rig.store.saved!['pages'] as List).first as Map)['items'] as List,
          hasLength(1),
        );

        final before = tester.getRect(pane).left;
        await tester.drag(
          find.byKey(const ValueKey('split-divider')),
          const Offset(-120, 0),
        );
        await tester.pump();
        expect(tester.getRect(pane).left, closeTo(before - 120, 2));
        await tester.pump();
        // The PDF stays centred in its part, and fits it at most.
        final view = tester
            .widget<PdfPane>(find.byType(PdfPane))
            .session
            .viewport;
        final width = tester.getRect(pane).width;
        expect(view.scale, lessThanOrEqualTo(width / 1000 + 1e-9));
        expect(view.offset.dx, closeTo((width - 1000 * view.scale) / 2, 0.5));

        // The hand moves the PDF only up and down.
        await tester.tap(find.byKey(const ValueKey('tool-hand')));
        await tester.pump();
        final was = view.offset;
        await tester.dragFrom(
          tester.getRect(pane).center,
          const Offset(80, 50),
        );
        await tester.pump();
        expect(view.offset.dx, closeTo(was.dx, 0.5));
        expect(view.offset.dy, closeTo(was.dy + 50, 1));

        await action(tester, 'action-split-swap');
        expect(tester.getRect(pane).left, lessThan(100));
      },
    );
  });

  test('page images are real images', () async {
    final image = await FakePdf().renderPage(0, 120);
    expect((image.width, image.height), (120, 160));
    expect(image, isA<ui.Image>());
  });
}
