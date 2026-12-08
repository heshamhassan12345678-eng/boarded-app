// Renders screenshots of the app for the README and for checking the layout by eye.
//
//   SCREENSHOT=1 flutter test test/screenshot_test.dart --update-goldens
//
// Skipped otherwise: pixels differ between machines, so these are pictures, not checks.
import 'dart:io';
import 'dart:math' as math;

import 'package:boarded/app.dart';
import 'package:boarded/geometry/geometry_tool.dart';
import 'package:boarded/board/page_background.dart';
import 'package:boarded/drawing/drawing_surface.dart';
import 'package:boarded/drawing/items.dart';
import 'package:boarded/pdf/pdf_library.dart';
import 'package:boarded/pdf/pdf_notes_store.dart';
import 'package:boarded/pdf/pdf_pane.dart';
import 'package:boarded/pdf/pdf_source.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:boarded/storage/board_store.dart';
import 'package:boarded/storage/settings_store.dart';
import 'package:boarded/tools/tool.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:boarded/document/document_source.dart';
import 'package:boarded/slides/slide_deck.dart';
import 'package:boarded/slides/slide_pane.dart';

final bool _enabled = Platform.environment.containsKey('SCREENSHOT');

Future<void> _loadRoboto() async {
  final dir =
      '${Platform.environment['FLUTTER_ROOT'] ?? '/root/flutter'}/bin/cache/artifacts/material_fonts';
  final loader = FontLoader('Roboto');
  for (final file in [
    'Roboto-Regular.ttf',
    'Roboto-Medium.ttf',
    'Roboto-Bold.ttf',
  ]) {
    loader.addFont(
      File('$dir/$file').readAsBytes().then((b) => ByteData.view(b.buffer)),
    );
  }
  await loader.load();
  // The app's own text fonts (bundled in assets/fonts).
  for (final (family, files) in const [
    ('Inter', ['Inter-Regular.ttf', 'Inter-Bold.ttf']),
    (
      'Noto Sans Arabic',
      ['NotoSansArabic-Regular.ttf', 'NotoSansArabic-Bold.ttf'],
    ),
    ('Carlito', ['Carlito-Regular.ttf', 'Carlito-Bold.ttf']),
  ]) {
    final bundled = FontLoader(family);
    for (final file in files) {
      bundled.addFont(
        File('assets/fonts/$file')
            .readAsBytes()
            .then((b) => ByteData.view(b.buffer)),
      );
    }
    await bundled.load();
  }
}

Future<DocumentSource> _realPdf(String path) async {
  if (documentKindOf(path) == DocumentKind.slides) return SlideDeck.open(path);
  await pdfrxInitialize();
  return pdfSourceOf(await PdfDocument.openFile(path));
}

Future<void> _show(
  WidgetTester tester,
  Size size, {
  SettingsStore? settings,
  PdfLibrary? pdfLibrary,
}) async {
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  await tester.runAsync(_loadRoboto);
  await tester.pumpWidget(
    BoardedApp(
      store: MemoryBoardStore(),
      settings: settings ?? MemorySettingsStore(),
      pdfLibrary: pdfLibrary,
      pdfOpener: _realPdf,
      pdfNotes: MemoryPdfNotesStore(),
      random: math.Random(7),
    ),
  );
  // Let flutter_svg finish loading the pictures (real async work).
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

/// Real soft shadows instead of the test renderer's flat outlines; restored for the framework's end-of-test check.
Future<void> _withShadows(Future<void> Function() body) async {
  debugDisableShadows = false;
  try {
    await body();
  } finally {
    debugDisableShadows = true;
  }
}

/// A finger line through [points].
Future<void> _line(WidgetTester tester, List<Offset> points) async {
  final g = await tester.startGesture(points.first);
  for (final p in points.skip(1)) {
    await g.moveTo(p);
  }
  await g.up();
}

/// A stylus line whose pressure goes from light to hard and back.
Future<void> _stylus(WidgetTester tester, List<Offset> points) async {
  const id = 42;
  double pressure(int i) =>
      0.1 + 0.9 * math.sin(math.pi * i / (points.length - 1));
  void send(PointerEvent e) => tester.binding.handlePointerEvent(e);
  send(const PointerAddedEvent(pointer: id, kind: PointerDeviceKind.stylus));
  send(
    PointerDownEvent(
      pointer: id,
      kind: PointerDeviceKind.stylus,
      position: points.first,
      pressure: pressure(0),
      pressureMin: 0,
      pressureMax: 1,
    ),
  );
  for (var i = 1; i < points.length; i++) {
    send(
      PointerMoveEvent(
        pointer: id,
        kind: PointerDeviceKind.stylus,
        position: points[i],
        pressure: pressure(i),
        pressureMin: 0,
        pressureMax: 1,
      ),
    );
  }
  send(
    PointerUpEvent(
      pointer: id,
      kind: PointerDeviceKind.stylus,
      position: points.last,
    ),
  );
  await tester.pump();
}

List<Offset> _wave(
  Offset start,
  double width,
  double height,
  int n, {
  double turns = 2,
}) => [
  for (var i = 0; i <= n; i++)
    start +
        Offset(width * i / n, height * math.sin(turns * 2 * math.pi * i / n)),
];

void main() {
  testWidgets(
    'tablet landscape',
    (tester) => _withShadows(() async {
      await _show(tester, const Size(1280, 800));
      await expectLater(
        find.byType(BoardedApp),
        matchesGoldenFile('../docs/screenshots/board-tablet.png'),
      );
    }),
    skip: !_enabled,
  );

  testWidgets(
    'tablet with the marker chosen and the actions menu open',
    (tester) => _withShadows(() async {
      await _show(tester, const Size(1280, 800));
      await tester.tap(find.byKey(const ValueKey('tool-marker')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('actions-handle')));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(BoardedApp),
        matchesGoldenFile('../docs/screenshots/board-actions.png'),
      );
    }),
    skip: !_enabled,
  );

  testWidgets(
    'phone landscape',
    (tester) => _withShadows(() async {
      await _show(tester, const Size(740, 360));
      await expectLater(
        find.byType(BoardedApp),
        matchesGoldenFile('../docs/screenshots/board-phone.png'),
      );
    }),
    skip: !_enabled,
  );

  testWidgets(
    'page background: chalkboard green with squares, white writing, the panel',
    (tester) => _withShadows(() async {
      await _show(tester, const Size(1280, 800));
      // White chalk: the pen's first colour.
      await tester.tap(find.byKey(const ValueKey('tool-pen')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('pen-colour-0')));
      await tester.pumpAndSettle();
      // A right triangle on the squares, and a wavy line of "writing".
      // A hand is never perfectly straight: a little wobble, as on a tablet.
      List<Offset> side(Offset a, Offset b) => [
        for (var i = 0; i <= 24; i++)
          Offset.lerp(a, b, i / 24)! +
              Offset(math.sin(i * 1.7) * 0.9, math.cos(i * 2.3) * 0.9),
      ];
      await _line(tester, [
        ...side(const Offset(720, 560), const Offset(1040, 560)),
        ...side(const Offset(1040, 560), const Offset(720, 320)),
        ...side(const Offset(720, 320), const Offset(720, 560)),
      ]);
      await _line(tester, [
        for (var i = 0; i <= 60; i++)
          Offset(
            700 + i * 6.0,
            200 + 22 * math.sin(i / 3.2) + 10 * math.cos(i / 1.3),
          ),
      ]);
      await tester.tap(find.byKey(const ValueKey('tool-more')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('more-background')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('bg-colour-5')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('bg-style-squares')));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(BoardedApp),
        matchesGoldenFile('../docs/screenshots/board-background.png'),
      );
    }),
    skip: !_enabled,
  );

  testWidgets(
    'drawing: finger, stylus pressure, highlighter, pixel eraser, eraser panel',
    (tester) => _withShadows(() async {
      await _show(tester, const Size(1280, 800));
      // Handwriting-like loops with a finger.
      await _line(tester, [
        for (var i = 0; i <= 60; i++)
          Offset(
            260 + i * 6.0,
            170 + 28 * math.sin(i / 3.2) + 12 * math.cos(i / 1.3),
          ),
      ]);
      // A highlighter swipe across the finger line.
      await tester.tap(find.byKey(const ValueKey('tool-marker')));
      await tester.pump();
      await _line(tester, [
        const Offset(250, 175),
        const Offset(500, 175),
        const Offset(640, 180),
      ]);
      // A straight pen line, then the pixel eraser cuts a gap in it.
      await tester.tap(find.byKey(const ValueKey('tool-pen')));
      await tester.pump();
      await _line(tester, [const Offset(260, 480), const Offset(820, 480)]);
      await tester.tap(find.byKey(const ValueKey('tool-eraser')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('tool-eraser')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pixel eraser'));
      await tester.pumpAndSettle();
      await _line(tester, [const Offset(540, 440), const Offset(545, 520)]);
      await tester.tap(find.byKey(const ValueKey('tool-pen')));
      await tester.pump();
      // Last: a stylus wave pressed lightly, then hard, then lightly. (After a stylus,
      // fingers move the board instead of drawing: palm rejection.)
      await _stylus(tester, _wave(const Offset(260, 330), 560, 40, 120));
      // Show the eraser panel for the picture.
      await tester.tap(find.byKey(const ValueKey('tool-eraser')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('tool-eraser')));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(BoardedApp),
        matchesGoldenFile('../docs/screenshots/board-drawing.png'),
      );
    }),
    skip: !_enabled,
  );

  testWidgets(
    'shapes: every shape from every group, and the shape panel',
    (tester) => _withShadows(() async {
      await _show(tester, const Size(1280, 800));
      Future<void> openShapes() async {
        if (find.byKey(const ValueKey('panel-shapes')).evaluate().isEmpty) {
          await tester.tap(find.byKey(const ValueKey('tool-shapes')));
          await tester.pumpAndSettle();
        }
        if (find.byKey(const ValueKey('panel-shapes')).evaluate().isEmpty) {
          await tester.tap(find.byKey(const ValueKey('tool-shapes')));
          await tester.pumpAndSettle();
        }
      }

      Future<void> tapIn(String key) async {
        final f = find.byKey(ValueKey(key));
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await openShapes();
      for (final group in ShapeGroup.values.skip(1)) {
        await tapIn('shape-group-${group.name}'); // open every group
      }
      var i = 0;
      for (final shape in ShapeTool.values) {
        await openShapes();
        if (shape == ShapeTool.plus) {
          // From the equations on: filled, in blue.
          await tester.tap(find.byKey(const ValueKey('shape-tab-style')));
          await tester.pumpAndSettle();
          await tapIn('shape-fill');
          await tapIn('shape-colour-6');
          await tester.tap(find.byKey(const ValueKey('shape-tab-shapes')));
          await tester.pumpAndSettle();
        }
        await tapIn('shape-${shape.name}');
        final col = i % 11, row = i ~/ 11;
        final from = Offset(420 + col * 78.0, 30 + row * 80.0);
        await _line(tester, [
          from,
          from + const Offset(30, 26),
          from + const Offset(62, 54),
        ]);
        i++;
      }
      await openShapes();
      await expectLater(
        find.byType(BoardedApp),
        matchesGoldenFile('../docs/screenshots/board-shapes.png'),
      );
    }),
    skip: !_enabled,
  );

  testWidgets(
    'styles: arrow tips, dashes, fills with opacity, and the Style popup',
    (tester) => _withShadows(() async {
      await _show(tester, const Size(1280, 800));
      Future<void> openPanel(String tool) async {
        await tester.tap(find.byKey(ValueKey('tool-$tool')));
        await tester.pumpAndSettle();
        if (find.byKey(ValueKey('panel-$tool')).evaluate().isEmpty) {
          await tester.tap(find.byKey(ValueKey('tool-$tool')));
          await tester.pumpAndSettle();
        }
      }

      // Six arrows: every end tip, with different starts, styles and colours.
      final tips = TipStyle.values;
      for (var i = 0; i < tips.length; i++) {
        await openPanel('arrow');
        await tester.tap(
          find.byKey(ValueKey('arrow-start-${tips[(i + 3) % 6].name}')),
        );
        await tester.tap(find.byKey(ValueKey('arrow-end-${tips[i].name}')));
        await tester.tap(
          find.byKey(ValueKey('arrow-line-${LineStyle.values[i % 3].name}')),
        );
        await tester.tap(find.byKey(ValueKey('arrow-colour-${i % 4}')));
        await tester.pump();
        final y = 90.0 + i * 70;
        await _line(tester, [Offset(420, y), Offset(560, y), Offset(700, y)]);
      }
      // Shapes: filled at different opacities, one dashed.
      Future<void> shape(
        String name,
        Offset at, {
        required int colour,
        String? line,
      }) async {
        await openPanel('shapes');
        await tester.tap(find.byKey(const ValueKey('shape-tab-style')));
        await tester.pumpAndSettle();
        if (line != null) {
          await tester.tap(find.byKey(ValueKey('shape-line-$line')));
        }
        await tester.tap(find.byKey(ValueKey('shape-colour-$colour')));
        await tester.pump();
        if (find
            .byKey(const ValueKey('shape-fill-colour-0'))
            .evaluate()
            .isEmpty) {
          await tester.tap(find.byKey(const ValueKey('shape-fill')));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byKey(ValueKey('shape-fill-colour-$colour')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('shape-tab-shapes')));
        await tester.pumpAndSettle();
        final key = find.byKey(ValueKey('shape-$name'));
        await tester.ensureVisible(key);
        await tester.pumpAndSettle();
        await tester.tap(key);
        await tester.pumpAndSettle();
        await _line(tester, [
          at,
          at + const Offset(70, 60),
          at + const Offset(150, 120),
        ]);
      }

      await shape('heart', const Offset(780, 70), colour: 2);
      await shape('cloud', const Offset(980, 70), colour: 6, line: 'dashed');
      await shape('star', const Offset(780, 260), colour: 4, line: 'solid');
      // Select the star and open its Style popup.
      await tester.tap(find.byKey(const ValueKey('tool-select')));
      await tester.pump();
      await tester.tapAt(const Offset(855, 330));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('select-style')));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(BoardedApp),
        matchesGoldenFile('../docs/screenshots/board-styles.png'),
      );
    }),
    skip: !_enabled,
  );

  testWidgets(
    'geometry tools: a ruler, the protractor and the compass on squares',
    (tester) => _withShadows(() async {
      await _show(tester, const Size(1280, 800));
      final surface = tester.widget<DrawingSurface>(
        find.byType(DrawingSurface),
      );
      (surface.background! as PageBackgroundNotifier).value =
          const PageBackground(style: PaperStyle.squares);
      // Zoomed out a little so the 30 cm ruler fits.
      surface.viewport.setView(0.6, Offset.zero);
      final g = surface.geometry!;
      Offset page(Offset screen) => surface.viewport.toPage(screen);
      for (final (kind, at, angle) in [
        (GeometryKind.ruler, const Offset(640, 230), -20 * math.pi / 180),
        (GeometryKind.protractor, const Offset(400, 640), 0.0),
        (GeometryKind.compass, const Offset(1010, 560), 0.0),
      ]) {
        g.toggle(kind, page(at));
        g.update(g.of(kind)!.copyWith(centre: page(at), angle: angle));
      }
      await tester.pump();
      final origin = tester.getTopLeft(find.byType(DrawingSurface));
      Offset screen(GeometryKind kind, Offset local) =>
          origin +
          surface.viewport.toScreen(toPage(g.of(kind)!, local, g.unitsPerCm));
      Future<TestGesture> along(List<Offset> points) async {
        final pen = await tester.startGesture(
          points.first,
          kind: PointerDeviceKind.stylus,
        );
        for (final p in points.skip(1)) {
          await pen.moveTo(p);
        }
        await tester.pump();
        return pen;
      }

      // Along the ruler's top edge, 8 px outside it.
      final up =
          Offset(
            math.sin(-20 * math.pi / 180),
            -math.cos(-20 * math.pi / 180),
          ) *
          8;
      await (await along([
        screen(GeometryKind.ruler, const Offset(-12, -1.6)) + up,
        screen(GeometryKind.ruler, const Offset(-3, -1.6)) + up,
        screen(GeometryKind.ruler, const Offset(6, -1.6)) + up,
      ])).up();
      // An angle of 60° along the protractor's curve.
      Offset mark(double degrees) => screen(
        GeometryKind.protractor,
        Offset(
              math.cos(-degrees * math.pi / 180),
              math.sin(-degrees * math.pi / 180),
            ) *
            8.4,
      );
      await (await along([mark(30), mark(60), mark(90)])).up();
      // A full circle with the compass handle.
      final handle =
          origin +
          surface.viewport.toScreen(
            compassParts(g.of(GeometryKind.compass)!, g.unitsPerCm).handle,
          );
      final needle = screen(GeometryKind.compass, Offset.zero);
      Offset round(double degrees) {
        final d = handle - needle;
        final a = degrees * math.pi / 180;
        return needle +
            Offset(
              d.dx * math.cos(a) - d.dy * math.sin(a),
              d.dx * math.sin(a) + d.dy * math.cos(a),
            );
      }

      await (await along([
        for (var d = 0; d <= 370; d += 10) round(d.toDouble()),
      ])).up();
      await tester.pump();
      // The pen on its way along the ruler's lower edge: the length shows.
      final down = -up;
      final pen = await along([
        screen(GeometryKind.ruler, const Offset(-10, 1.6)) + down,
        screen(GeometryKind.ruler, const Offset(-2, 1.6)) + down,
        screen(GeometryKind.ruler, const Offset(4.5, 1.6)) + down,
      ]);
      await expectLater(
        find.byType(BoardedApp),
        matchesGoldenFile('../docs/screenshots/geometry.png'),
      );
      await pen.up();
      await tester.pump();
    }),
    skip: !_enabled,
  );

  testWidgets(
    'classroom tools: calculator, timer, dice, name picker, sticky note',
    (tester) => _withShadows(() async {
      await _show(
        tester,
        const Size(1280, 800),
        settings: MemorySettingsStore({
          'classList': ['Amira', 'Ben', 'Chloe', 'Dev', 'Elif'],
        }),
      );
      Future<void> open(String name) async {
        await tester.tap(find.byKey(const ValueKey('tool-more')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ValueKey('more-$name')));
        await tester.pumpAndSettle();
      }

      Future<void> moveWindow(String name, Offset by) async {
        await tester.drag(find.byKey(ValueKey('window-drag-$name')), by);
        await tester.pumpAndSettle();
      }

      // A sticky note, moved to the right.
      await open('note');
      await tester.enterText(
        find.byKey(const ValueKey('text-editor')),
        'Homework:\npage 12, 1-6',
      );
      await tester.tapAt(const Offset(1200, 60));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('tool-select')));
      await tester.pump();
      await tester.tapAt(const Offset(640, 400));
      await tester.pump();
      await _line(tester, [
        const Offset(640, 400),
        const Offset(800, 450),
        const Offset(960, 500),
      ]);
      await tester.tapAt(const Offset(1200, 60));
      await tester.pump();

      await open('calculator');
      for (final k in ['sin', '3', '0', ')', '×', '2', '=']) {
        await tester.tap(find.byKey(ValueKey('calc-$k')));
        await tester.pump();
      }
      await open('timer');
      await moveWindow('timer', const Offset(310, -28));
      await tester.tap(find.byKey(const ValueKey('timer-preset-3')));
      await tester.tap(find.byKey(const ValueKey('timer-start')));
      await tester.pump(const Duration(seconds: 42));
      await open('dice');
      await moveWindow('dice', const Offset(282, 220));
      await tester.tap(find.byKey(const ValueKey('dice-count-2')));
      await tester.tap(find.byKey(const ValueKey('dice-roll')));
      await tester.pump(const Duration(seconds: 1));
      await open('picker');
      await moveWindow('picker', const Offset(560, -84));
      await tester.tap(find.byKey(const ValueKey('picker-pick')));
      await tester.pump(const Duration(seconds: 1));
      await expectLater(
        find.byType(BoardedApp),
        matchesGoldenFile('../docs/screenshots/board-tools.png'),
      );
      // Stop the timer so no timer is left running.
      await tester.tap(find.byKey(const ValueKey('window-close-timer')));
      await tester.pump();
    }),
    skip: !_enabled,
  );

  testWidgets(
    'cutting: the pixel eraser and the lasso on shapes, an arrow and ink',
    (tester) => _withShadows(() async {
      await _show(tester, const Size(1280, 800));
      Future<void> shape(String name, Offset from, Offset to) async {
        await tester.tap(find.byKey(const ValueKey('tool-shapes')));
        await tester.pumpAndSettle();
        if (find.byKey(const ValueKey('panel-shapes')).evaluate().isEmpty) {
          await tester.tap(find.byKey(const ValueKey('tool-shapes')));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byKey(ValueKey('shape-$name')));
        await tester.pumpAndSettle();
        await _line(tester, [from, Offset.lerp(from, to, 0.5)!, to]);
        await tester.pump();
      }

      await shape('rectangle', const Offset(300, 150), const Offset(600, 350));
      await tester.tap(find.byKey(const ValueKey('tool-shapes')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('shape-tab-style')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('shape-fill')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('shape-tab-shapes')));
      await tester.pumpAndSettle();
      await shape('ellipse', const Offset(720, 150), const Offset(920, 350));
      await tester.tap(find.byKey(const ValueKey('tool-arrow')));
      await tester.pump();
      await _line(tester, [const Offset(300, 460), const Offset(920, 460)]);
      await tester.tap(find.byKey(const ValueKey('tool-pen')));
      await tester.pump();
      await _line(tester, _wave(const Offset(300, 570), 620, 25, 60));

      // The pixel eraser: one rub down through everything, one across the circle.
      await tester.tap(find.byKey(const ValueKey('tool-eraser')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('tool-eraser')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pixel eraser'));
      await tester.pumpAndSettle();
      await _line(tester, [
        for (var y = 110.0; y <= 620; y += 10) Offset(430, y),
      ]);
      await _line(tester, [
        for (var t = 0.0; t <= 1; t += 0.05)
          Offset.lerp(const Offset(740, 190), const Offset(900, 310), t)!,
      ]);

      // The lasso cuts out the right end of the rectangle; it is moved away.
      await tester.tap(find.byKey(const ValueKey('tool-select')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('tool-select')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('select-mode-lasso')));
      await tester.pumpAndSettle();
      await _line(tester, const [
        Offset(520, 120),
        Offset(680, 120),
        Offset(680, 380),
        Offset(520, 380),
        Offset(520, 125),
      ]);
      await tester.pump();
      await _line(tester, const [
        Offset(560, 250),
        Offset(575, 290),
        Offset(590, 330),
      ]);
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(BoardedApp),
        matchesGoldenFile('../docs/screenshots/board-cuts.png'),
      );
    }),
    skip: !_enabled,
  );

  Future<void> settleIO(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await tester.pump();
    }
  }

  /// Waits (on the real clock, up to 30 s) until the chooser's first-page
  /// pictures and the open PDF's pages are drawn: a fixed wait was overrun
  /// when the computer was busy, and the screenshot showed empty tiles.
  Future<void> waitForPdfPictures(WidgetTester tester) async {
    await settleIO(tester);
    bool done() {
      final tiles = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('pdf-tile-'),
      );
      for (final tile in tiles.evaluate()) {
        final drawn = find.descendant(
          of: find.byWidget(tile.widget),
          matching: find.byType(RawImage),
        );
        if (drawn.evaluate().isEmpty) return false;
      }
      for (final pane in tester.widgetList<PdfPane>(find.byType(PdfPane))) {
        if (!pane.session.pages.idle) return false;
      }
      for (final pane in tester.widgetList<SlidePane>(find.byType(SlidePane))) {
        if (!pane.session.pages.idle) return false;
      }
      return true;
    }

    final clock = Stopwatch()..start();
    while (!done()) {
      if (clock.elapsed > const Duration(seconds: 30)) {
        fail('the PDF pictures were not drawn within 30 s');
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump();
    }
    await tester.pump();
  }

  Future<void> openActions(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(const ValueKey('actions-handle')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
  }

  final worksheet = File('test/pdf/data/worksheet.pdf').absolute.path;
  final fractions = File('test/pdf/data/fractions.pdf').absolute.path;

  testWidgets(
    'PDF picker: the PDFs on the device with their first page',
    (tester) => _withShadows(() async {
      await _show(
        tester,
        const Size(1280, 800),
        pdfLibrary: MemoryPdfLibrary(onDevice: [worksheet, fractions]),
      );
      await openActions(tester, 'action-pdf-mode');
      await waitForPdfPictures(tester);
      await expectLater(
        find.byType(BoardedApp),
        matchesGoldenFile('../docs/screenshots/pdf-picker.png'),
      );
    }),
    skip: !_enabled,
  );

  testWidgets(
    'split screen: the board on the left, a worksheet with notes on the right',
    (tester) => _withShadows(() async {
      await _show(
        tester,
        const Size(1280, 800),
        pdfLibrary: MemoryPdfLibrary(onDevice: [worksheet]),
      );
      await openActions(tester, 'action-split-left');
      await waitForPdfPictures(tester);
      // On the board's half: a fraction worked out with the pen.
      await _line(tester, [const Offset(140, 160), const Offset(200, 160)]);
      await _line(tester, [const Offset(170, 120), const Offset(170, 140)]);
      await _line(tester, _wave(const Offset(120, 260), 420, 20, 40));
      await tester.tap(find.byKey(const ValueKey('pdf-tile-0')));
      await waitForPdfPictures(tester);
      // On the PDF: highlight question 1 and write an answer.
      await tester.tap(find.byKey(const ValueKey('tool-marker')));
      await tester.pump();
      await _line(tester, [const Offset(690, 150), const Offset(860, 150)]);
      await tester.tap(find.byKey(const ValueKey('tool-pen')));
      await tester.pump();
      await _line(tester, _wave(const Offset(920, 150), 120, 8, 30, turns: 3));
      await waitForPdfPictures(tester);
      await expectLater(
        find.byType(BoardedApp),
        matchesGoldenFile('../docs/screenshots/split-screen.png'),
      );
    }),
    skip: !_enabled,
  );

  /// The test decks under the names a teacher would give them.
  String deck(String from, String name) =>
      File('test/slides/data/$from.pptx')
          .copySync('${Directory.systemTemp.createTempSync('deck').path}/$name')
          .path;

  testWidgets(
    'PowerPoint: the chooser lists PDFs and slides together',
    (tester) => _withShadows(() async {
      await _show(
        tester,
        const Size(1280, 800),
        settings: MemorySettingsStore({'slidesNoticeSeen': true}),
        pdfLibrary: MemoryPdfLibrary(
          onDevice: [
            deck('text', 'Adding fractions.pptx'),
            worksheet,
            deck('tables', 'Fractions table.pptx'),
            fractions,
          ],
        ),
      );
      await openActions(tester, 'action-pdf-mode');
      await waitForPdfPictures(tester);
      await expectLater(
        find.byType(BoardedApp),
        matchesGoldenFile('../docs/screenshots/slides-picker.png'),
      );
    }),
    skip: !_enabled,
  );

  testWidgets(
    'PowerPoint: a slide with notes written on it',
    (tester) => _withShadows(() async {
      await _show(
        tester,
        const Size(1280, 800),
        settings: MemorySettingsStore({'slidesNoticeSeen': true}),
        pdfLibrary: MemoryPdfLibrary(
          onDevice: [deck('text', 'Adding fractions.pptx')],
        ),
      );
      await openActions(tester, 'action-pdf-mode');
      await waitForPdfPictures(tester);
      await tester.tap(find.byKey(const ValueKey('pdf-tile-0')));
      await waitForPdfPictures(tester);
      await tester.tap(find.byKey(const ValueKey('pdf-page-next')));
      await waitForPdfPictures(tester);
      await tester.tap(find.byKey(const ValueKey('tool-marker')));
      await tester.pump();
      await _line(tester, [const Offset(300, 268), const Offset(560, 268)]);
      await tester.tap(find.byKey(const ValueKey('tool-pen')));
      await tester.pump();
      await _line(tester, _wave(const Offset(640, 255), 160, 8, 30, turns: 3));
      await waitForPdfPictures(tester);
      await expectLater(
        find.byType(BoardedApp),
        matchesGoldenFile('../docs/screenshots/slides.png'),
      );
      await tester.pump(const Duration(seconds: 2)); // notes saved
    }),
    skip: !_enabled,
  );

  testWidgets(
    'PDF picker: searching by name',
    (tester) => _withShadows(() async {
      await _show(
        tester,
        const Size(1280, 800),
        pdfLibrary: MemoryPdfLibrary(onDevice: [worksheet, fractions]),
      );
      await openActions(tester, 'action-pdf-mode');
      await waitForPdfPictures(tester);
      await tester.enterText(find.byKey(const ValueKey('pdf-search')), 'work');
      await waitForPdfPictures(tester);
      await expectLater(
        find.byType(BoardedApp),
        matchesGoldenFile('../docs/screenshots/pdf-search.png'),
      );
    }),
    skip: !_enabled,
  );

  testWidgets(
    'PDF mode: the page button, and the scroll bar naming the page',
    (tester) => _withShadows(() async {
      await _show(
        tester,
        const Size(1280, 800),
        pdfLibrary: MemoryPdfLibrary(onDevice: [worksheet]),
      );
      await openActions(tester, 'action-pdf-mode');
      await waitForPdfPictures(tester);
      await tester.tap(find.byKey(const ValueKey('pdf-tile-0')));
      await waitForPdfPictures(tester);
      final thumb = tester.getCenter(
        find.byKey(const ValueKey('pdf-scroll-thumb')),
      );
      final g = await tester.startGesture(thumb);
      await g.moveBy(const Offset(0, 30));
      await g.moveBy(const Offset(0, 260));
      await waitForPdfPictures(tester);
      await expectLater(
        find.byType(BoardedApp),
        matchesGoldenFile('../docs/screenshots/pdf-navigation.png'),
      );
      await g.up();
      await tester.pumpAndSettle();
    }),
    skip: !_enabled,
  );
}
