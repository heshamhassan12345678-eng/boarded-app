import 'package:boarded/app.dart';
import 'package:boarded/tools/tool.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> pumpApp(
  WidgetTester tester, {
  Size size = const Size(1280, 800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const BoardedApp());
  await tester.pump();
}

IconButton iconButton(WidgetTester tester, String key) =>
    tester.widget<IconButton>(
      find.descendant(
        of: find.byKey(ValueKey(key)),
        matching: find.byType(IconButton),
      ),
    );

void main() {
  testWidgets('shows the concept layout', (tester) async {
    await pumpApp(tester);
    for (final tool in Tool.values) {
      expect(
        find.byKey(ValueKey('tool-${tool.name}')),
        findsOneWidget,
        reason: tool.name,
      );
    }
    expect(find.text('100%'), findsOneWidget);
    expect(
      iconButton(tester, 'undo').onPressed,
      isNull,
      reason: 'nothing to undo yet',
    );
    expect(
      iconButton(tester, 'redo').onPressed,
      isNull,
      reason: 'nothing to redo yet',
    );
    expect(find.text('1 / 1'), findsOneWidget);
    expect(find.byKey(const ValueKey('actions-handle')), findsOneWidget);
  });

  testWidgets('page arrows: nothing before page 1, a new page after the last', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('page-previous')));
    await tester.pump();
    expect(find.text('1 / 1'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('page-next')));
    await tester.pump();
    expect(find.text('2 / 2'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('page-previous')));
    await tester.pump();
    expect(find.text('1 / 2'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('page-next')));
    await tester.pump();
    expect(
      find.text('2 / 2'),
      findsOneWidget,
      reason: 'moves to the existing page, no new one',
    );
  });

  testWidgets(
    'the chosen pen or marker is a bit bigger (pen is ready on start)',
    (tester) async {
      await pumpApp(tester);
      final pen = find.byKey(const ValueKey('tool-pen'));
      final marker = find.byKey(const ValueKey('tool-marker'));
      double scaleOf(Finder tool) => tester
          .widget<AnimatedScale>(
            find.descendant(of: tool, matching: find.byType(AnimatedScale)),
          )
          .scale;

      expect(
        scaleOf(pen),
        greaterThan(1.0),
        reason: 'pen is chosen when the app opens',
      );
      expect(scaleOf(marker), 1.0);

      await tester.tap(marker);
      await tester.pumpAndSettle();
      expect(scaleOf(marker), greaterThan(1.0));
      expect(scaleOf(pen), 1.0, reason: 'only the chosen tool grows');

      await tester.tap(pen);
      await tester.pumpAndSettle();
      expect(scaleOf(pen), greaterThan(1.0));
      expect(
        tester.getSemantics(pen),
        isSemantics(
          label: 'Pen',
          isSelected: true,
          isButton: true,
          hasTapAction: true,
        ),
      );
    },
  );

  testWidgets('the right-edge handle opens the actions menu with PDF mode', (
    tester,
  ) async {
    await pumpApp(tester);
    expect(find.text('PDF mode'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('actions-handle')));
    await tester.pumpAndSettle();
    expect(find.text('PDF mode'), findsOneWidget);
  });

  testWidgets('PDF mode closes the menu and says it is coming', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('actions-handle')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('action-pdf-mode')));
    await tester.pumpAndSettle();
    expect(find.text('PDF mode'), findsNothing, reason: 'menu closed');
    expect(find.text('PDF mode arrives in the next beta.'), findsOneWidget);
  });

  testWidgets('fits a phone in landscape without overflow', (tester) async {
    await pumpApp(tester, size: const Size(740, 360));
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('tool-more')), findsOneWidget);
  });
}
