import 'dart:io';

import 'package:boarded/app.dart';
import 'package:boarded/drawing/drawing_surface.dart';
import 'package:boarded/drawing/items.dart';
import 'package:boarded/geometry/geometry_tool.dart';
import 'package:boarded/geometry/geometry_tools.dart';
import 'package:boarded/pdf/pdf_library.dart';
import 'package:boarded/pdf/pdf_notes_store.dart';
import 'package:boarded/storage/board_store.dart';
import 'package:boarded/storage/settings_store.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../pdf/fake_pdf.dart';

late Directory temp;
late String lesson, worksheet;

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
}

Future<void> pumpApp(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    BoardedApp(
      store: MemoryBoardStore(),
      settings: MemorySettingsStore(),
      pdfLibrary: MemoryPdfLibrary(onDevice: [lesson, worksheet]),
      pdfNotes: MemoryPdfNotesStore(),
      pdfOpener: (path) async => FakePdf(),
    ),
  );
  await tester.pump();
}

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await settle(tester);
}

Future<void> action(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(const ValueKey('actions-handle')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle(); // the menu closes
  await settle(tester);
}

Finder get pdfSurface => find.descendant(
  of: find.byKey(const ValueKey('pdf-pane')),
  matching: find.byType(DrawingSurface),
);

Finder get boardSurface => find.byWidgetPredicate(
  (w) =>
      w is DrawingSurface &&
      pdfSurface.evaluate().every((e) => !identical(e.widget, w)),
);

DrawingSurface surfaceOf(WidgetTester tester, Finder f) =>
    tester.widget<DrawingSurface>(f);

Future<void> addTool(WidgetTester tester, GeometryKind kind) async {
  await tapKey(tester, 'tool-ruler');
  await tapKey(tester, 'geometry-${kind.name}');
  await tapKey(tester, 'tool-ruler'); // close the panel
}

Future<void> stylusLine(WidgetTester tester, Offset a, Offset b) async {
  final g = await tester.startGesture(a, kind: PointerDeviceKind.stylus);
  await g.moveTo(Offset.lerp(a, b, 0.5)!);
  await g.moveTo(b);
  await g.up();
  await tester.pump();
}

void main() {
  setUpAll(() {
    temp = Directory.systemTemp.createTempSync('boarded-geometry-pdf');
    lesson = (File(
      '${temp.path}/Lesson.pdf',
    )..writeAsStringSync('%PDF-1.4 lesson')).path;
    worksheet = (File(
      '${temp.path}/Worksheet.pdf',
    )..writeAsStringSync('%PDF-1.4 worksheet')).path;
  });
  tearDownAll(() => temp.deleteSync(recursive: true));

  test('on a PDF a centimetre is a centimetre of the printed page', () {
    expect(
      pdfUnitsPerCm(const [Size(595.28, 841.89)], 1000),
      closeTo(47.62, 0.01),
    );
    expect(pdfUnitsPerCm(const [Size(600, 800)], 1000), closeTo(47.24, 0.01));
    expect(pdfUnitsPerCm(const [], 1000), GeometryTools.boardUnitsPerCm);
  });

  testWidgets('PDF mode: the ruler lies on the PDF and draws into its notes', (
    tester,
  ) async {
    await pumpApp(tester);
    await action(tester, 'action-pdf-mode');
    await tapKey(tester, 'pdf-tile-0');
    await addTool(tester, GeometryKind.ruler);
    final pdf = surfaceOf(tester, pdfSurface);
    final g = pdf.geometry!;
    expect(g.unitsPerCm, closeTo(47.24, 0.01));
    final ruler = g.of(GeometryKind.ruler)!;
    // The ruler is a tool of its own: the pen again, to draw along it.
    await tapKey(tester, 'tool-pen');
    // Along its top edge, 10 px outside, from 4 cm left of its middle.
    final origin = tester.getTopLeft(pdfSurface);
    Offset screen(Offset local) =>
        origin + pdf.viewport.toScreen(toPage(ruler, local, g.unitsPerCm));
    await stylusLine(
      tester,
      screen(const Offset(-4, -1.6)) + const Offset(0, -10),
      screen(const Offset(2, -1.6)) + const Offset(0, -10),
    );
    final s = pdf.content.items.single as Stroke;
    expect(s.points, hasLength(2));
    expect(
      (s.points.last - s.points.first).distance,
      closeTo(6 * g.unitsPerCm, 1e-6),
    );
  });

  testWidgets('split screen: each side has its own tools', (tester) async {
    await pumpApp(tester);
    await action(tester, 'action-split-left');
    await tapKey(tester, 'pdf-tile-0');
    // Touch the PDF side, then lay a ruler: it goes there.
    final pdfRect = tester.getRect(pdfSurface);
    await tester.tapAt(pdfRect.center + const Offset(0, 250));
    await settle(tester);
    await addTool(tester, GeometryKind.ruler);
    expect(surfaceOf(tester, pdfSurface).geometry!.tools, hasLength(1));
    expect(surfaceOf(tester, boardSurface).geometry!.tools, isEmpty);
    // Touch the board side: the protractor goes there.
    final boardRect = tester.getRect(boardSurface);
    await tester.tapAt(boardRect.center + const Offset(0, 250));
    await settle(tester);
    await addTool(tester, GeometryKind.protractor);
    final board = surfaceOf(tester, boardSurface).geometry!;
    expect(board.tools.single.kind, GeometryKind.protractor);
    expect(board.unitsPerCm, GeometryTools.boardUnitsPerCm);
    expect(
      surfaceOf(tester, pdfSurface).geometry!.tools.single.kind,
      GeometryKind.ruler,
    );
  });

  testWidgets('each PDF keeps its own tools while the app runs', (
    tester,
  ) async {
    await pumpApp(tester);
    await action(tester, 'action-pdf-mode');
    await tapKey(tester, 'pdf-tile-0');
    await addTool(tester, GeometryKind.setSquare45);
    final first = surfaceOf(tester, pdfSurface).geometry!;
    await action(tester, 'action-pdf-other');
    await tapKey(tester, 'pdf-tile-1');
    expect(surfaceOf(tester, pdfSurface).geometry!.tools, isEmpty);
    await action(tester, 'action-pdf-other');
    // Recent PDFs come first now: find the lesson by its name.
    await tester.tap(find.text('Lesson.pdf').first);
    await settle(tester);
    expect(surfaceOf(tester, pdfSurface).geometry, same(first));
    expect(first.of(GeometryKind.setSquare45), isNotNull);
  });
}
