import 'dart:io';
import 'dart:ui' as ui;

import 'package:boarded/drawing/edit_requests.dart';
import 'package:boarded/drawing/selection.dart';
import 'package:boarded/pdf/pdf_notes_store.dart';
import 'package:boarded/slides/slide_pane.dart';
import 'package:boarded/slides/slide_session.dart';
import 'package:boarded/tools/tool.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'slide_session_test.dart' show FakeSlides;

class Rig {
  Rig(this.session);

  final SlideSession session;
  final tools = ToolController();
  final selection = Selection();
  final edits = EditRequests();
  final pane = GlobalKey<SlidePaneState>();

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const ui.Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SlidePane(
            key: pane,
            session: session,
            tools: tools,
            selection: selection,
            edits: edits,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }
}

Future<Rig> rig(WidgetTester tester, {int count = 3}) async {
  final session = (await tester.runAsync(() async {
    final dir = await Directory.systemTemp.createTemp('pane');
    final path = '${dir.path}/deck.pptx';
    await File(path).writeAsBytes(List.generate(100, (i) => i));
    return SlideSession.open(
      path,
      opener: (_) async => FakeSlides(count),
      notes: MemoryPdfNotesStore(),
    );
  }))!;
  final r = Rig(session);
  await r.pump(tester);
  return r;
}

Future<void> drawLine(WidgetTester tester) async {
  final g = await tester.startGesture(const ui.Offset(300, 300));
  await g.moveTo(const ui.Offset(400, 320));
  await g.moveTo(const ui.Offset(500, 300));
  await g.up();
  await tester.pump();
}

void main() {
  testWidgets('the slide button, and each slide with its own notes', (
    tester,
  ) async {
    final r = await rig(tester);
    expect(find.text('Slide 1 / 3'), findsOneWidget);
    await drawLine(tester);
    expect(r.session.content.items, hasLength(1));

    await tester.tap(find.byKey(const ValueKey('pdf-page-next')));
    await tester.pumpAndSettle();
    expect(find.text('Slide 2 / 3'), findsOneWidget);
    expect(r.session.current, 1);
    expect(r.session.content.items, isEmpty, reason: 'its own, empty notes');

    await tester.tap(find.byKey(const ValueKey('pdf-page-prev')));
    await tester.pumpAndSettle();
    expect(r.session.content.items, hasLength(1), reason: 'still there');
    await tester.pump(const Duration(seconds: 2)); // the notes are saved
  });

  testWidgets('tapping the number goes to a slide', (tester) async {
    final r = await rig(tester);
    await tester.tap(find.byKey(const ValueKey('pdf-page')));
    await tester.pumpAndSettle();
    expect(find.text('Go to slide'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('pdf-goto-field')), '3');
    await tester.tap(find.byKey(const ValueKey('pdf-goto-go')));
    await tester.pumpAndSettle();
    expect(r.session.current, 2);
    expect(find.text('Slide 3 / 3'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('the slide opens fills the pane and never zooms', (tester) async {
    final r = await rig(tester);
    final v = r.session.viewport;
    // 16:9 in 800 x 600, edge to edge: 800 / 1000 wide, centred up and down.
    expect(v.scale, closeTo(0.8, 1e-9));
    expect(v.offset.dx, closeTo(0, 1e-9));
    expect(v.offset.dy, closeTo((600 - 562.5 * 0.8) / 2, 1e-9));
    final fitted = v.offset;
    // Two fingers move and pinch out: nothing moves, nothing gets smaller.
    final a = await tester.startGesture(const ui.Offset(300, 300), pointer: 1);
    final b = await tester.startGesture(const ui.Offset(500, 300), pointer: 2);
    await a.moveTo(const ui.Offset(350, 320));
    await b.moveTo(const ui.Offset(480, 320));
    await a.up();
    await b.up();
    await tester.pump();
    expect(v.scale, closeTo(0.8, 1e-9));
    expect(v.offset, fitted);
    // Fingers spread apart: no zooming in either.
    final c = await tester.startGesture(const ui.Offset(380, 300), pointer: 3);
    final d = await tester.startGesture(const ui.Offset(420, 300), pointer: 4);
    await c.moveTo(const ui.Offset(200, 300));
    await d.moveTo(const ui.Offset(600, 300));
    await c.up();
    await d.up();
    await tester.pump();
    expect(v.scale, closeTo(0.8, 1e-9));
    expect(v.offset, fitted);
    // Left alone, nothing is drawn again.
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('turning the slide drops the selection', (tester) async {
    final r = await rig(tester);
    await drawLine(tester);
    r.selection.set(r.session.content.items);
    expect(r.selection.isEmpty, isFalse);
    r.pane.currentState!.turnSlide(1);
    await tester.pumpAndSettle();
    expect(r.selection.isEmpty, isTrue);
    await tester.pump(const Duration(seconds: 2));
  });
}
