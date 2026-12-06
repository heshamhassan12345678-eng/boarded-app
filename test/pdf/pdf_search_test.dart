import 'dart:io';
import 'dart:ui' as ui;

import 'package:boarded/app.dart';
import 'package:boarded/pdf/pdf_library.dart';
import 'package:boarded/pdf/pdf_notes_store.dart';
import 'package:boarded/pdf/search.dart';
import 'package:boarded/storage/board_store.dart';
import 'package:boarded/storage/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_pdf.dart';
import 'pdf_test.dart' show action, settle;

late Directory temp;
late String lesson, worksheet, arabic;

Future<void> pumpPicker(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    BoardedApp(
      store: MemoryBoardStore(),
      settings: MemorySettingsStore(),
      pdfLibrary: MemoryPdfLibrary(onDevice: [lesson, worksheet, arabic]),
      pdfNotes: MemoryPdfNotesStore(),
      // The worksheet is landscape, so its picture is easy to tell apart.
      pdfOpener: (path) async => path == worksheet
          ? FakePdf.sized(const [ui.Size(800, 600)])
          : FakePdf(),
    ),
  );
  await tester.pump();
  await action(tester, 'action-pdf-mode');
  await settle(tester);
}

void main() {
  setUpAll(() {
    temp = Directory.systemTemp.createTempSync('boarded-search-test');
    String make(String name) =>
        (File('${temp.path}/$name')..writeAsStringSync('%PDF-1.4')).path;
    lesson = make('Lesson 4.pdf');
    worksheet = make('Worksheet.pdf');
    arabic = make('أحمد - درس ٣.pdf');
  });
  tearDownAll(() => temp.deleteSync(recursive: true));

  test('names match by any part, ignoring capitals and letter forms', () {
    expect(matchesSearch('Lesson 4.pdf', 'lesson'), isTrue);
    expect(matchesSearch('Lesson 4.pdf', '4 les'), isTrue);
    expect(matchesSearch('Lesson 4.pdf', 'LESSON 4'), isTrue);
    expect(matchesSearch('Lesson 4.pdf', 'lesson 5'), isFalse);
    expect(
      matchesSearch('Worksheet.pdf', 'pdf'),
      isFalse,
      reason: 'not the extension',
    );
    expect(matchesSearch('Slides.pptx', 'pptx'), isFalse);
    expect(matchesSearch('أحمد.pdf', 'احمد'), isTrue);
    expect(matchesSearch('إسلام.pdf', 'اسلام'), isTrue);
    expect(matchesSearch('مدرسة.pdf', 'مدرسه'), isTrue);
    expect(matchesSearch('على.pdf', 'علي'), isTrue);
    expect(
      matchesSearch('مُدَرِّسـة.pdf', 'مدرسه'),
      isTrue,
      reason: 'marks and tatweel',
    );
    expect(
      matchesSearch('درس ٣.pdf', 'درس 3'),
      isTrue,
      reason: 'Arabic digits',
    );
    expect(
      matchesSearch('anything.pdf', '   '),
      isTrue,
      reason: 'empty search',
    );
  });

  testWidgets('search filters the chooser', (tester) async {
    await pumpPicker(tester);
    expect(find.text('Lesson 4.pdf'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('pdf-search')), 'work');
    await settle(tester);
    expect(find.text('Worksheet.pdf'), findsOneWidget);
    expect(find.text('Lesson 4.pdf'), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('pdf-search')), 'درس 3');
    await settle(tester);
    expect(find.text('أحمد - درس ٣.pdf'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('pdf-search')), 'zzz');
    await settle(tester);
    expect(find.text('No files match "zzz"'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('pdf-search-clear')));
    await settle(tester);
    expect(find.text('Lesson 4.pdf'), findsOneWidget);
    expect(find.text('Worksheet.pdf'), findsOneWidget);
  });

  testWidgets('pictures follow their file after filtering', (tester) async {
    await pumpPicker(tester);
    await settle(tester);
    await tester.enterText(find.byKey(const ValueKey('pdf-search')), 'work');
    await settle(tester);
    await settle(tester);
    final picture = tester.widget<RawImage>(
      find.descendant(
        of: find.byKey(const ValueKey('pdf-tile-0')),
        matching: find.byType(RawImage),
      ),
    );
    expect(picture.image!.height, 180, reason: "the worksheet's own picture");
  });

  testWidgets('the chooser has a scroll bar', (tester) async {
    await pumpPicker(tester);
    final bars = tester.widgetList<Scrollbar>(find.byType(Scrollbar));
    expect(
      bars.where((b) => b.thumbVisibility == true && b.interactive == true),
      hasLength(1),
    );
  });
}
