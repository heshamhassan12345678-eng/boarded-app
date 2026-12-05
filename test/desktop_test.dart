import 'package:boarded/app.dart';
import 'package:boarded/storage/board_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<(MemoryBoardStore, List<bool>)> pumpApp(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final store = MemoryBoardStore();
  final exited = <bool>[];
  await tester.pumpWidget(
    BoardedApp(store: store, exitApp: () async => exited.add(store.saves > 0)),
  );
  await tester.pump();
  return (store, exited);
}

Future<void> drawLine(WidgetTester tester) async {
  final g = await tester.startGesture(const Offset(500, 300));
  await g.moveTo(const Offset(700, 320));
  await g.up();
  await tester.pump();
}

void main() {
  testWidgets('the 3-dot menu opens on the first tap and lists the tools', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('tool-more')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('panel-more')), findsOneWidget);
    for (final name in [
      'calculator',
      'timer',
      'stopwatch',
      'note',
      'image',
      'picker',
      'dice',
    ]) {
      expect(find.byKey(ValueKey('more-$name')), findsOneWidget, reason: name);
    }
  });

  testWidgets(
    'phones and tablets have no Exit button (the system closes apps)',
    (tester) async {
      await pumpApp(tester);
      await tester.tap(find.byKey(const ValueKey('tool-more')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('exit-app')), findsNothing);
    },
  );

  for (final platform in [
    TargetPlatform.windows,
    TargetPlatform.macOS,
    TargetPlatform.linux,
  ]) {
    testWidgets(
      'on ${platform.name} the 3-dot menu has a red Exit that saves first',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        try {
          final (_, exited) = await pumpApp(tester);
          await drawLine(tester);
          await tester.tap(find.byKey(const ValueKey('tool-more')));
          await tester.pumpAndSettle();
          final exit = find.byKey(const ValueKey('exit-app'));
          expect(exit, findsOneWidget);
          final button = tester.widget<FilledButton>(
            find.descendant(of: exit, matching: find.byType(FilledButton)),
          );
          expect(
            button.style!.backgroundColor!.resolve({}),
            const Color(0xFFE53935),
          );
          await tester.tap(exit);
          await tester.pump();
          await tester.pump();
          expect(exited, [true], reason: 'saved before exiting');
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );
  }

  testWidgets('on desktop the actions menu has Exit too', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await pumpApp(tester);
      await tester.tap(find.byKey(const ValueKey('actions-handle')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('action-exit')), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
