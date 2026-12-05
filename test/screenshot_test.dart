// Renders screenshots of the app for the README and for checking the layout by eye.
//
//   SCREENSHOT=1 flutter test test/screenshot_test.dart --update-goldens
//
// Skipped otherwise: pixels differ between machines, so these are pictures, not checks.
import 'dart:io';
import 'dart:math' as math;

import 'package:boarded/app.dart';
import 'package:boarded/storage/board_store.dart';
import 'package:boarded/tools/tool.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
}

Future<void> _show(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  await tester.runAsync(_loadRoboto);
  await tester.pumpWidget(BoardedApp(store: MemoryBoardStore()));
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
    'shapes: all 20 shapes, arrows, and the shape panel',
    (tester) => _withShadows(() async {
      await _show(tester, const Size(1280, 800));
      Future<void> openShapes() async {
        if (find.byKey(const ValueKey('panel-shapes')).evaluate().isEmpty) {
          await tester.tap(find.byKey(const ValueKey('tool-shapes')));
          await tester.pumpAndSettle();
        }
      }

      Future<void> pick(String key) async {
        await openShapes();
        if (find.byKey(ValueKey(key)).evaluate().isEmpty) {
          await tester.tap(find.text('All shapes'));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
      }

      var i = 0;
      for (final shape in ShapeTool.values) {
        if (shape == ShapeTool.heart) {
          await openShapes();
          await tester.tap(find.byKey(const ValueKey('shape-fill')));
          await tester.pump();
        }
        await pick('shape-${shape.name}');
        final col = i % 7, row = i ~/ 7;
        final from = Offset(330 + col * 125.0, 90 + row * 140.0);
        await _line(tester, [
          from,
          from + const Offset(50, 45),
          from + const Offset(100, 90),
        ]);
        i++;
      }
      await tester.tap(find.byKey(const ValueKey('tool-arrow')));
      await tester.pump();
      await _line(tester, [const Offset(330, 560), const Offset(560, 520)]);
      await tester.tap(find.byKey(const ValueKey('tool-shapes')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('All shapes'));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(BoardedApp),
        matchesGoldenFile('../docs/screenshots/board-shapes.png'),
      );
    }),
    skip: !_enabled,
  );
}
