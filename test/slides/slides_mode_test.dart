import 'dart:io';
import 'dart:ui' as ui;

import 'package:boarded/app.dart';
import 'package:boarded/document/document_source.dart';
import 'package:boarded/geometry/geometry_tools.dart';
import 'package:boarded/pdf/pdf_library.dart';
import 'package:boarded/pdf/pdf_notes_store.dart';
import 'package:boarded/slides/slide_deck.dart';
import 'package:boarded/slides/slide_pane.dart';
import 'package:boarded/storage/board_store.dart';
import 'package:boarded/storage/settings_store.dart';
import 'package:boarded/tools/tool.dart';
import 'package:boarded/tools/toolbar.dart';
import 'package:boarded/widgets/controls.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../pdf/fake_pdf.dart';

late Directory temp;
late String worksheet, lesson, old;

class Rig {
  Rig(this.settings);

  final MemorySettingsStore settings;
  final store = MemoryBoardStore();
  final notes = MemoryPdfNotesStore();
  late final library = MemoryPdfLibrary(onDevice: [worksheet, lesson, old]);
}

/// Lets real file work (fingerprints, reading slides) finish between frames.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump();
  }
}

/// Waits (at most 10 s of real time) until the slides are open: reading them
/// is real work in the background, slower on a busy machine.
Future<void> untilSlides(WidgetTester tester) async {
  final clock = Stopwatch()..start();
  while (find.byType(SlidePane).evaluate().isEmpty) {
    if (clock.elapsed > const Duration(seconds: 10)) {
      fail('the slides did not open within 10 s');
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump();
  }
  await settle(tester);
}

Future<Rig> pumpApp(WidgetTester tester, {bool seenNotice = true}) async {
  tester.view.physicalSize = const ui.Size(1280, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final rig = Rig(
    MemorySettingsStore({if (seenNotice) 'slidesNoticeSeen': true}),
  );
  await tester.pumpWidget(
    BoardedApp(
      store: rig.store,
      settings: rig.settings,
      pdfLibrary: rig.library,
      pdfNotes: rig.notes,
      // PowerPoints are read for real; PDFs are fakes.
      pdfOpener: (path) async => switch (documentKindOf(path)) {
        DocumentKind.slides => SlideDeck.open(path),
        DocumentKind.oldPowerPoint => throw const OldPowerPointException(),
        _ => FakePdf(),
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

Future<void> key(WidgetTester tester, LogicalKeyboardKey k) async {
  await tester.sendKeyEvent(k);
  await tester.pump();
}

SlidePaneState pane(WidgetTester tester) =>
    tester.state<SlidePaneState>(find.byType(SlidePane));

int slide(WidgetTester tester) => pane(tester).widget.session.current;

/// The tile whose name is [name].
Finder tile(String name) => find.ancestor(
  of: find.text(name),
  matching: find.byWidgetPredicate(
    (w) =>
        w.key is ValueKey &&
        '${(w.key! as ValueKey).value}'.startsWith('pdf-tile-'),
  ),
);

void main() {
  setUpAll(() {
    temp = Directory.systemTemp.createTempSync('boarded-slides-test');
    worksheet = (File(
      '${temp.path}/Worksheet.pdf',
    )..writeAsStringSync('%PDF-1.4 worksheet')).path;
    lesson = File('test/slides/data/text.pptx')
        .copySync('${temp.path}/lesson.pptx')
        .path;
    old = (File(
      '${temp.path}/Old talk.ppt',
    )..writeAsBytesSync([0xD0, 0xCF])).path;
  });
  tearDownAll(() => temp.deleteSync(recursive: true));

  testWidgets('the chooser lists PDFs and PowerPoints, with badges', (
    tester,
  ) async {
    await pumpApp(tester);
    await action(tester, 'action-pdf-mode');
    await settle(tester);
    expect(find.text('Choose a PDF or PowerPoint'), findsOneWidget);
    expect(
      find.descendant(of: tile('Worksheet.pdf'), matching: find.text('PDF')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: tile('lesson.pptx'), matching: find.text('PPT')),
      findsOneWidget,
    );
    await tester.enterText(find.byKey(const ValueKey('pdf-search')), 'less');
    await tester.pumpAndSettle();
    expect(find.text('lesson.pptx'), findsOneWidget);
    expect(find.text('Worksheet.pdf'), findsNothing);
  });

  testWidgets('hiding the buttons: a clean slide with the pen, taps go on', (
    tester,
  ) async {
    await pumpApp(tester);
    await action(tester, 'action-pdf-mode');
    await settle(tester);
    await tester.tap(find.text('lesson.pptx'));
    await untilSlides(tester);
    final tools = pane(tester).widget.tools..choose(Tool.select);
    final systemModes = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method.startsWith('SystemChrome.setEnabledSystemUI')) {
          systemModes.add('${call.arguments}');
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    await tester.tap(find.byKey(const ValueKey('slides-hide-buttons')));
    await tester.pumpAndSettle();
    expect(find.byType(Toolbar), findsNothing);
    expect(find.byType(UndoRedoPill), findsNothing);
    expect(find.byKey(const ValueKey('actions-handle')), findsNothing);
    expect(find.byKey(const ValueKey('pdf-page-next')), findsNothing);
    expect(find.byKey(const ValueKey('slides-show-buttons')), findsOneWidget);
    expect(tools.tool, Tool.pen, reason: 'ready to write');
    // Tests run as Android: the system's own bars go too.
    expect(systemModes, ['SystemUiMode.immersiveSticky']);

    // A tap anywhere goes to the next slide; a line is written.
    await tester.tapAt(const ui.Offset(640, 400));
    await tester.pump();
    expect(slide(tester), 1);
    final g = await tester.startGesture(const ui.Offset(500, 400));
    await g.moveTo(const ui.Offset(600, 420));
    await g.moveTo(const ui.Offset(700, 400));
    await g.up();
    await tester.pump();
    expect(slide(tester), 1);
    expect(pane(tester).widget.session.content.items, hasLength(1));

    // Esc brings the buttons back, as it ends a show in PowerPoint.
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(Toolbar), findsOneWidget);
    expect(find.byKey(const ValueKey('actions-handle')), findsOneWidget);
    expect(find.byKey(const ValueKey('slides-hide-buttons')), findsOneWidget);
    expect(systemModes, hasLength(2));
    expect(systemModes.last, contains('top'), reason: 'the bars come back');
    // With the buttons, a tap with the pen is a dot again.
    await tester.tapAt(const ui.Offset(640, 400));
    await tester.pump();
    expect(slide(tester), 1);

    // Hidden again, then the faint button shows them.
    await tester.tap(find.byKey(const ValueKey('slides-hide-buttons')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('slides-show-buttons')));
    await tester.pumpAndSettle();
    expect(find.byType(Toolbar), findsOneWidget);
    await tester.pump(const Duration(seconds: 2)); // notes saved
  });

  testWidgets('split screen keeps its buttons: no hide button', (tester) async {
    await pumpApp(tester);
    await action(tester, 'action-split-left');
    await settle(tester);
    await tester.tap(find.text('lesson.pptx'));
    await untilSlides(tester);
    expect(find.byKey(const ValueKey('pdf-page-next')), findsOneWidget);
    expect(find.byKey(const ValueKey('slides-hide-buttons')), findsNothing);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('a PowerPoint opens on slide 1; keys and clickers turn it', (
    tester,
  ) async {
    await pumpApp(tester);
    await action(tester, 'action-pdf-mode');
    await settle(tester);
    await tester.tap(find.text('lesson.pptx'));
    await untilSlides(tester);
    expect(find.byType(SlidePane), findsOneWidget);
    expect(slide(tester), 0);
    expect(find.byKey(const ValueKey('pdf-page-next')), findsOneWidget);
    expect(find.byType(ZoomPill), findsNothing, reason: 'slides do not zoom');
    for (final (k, want) in [
      (LogicalKeyboardKey.pageDown, 1),
      (LogicalKeyboardKey.arrowRight, 2),
      (LogicalKeyboardKey.arrowRight, 2), // the last slide
      (LogicalKeyboardKey.arrowLeft, 1),
      (LogicalKeyboardKey.pageUp, 0),
      (LogicalKeyboardKey.space, 1),
      (LogicalKeyboardKey.arrowUp, 0),
      (LogicalKeyboardKey.arrowDown, 1),
    ]) {
      await key(tester, k);
      expect(slide(tester), want, reason: '$k');
    }
    await tester.pump(const Duration(seconds: 2)); // notes saved
  });

  testWidgets('an old .ppt says what to do and stays in the chooser', (
    tester,
  ) async {
    await pumpApp(tester);
    await action(tester, 'action-pdf-mode');
    await settle(tester);
    await tester.tap(find.text('Old talk.ppt'));
    await settle(tester);
    expect(
      find.text(
        'This is an old PowerPoint file (.ppt). Open it in PowerPoint and save '
        'it as .pptx.',
      ),
      findsOneWidget,
    );
    expect(find.byType(SlidePane), findsNothing);
    expect(find.text('Choose a PDF or PowerPoint'), findsOneWidget);
  });

  testWidgets('split screen with slides: the board still draws; undo goes to '
      'the side touched last; a ruler measures the printed slide', (
    tester,
  ) async {
    final rig = await pumpApp(tester);
    await action(tester, 'action-split-left');
    await settle(tester);
    await tester.tap(find.text('lesson.pptx'));
    await untilSlides(tester);
    final slides = find.byType(SlidePane);
    expect(tester.getRect(slides).left, greaterThan(600));

    Future<void> drawAt(double x, double y) async {
      final g = await tester.startGesture(ui.Offset(x, y));
      await g.moveTo(ui.Offset(x + 60, y));
      await g.moveTo(ui.Offset(x + 120, y + 5));
      await g.up();
      await tester.pump();
    }

    await drawAt(200, 300); // board
    await drawAt(900, 300); // slide
    final session = pane(tester).widget.session;
    expect(session.content.items, hasLength(1));
    await tester.tap(find.byKey(const ValueKey('undo')));
    await tester.pump();
    expect(session.content.items, isEmpty, reason: 'undo went to the slide');
    await tester.pump(const Duration(seconds: 2));
    expect(
      ((rig.store.saved!['pages'] as List).first as Map)['items'] as List,
      hasLength(1),
      reason: 'the board kept its line',
    );

    // 13.33 inch slides (16:9): a printed cm is 1000 / 33.867 page units.
    final geometry = pane(tester).widget.geometry!;
    expect(geometry.unitsPerCm, closeTo(1000 / (960 / (72 / 2.54)), 1e-9));
    expect(geometry, isA<GeometryTools>());
  });

  testWidgets('the first PowerPoint says the reader is experimental, once', (
    tester,
  ) async {
    final rig = await pumpApp(tester, seenNotice: false);
    await action(tester, 'action-pdf-mode');
    await settle(tester);
    await tester.tap(find.text('lesson.pptx'));
    await untilSlides(tester);
    await tester.pumpAndSettle();
    expect(find.textContaining('experimental'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('slides-notice-ok')));
    await tester.pumpAndSettle();
    expect(find.textContaining('experimental'), findsNothing);
    expect(rig.settings.values['slidesNoticeSeen'], isTrue);

    // Another PowerPoint later: no notice.
    await action(tester, 'action-pdf-other');
    await settle(tester);
    await tester.tap(find.text('lesson.pptx'));
    await untilSlides(tester);
    await tester.pumpAndSettle();
    expect(find.textContaining('experimental'), findsNothing);
    await tester.pump(const Duration(seconds: 2));
  });
}
