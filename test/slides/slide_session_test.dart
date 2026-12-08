import 'dart:io';
import 'dart:ui' as ui;

import 'package:boarded/document/document_source.dart';
import 'package:boarded/drawing/items.dart';
import 'package:boarded/drawing/zoom_pan.dart';
import 'package:boarded/pdf/pdf_notes_store.dart';
import 'package:boarded/slides/slide_session.dart';
import 'package:flutter_test/flutter_test.dart';

/// Slides for tests: [count] pages of [size] points, drawn white.
class FakeSlides implements DocumentSource {
  FakeSlides(int count, {ui.Size size = const ui.Size(960, 540)})
    : pageSizes = List.filled(count, size);

  @override
  final List<ui.Size> pageSizes;

  @override
  Future<ui.Image> renderPage(int index, int pixelWidth, {ui.Rect? part}) {
    final rec = ui.PictureRecorder();
    ui.Canvas(rec).drawColor(const ui.Color(0xFFFFFFFF), ui.BlendMode.src);
    return rec.endRecording().toImage(pixelWidth, pixelWidth * 9 ~/ 16);
  }

  @override
  Future<void> dispose() async {}
}

Stroke line(double y) => Stroke(
  kind: StrokeKind.pen,
  color: const ui.Color(0xFF000000),
  width: 3,
  points: [ui.Offset(10, y), ui.Offset(200, y)],
);

void main() {
  late String path;
  late MemoryPdfNotesStore notes;
  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('slides');
    addTearDown(() => dir.delete(recursive: true));
    path = '${dir.path}/lesson.pptx';
    await File(path).writeAsBytes(List.generate(300, (i) => i % 251));
    notes = MemoryPdfNotesStore();
  });

  Future<SlideSession> open(int count) => SlideSession.open(
    path,
    opener: (_) async => FakeSlides(count),
    notes: notes,
  );

  test('each slide keeps its own notes and its own undo', () async {
    final s = await open(3);
    expect(s.count, 3);
    expect(s.current, 0);
    s.content.add(line(10));
    s.goTo(1);
    expect(s.content.items, isEmpty);
    expect(s.content.canUndo, isFalse);
    s.content.add(line(20));
    s.goTo(0);
    expect(s.content.items, hasLength(1));
    s.content.undo();
    expect(s.content.items, isEmpty);
    s.goTo(1);
    expect(s.content.items, hasLength(1), reason: 'slide 2 untouched');
    await s.close();
  });

  test('going to a slide past the end stops at the last', () async {
    final s = await open(3);
    var heard = 0;
    s.addListener(() => heard++);
    s.goTo(99);
    expect(s.current, 2);
    s.goTo(-3);
    expect(s.current, 0);
    expect(heard, 2);
    s.goTo(0);
    expect(heard, 2, reason: 'no change, no news');
    await s.close();
  });

  test('notes and the slide come back when the file is opened again', () async {
    final s = await open(3);
    s.content.add(line(10));
    s.goTo(2);
    s.content
      ..add(line(30))
      ..add(line(40));
    await s.close();
    final saved = notes.saved.values.single;
    expect(saved['format'], 'boarded-slide-notes');

    final again = await open(3);
    expect(again.current, 2);
    expect(again.content.items, hasLength(2));
    again.goTo(0);
    expect(again.content.items, hasLength(1));
    again.goTo(1);
    expect(again.content.items, isEmpty);
    await again.close();
  });

  test('notes of slides the deck no longer has are kept in the file', () async {
    final five = await open(5);
    for (var i = 0; i < 5; i++) {
      five.goTo(i);
      five.content.add(line(10.0 + i));
    }
    await five.close();

    final three = await open(3);
    for (var i = 0; i < 3; i++) {
      three.goTo(i);
      expect(three.content.items.single, isA<Stroke>());
    }
    three.content.add(line(90));
    await three.close();
    final slides = notes.saved.values.single['slides'] as List;
    expect(slides, hasLength(5));
    expect(slides[4], hasLength(1), reason: 'slide 5 still has its line');
  });

  group('the slide fits its part of the screen', () {
    const pane = ui.Size(800, 600);
    for (final (name, points) in const [
      ('4:3', ui.Size(720, 540)),
      ('16:9', ui.Size(960, 540)),
      ('A4 portrait', ui.Size(595, 842)),
    ]) {
      test('$name: fitted and centred, zoom from fit to 4 x', () {
        final limits = SlideViewLimits(points);
        final v = ZoomPan(limits: limits)..resize(pane);
        v.setView(0, ui.Offset.zero); // fit
        final slide = limits.slideRect;
        final fit = [
          (pane.width - 64) / slide.width,
          (pane.height - 64) / slide.height,
        ].reduce((a, b) => a < b ? a : b);
        expect(v.scale, closeTo(fit, 1e-9));
        expect(v.offset.dx, closeTo((800 - slide.width * fit) / 2, 1e-9));
        expect(v.offset.dy, closeTo((600 - slide.height * fit) / 2, 1e-9));
        final fitted = v.offset;
        v.panBy(const ui.Offset(40, -30));
        expect(v.offset, fitted, reason: 'a fitted slide does not move');
        v.zoomAt(const ui.Offset(400, 300), 0.5);
        expect(v.scale, closeTo(fit, 1e-9));
        v.zoomAt(const ui.Offset(400, 300), 100);
        expect(v.scale, closeTo(4 * fit, 1e-9));
        // Zoomed in, the slide covers the pane: no grey at the edges.
        v.panBy(const ui.Offset(5000, 5000));
        expect(v.offset.dx, closeTo(0, 1e-9));
        expect(v.offset.dy, closeTo(0, 1e-9));
      });
    }
  });
}
