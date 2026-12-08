// Benchmarks for the things that lag on low-end devices. Not part of the normal
// test run (it lives outside test/). Run:
//
//   flutter test tool/perf/bench_test.dart
//
// Each case prints the median time in ms. "v0.4.0" cases copy how 0.4.0 did the
// work, so the old and new ways are timed side by side on the same machine.
// ignore_for_file: avoid_print, invalid_use_of_visible_for_testing_member
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:boarded/board/board_document.dart';
import 'package:boarded/board/page_background.dart';
import 'package:boarded/drawing/paper.dart';
import 'package:boarded/drawing/item_painter.dart';
import 'package:boarded/drawing/ink_chunks.dart';
import 'package:boarded/drawing/ink_snapshot.dart';
import 'package:boarded/drawing/zoom_pan.dart';
import 'package:boarded/geometry/geometry_painter.dart';
import 'package:boarded/geometry/geometry_tool.dart';
import 'package:boarded/geometry/geometry_tools.dart';
import 'package:boarded/drawing/items.dart';
import 'package:boarded/drawing/live_stroke.dart';
import 'package:boarded/drawing/page_content.dart';
import 'package:boarded/pdf/device_memory.dart';
import 'package:boarded/pdf/pdf_pages.dart';
import 'package:boarded/slides/pptx_parser.dart';
import 'package:boarded/slides/slide_deck.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test/pdf/fake_pdf.dart';
import 'boards.dart';

final results = <String, double>{};

void report(String label, double value, [String unit = 'ms']) {
  results[label] = value;
  print('${label.padRight(58)} ${value.toStringAsFixed(2).padLeft(9)} $unit');
}

/// A long wavy line, like writing a sentence without lifting the pen.
List<Offset> longLine(int n) => [
  for (var i = 0; i < n; i++)
    Offset(10 + i * 0.6, 200 + 60 * math.sin(i / 25) + 8 * math.sin(i / 3)),
];

ui.Picture recordAll(List<BoardItem> items) {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  for (final item in items) {
    paintItem(canvas, item);
  }
  return recorder.endRecording();
}

Future<void> raster(ui.Picture scene) async {
  final image = await scene.toImage(1280, 800);
  await image.toByteData();
  image.dispose();
}

void main() {
  final board = bigBoard();
  final bounds = boardBounds(board);

  tearDownAll(() {
    final out = File('build/perf/last.json')..createSync(recursive: true);
    out.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(results));
  });

  group('writing', () {
    for (final pressure in [true, false]) {
      for (final n in [50, 500, 2000]) {
        test('v0.4.0 live update, ${pressure ? 'pressure' : 'even'} $n', () {
          final points = longLine(n);
          final pressures = [for (var i = 0; i < n; i++) 0.5];
          final ms = timeIt(() {
            // Each move made a new Stroke (copying the points) and drew it whole.
            final s = Stroke(
              kind: StrokeKind.pen,
              color: const ui.Color(0xFF000000),
              width: 3,
              points: points,
              pressures: pressure ? pressures : null,
            );
            final recorder = ui.PictureRecorder();
            paintItem(ui.Canvas(recorder), s);
            recorder.endRecording().dispose();
          });
          report(
            'v0.4.0 live update (${pressure ? 'pressure' : 'even'}, $n points)',
            ms,
          );
        });
      }
    }
  });

  group('writing (v0.4.1)', () {
    for (final pressure in [true, false]) {
      for (final n in [50, 500, 2000]) {
        test('v0.4.1 live update, ${pressure ? 'pressure' : 'even'} $n', () {
          final points = longLine(n + 400);
          final live = LiveStroke(
            kind: StrokeKind.pen,
            color: const ui.Color(0xFF000000),
            width: 3,
            withPressure: pressure,
          );
          for (var i = 0; i < n; i++) {
            live.add(points[i], 0.5);
          }
          var next = n;
          final ms = timeIt(() {
            // One move: the line grows by a point and is drawn again.
            live.add(points[next++], 0.5);
            final recorder = ui.PictureRecorder();
            live.paint(ui.Canvas(recorder));
            recorder.endRecording().dispose();
          }, runs: 101);
          report(
            'v0.4.1 live update (${pressure ? 'pressure' : 'even'}, $n points)',
            ms,
          );
        });
      }
    }
  });

  group('moving and zooming', () {
    test('v0.4.0 frame (record + raster), whole board and 3x zoom', () async {
      final all = recordAll(board);
      Future<void> frame(double scale, Offset offset) {
        final recorder = ui.PictureRecorder();
        ui.Canvas(recorder)
          ..save()
          ..translate(offset.dx, offset.dy)
          ..scale(scale)
          ..drawPicture(all)
          ..restore();
        return raster(recorder.endRecording());
      }

      final empty = await timeItAsync(() {
        final recorder = ui.PictureRecorder();
        ui.Canvas(recorder);
        return raster(recorder.endRecording());
      });
      report('empty frame (raster + read back, subtracted below)', empty);
      final fit = await timeItAsync(
        () => frame(0.25, -bounds.topLeft * 0.25),
        runs: 7,
      );
      report('v0.4.0 frame, whole board (zoom 25%)', fit - empty);
      final centre = bounds.center;
      final zoomed = await timeItAsync(
        () => frame(3, const Offset(640, 400) - centre * 3),
        runs: 7,
      );
      report('v0.4.0 frame, zoomed in (300%)', zoomed - empty);
    });

    test('v0.4.0 one more line on a full board (re-record)', () {
      recordAll(board).dispose(); // paths cached, as on a board in use
      final ms = timeIt(() => recordAll(board).dispose(), runs: 9);
      report('v0.4.0 add a line to a full board (record)', ms);
    });
  });

  group('moving and zooming (v0.4.1)', () {
    test('v0.4.1 chunks: frame, whole board and 3x zoom', () async {
      final ink = InkChunks()..update(board);
      Future<void> frame(double scale, Offset offset) {
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder)
          ..save()
          ..translate(offset.dx, offset.dy)
          ..scale(scale);
        ink.paint(
          canvas,
          ui.Rect.fromLTWH(
            -offset.dx / scale,
            -offset.dy / scale,
            1280 / scale,
            800 / scale,
          ),
        );
        canvas.restore();
        return raster(recorder.endRecording());
      }

      final empty = await timeItAsync(() {
        final recorder = ui.PictureRecorder();
        ui.Canvas(recorder);
        return raster(recorder.endRecording());
      });
      final fit = await timeItAsync(
        () => frame(0.25, -bounds.topLeft * 0.25),
        runs: 7,
      );
      report('v0.4.1 chunks: frame, whole board (zoom 25%)', fit - empty);
      final centre = bounds.center;
      final zoomed = await timeItAsync(
        () => frame(3, const Offset(640, 400) - centre * 3),
        runs: 7,
      );
      report('v0.4.1 chunks: frame, zoomed in (300%)', zoomed - empty);
      ink.dispose();
    });

    test(
      'v0.4.1 snapshot: frames while moving, and after a new line',
      () async {
        final ink = InkChunks()..update(board);
        final snapshot = InkSnapshot();
        final view = ZoomPan(scale: 0.25, offset: -bounds.topLeft * 0.25);
        var items = board;
        Future<void> frame() {
          final recorder = ui.PictureRecorder();
          snapshot.paint(
            ui.Canvas(recorder),
            const ui.Size(1280, 800),
            view: view,
            dpr: 1,
            items: items,
            drawInk: ink.paint,
            drawItem: (c, item) => paintItem(c, item),
          );
          return raster(recorder.endRecording());
        }

        final empty = await timeItAsync(() {
          final recorder = ui.PictureRecorder();
          ui.Canvas(recorder);
          return raster(recorder.endRecording());
        });
        final takes = <double>[];
        for (var i = 0; i < 5; i++) {
          snapshot.contentChanged(const []); // force a new picture
          await Future<void>.delayed(const Duration(milliseconds: 160));
          final watch = Stopwatch()..start();
          await frame();
          takes.add(watch.elapsedMicroseconds / 1000);
        }
        takes.sort();
        report(
          'v0.4.1 snapshot: taking the picture (when needed)',
          takes[2] - empty,
        );
        snapshot.viewChanged();
        await frame();
        final moving = await timeItAsync(() {
          view.panBy(const Offset(3, 2));
          snapshot.viewChanged();
          return frame();
        }, runs: 15);
        report(
          'v0.4.1 snapshot: frame while moving, whole board',
          moving - empty,
        );
        await Future<void>.delayed(const Duration(milliseconds: 200));
        await frame(); // settled picture
        items = [
          ...board,
          Stroke(
            kind: StrokeKind.pen,
            color: const ui.Color(0xFF000000),
            width: 3,
            points: longLine(80),
          ),
        ];
        ink.update(items);
        final added = await timeItAsync(frame, runs: 9);
        report(
          'v0.4.1 snapshot: frame after a new line, whole board',
          added - empty,
        );
        snapshot.dispose();
        ink.dispose();
      },
    );

    test('v0.4.1 chunks: one more line on a full board', () {
      final ink = InkChunks()..update(board);
      final extra = Stroke(
        kind: StrokeKind.pen,
        color: const ui.Color(0xFF000000),
        width: 3,
        points: longLine(80),
      );
      var flip = false;
      final with1 = [...board, extra];
      final ms = timeIt(() {
        // Alternate: add the line, take it away (each is one edit).
        ink.update((flip = !flip) ? with1 : board);
      }, runs: 31);
      report('v0.4.1 chunks: add a line to a full board (record)', ms);
      ink.dispose();
    });
  });

  group('cuts', () {
    test('rubbed-out shapes: extra cost of their layers', () async {
      final cut = board.whereType<ShapeItem>().toList();
      final whole = [
        for (final s in cut)
          ShapeItem(
            kind: s.kind,
            a: s.a,
            b: s.b,
            color: s.color,
            width: s.width,
          ),
      ];
      Future<double> frameOf(List<BoardItem> items) {
        final picture = recordAll(items);
        return timeItAsync(() {
          final recorder = ui.PictureRecorder();
          ui.Canvas(recorder)
            ..scale(0.25)
            ..translate(-bounds.left, -bounds.top)
            ..drawPicture(picture);
          return raster(recorder.endRecording());
        }, runs: 9);
      }

      final withCuts = await frameOf(cut), without = await frameOf(whole);
      report('150 shapes with cuts (saveLayer), frame', withCuts);
      report('the same 150 shapes without cuts, frame', without);
    });
  });

  group('saving', () {
    test('v0.4.0 autosave of a full board', () {
      final doc = BoardDocument(
        pages: [BoardPage(content: PageContent(board))],
      );
      final ms = timeIt(() => jsonEncode(doc.toJson()), runs: 7);
      report('v0.4.0 autosave (toJson + encode)', ms);
    });
  });

  group('saving (v0.4.1)', () {
    test('v0.4.1 autosave of a full board, items already saved once', () {
      final doc = BoardDocument(
        pages: [BoardPage(content: PageContent(board))],
      );
      doc.encode(); // done bit by bit after opening (Autosave warms it up)
      final content = doc.currentPage.content;
      var n = 0;
      final ms = timeIt(() {
        content.add(
          Stroke(
            kind: StrokeKind.pen,
            color: const ui.Color(0xFF000000),
            width: 3,
            points: longLine(60 + n++),
          ),
        );
        doc.encode();
      }, runs: 15);
      report('v0.4.1 autosave after one more line (encode)', ms);
    });
  });

  group('PDF', () {
    for (final (label, budget) in [
      ('3 GB device', PdfBudget.forMemory(3 << 30)),
      ('4-6 GB device', PdfBudget.forMemory(4 << 30)),
    ]) {
      test('v0.4.1 page pictures in memory while scrolling, $label', () async {
        final pdf = FakePdf(pages: 60);
        final pages = PdfPageImages(
          pdf,
          budgetBytes: budget.bytes,
          maxFullWidth: budget.maxFullWidth,
        );
        const shown = 1856.0; // a page fitted on a 1920 px pane
        var peak = 0;
        for (var i = 0; i < 60; i++) {
          pages.beginFrame();
          pages.imageFor(i, shown);
          if (i + 1 < 60) pages.imageFor(i + 1, shown);
          pages
            ..prefetch(i - 1)
            ..prefetch(i + 2);
          for (var k = 0; k < 8; k++) {
            await Future<void>.delayed(Duration.zero);
          }
          peak = math.max(peak, pages.keptBytes);
        }
        report(
          'v0.4.1 PDF page pictures, peak memory ($label)',
          peak / (1 << 20),
          'MB',
        );
        pages.dispose();
      });
    }
  });

  group('page backgrounds (v0.4.2)', () {
    test('paper under a 1920x1080 board, each style, 25% and 100%', () async {
      const view = ui.Size(1920, 1080);
      ui.Picture record(PageBackground bg, double scale) {
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder)..scale(scale);
        paintPaper(
          canvas,
          ui.Rect.fromLTWH(13, 7, view.width / scale, view.height / scale),
          scale,
          bg,
        );
        return recorder.endRecording();
      }

      Future<void> frame(ui.Picture scene) async {
        final image = await scene.toImage(1920, 1080);
        await image.toByteData();
        image.dispose();
        scene.dispose();
      }

      final empty = await timeItAsync(
        () => frame(record(const PageBackground(), 1)),
        runs: 9,
      );
      report('v0.4.2 plain page frame, 1920x1080 (subtracted below)', empty);
      for (final style in PaperStyle.values.skip(1)) {
        for (final scale in [0.25, 1.0]) {
          final bg = PageBackground(style: style);
          final build = timeIt(() => record(bg, scale).dispose(), runs: 15);
          final ms = await timeItAsync(() => frame(record(bg, scale)), runs: 9);
          report(
            'v0.4.2 ${style.name} at ${(scale * 100).round()}%: '
            'record ${build.toStringAsFixed(2)}, frame +',
            ms - empty,
          );
        }
      }
      // Dots and isometric paper are one picture while moving (as the ink is).
      for (final style in [PaperStyle.dots, PaperStyle.isometric]) {
        final bg = PageBackground(style: style);
        final snapshot = InkSnapshot();
        final zoom = ZoomPan(scale: 0.25);
        Future<void> moving() {
          final recorder = ui.PictureRecorder();
          snapshot.paint(
            ui.Canvas(recorder),
            view,
            view: zoom,
            dpr: 1,
            items: const [],
            drawInk: (canvas, visible) =>
                paintPaper(canvas, visible, zoom.scale, bg),
            drawItem: (_, _) {},
          );
          return frame(recorder.endRecording());
        }

        final takes = <double>[];
        for (var i = 0; i < 5; i++) {
          snapshot.clear();
          final watch = Stopwatch()..start();
          await moving();
          takes.add(watch.elapsedMicroseconds / 1000);
        }
        takes.sort();
        report(
          'v0.4.2 ${style.name} at 25%: taking the picture, once a gesture',
          takes[2] - empty,
        );
        final ms = await timeItAsync(() {
          zoom.panBy(const ui.Offset(3, 2));
          snapshot.viewChanged();
          return moving();
        }, runs: 15);
        report(
          'v0.4.2 ${style.name} at 25%, picture: frame while moving +',
          ms - empty,
        );
        snapshot.dispose();
      }
      // The densest case: the smallest size, zoomed out as far as it goes.
      for (final style in [
        PaperStyle.dots,
        PaperStyle.graph,
        PaperStyle.isometric,
      ]) {
        final bg = PageBackground(style: style, size: PageBackground.minSize);
        final ms = await timeItAsync(() => frame(record(bg, 0.5)), runs: 9);
        report('v0.4.2 ${style.name}, size 16 at 50%: frame +', ms - empty);
      }
    });
  });

  group('geometry tools (v0.5.0)', () {
    test('geometry: paint all five tools, a frame at 100% and 400%', () async {
      final tools = GeometryTools(unitsPerCm: GeometryTools.boardUnitsPerCm);
      for (final (kind, at) in const [
        (GeometryKind.ruler, ui.Offset(640, 200)),
        (GeometryKind.protractor, ui.Offset(400, 600)),
        (GeometryKind.setSquare45, ui.Offset(900, 500)),
        (GeometryKind.setSquare60, ui.Offset(1000, 300)),
        (GeometryKind.compass, ui.Offset(250, 500)),
      ]) {
        tools.toggle(kind, at);
      }
      Future<void> blank() {
        final recorder = ui.PictureRecorder();
        ui.Canvas(recorder);
        return raster(recorder.endRecording());
      }

      Future<double> median(Future<void> Function() frame) async {
        for (var i = 0; i < 5; i++) {
          await blank();
          await frame();
        }
        final diffs = <double>[];
        final watch = Stopwatch();
        for (var i = 0; i < 41; i++) {
          watch
            ..reset()
            ..start();
          await blank();
          final b = watch.elapsedMicroseconds;
          watch
            ..reset()
            ..start();
          await frame();
          diffs.add((watch.elapsedMicroseconds - b) / 1000);
        }
        diffs.sort();
        return diffs[diffs.length ~/ 2];
      }

      // One tool alone, as when it is moved or turned (only its layer is
      // drawn again).
      for (final t in tools.tools) {
        final alone = GeometryTools(unitsPerCm: GeometryTools.boardUnitsPerCm)
          ..toggle(t.kind, t.centre);
        final painter = GeometryPainter(alone, ZoomPan());
        report(
          'v0.5.0 geometry: ${t.kind.name} alone, frame at 100% +',
          await median(() {
            final recorder = ui.PictureRecorder();
            painter.paint(ui.Canvas(recorder), const ui.Size(1280, 800));
            return raster(recorder.endRecording());
          }),
        );
      }

      for (final scale in const [1.0, 4.0]) {
        final view = ZoomPan()
          ..setView(
            scale,
            const ui.Offset(640, 400) - const ui.Offset(640, 400) * scale,
          );
        final painter = GeometryPainter(tools, view);
        Future<void> frame() {
          final recorder = ui.PictureRecorder();
          painter.paint(ui.Canvas(recorder), const ui.Size(1280, 800));
          return raster(recorder.endRecording());
        }

        // A blank frame and a frame with the tools, back to back, many times:
        // the median of the differences (a lone blank frame varies by ms).
        report(
          'v0.5.0 geometry: all five tools, frame at ${(scale * 100).round()}% +',
          await median(frame),
        );
      }
    });
  });

  group('slides', () {
    test('reading a deck, and drawing a slide 1920 px wide', () async {
      double median(List<double> xs) => (xs..sort())[xs.length ~/ 2];
      for (final name in ['text', 'tables', 'pictures', 'shapes']) {
        final bytes = File('test/slides/data/$name.pptx').readAsBytesSync();
        final reads = <double>[];
        for (var i = 0; i < 9; i++) {
          final watch = Stopwatch()..start();
          parsePptx(bytes);
          reads.add(watch.elapsedMicroseconds / 1000);
        }
        report('slides: read $name.pptx', median(reads));
        final deck = SlideDeck.of(parsePptx(bytes));
        final slide = name == 'text' ? 1 : 0;
        (await deck.renderPage(slide, 1920)).dispose(); // pictures decoded
        final draws = <double>[];
        for (var i = 0; i < 9; i++) {
          final watch = Stopwatch()..start();
          final image = await deck.renderPage(slide, 1920);
          draws.add(watch.elapsedMicroseconds / 1000);
          image.dispose();
        }
        report(
          'slides: draw $name slide ${slide + 1} at 1920 px',
          median(draws),
        );
        await deck.dispose();
      }
    });
  });
}
