// Renders screenshots of the app for the README and for checking the layout by eye.
//
//   SCREENSHOT=1 flutter test test/screenshot_test.dart --update-goldens
//
// Skipped otherwise: pixels differ between machines, so these are pictures, not checks.
import 'dart:io';

import 'package:boarded/app.dart';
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
  await tester.pumpWidget(const BoardedApp());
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
}
