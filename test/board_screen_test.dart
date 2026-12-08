import 'dart:io';

import 'package:boarded/app.dart';
import 'package:boarded/storage/board_store.dart';
import 'package:boarded/storage/settings_store.dart';
import 'package:boarded/tools/tool.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// A store whose file cannot be read; optionally it cannot be moved aside either.
class BrokenStore extends MemoryBoardStore {
  BrokenStore({this.canSetAside = true});
  final bool canSetAside;

  @override
  Future<Map<String, dynamic>?> load() async =>
      throw const FileSystemException('permission denied');

  @override
  Future<void> setAside() async {
    if (!canSetAside) throw const FileSystemException('read-only');
    await super.setAside();
  }
}

Future<MemoryBoardStore> pumpApp(
  WidgetTester tester, {
  Size size = const Size(1280, 800),
  MemoryBoardStore? store,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final s = store ?? MemoryBoardStore();
  await tester.pumpWidget(BoardedApp(store: s));
  await tester.pump();
  return s;
}

/// Draws a line in the free middle of the board.
Future<void> drawLine(WidgetTester tester, {double y = 300}) async {
  final g = await tester.startGesture(Offset(500, y));
  await g.moveTo(Offset(600, y + 20));
  await g.moveTo(Offset(700, y));
  await g.up();
  await tester.pump();
}

bool enabled(WidgetTester tester, String key) =>
    iconButton(tester, key).onPressed != null;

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
    expect(find.text('PDF & PowerPoint'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('actions-handle')));
    await tester.pumpAndSettle();
    expect(find.text('PDF & PowerPoint'), findsOneWidget);
  });

  testWidgets('PDF mode closes the menu and shows the PDF picker', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('actions-handle')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('action-pdf-mode')));
    await tester.pumpAndSettle();
    expect(find.text('PDF & PowerPoint'), findsNothing, reason: 'menu closed');
    expect(find.byKey(const ValueKey('pdf-picker')), findsOneWidget);
    expect(find.text('Choose a PDF or PowerPoint'), findsOneWidget);
  });

  testWidgets('fits a phone in landscape without overflow', (tester) async {
    await pumpApp(tester, size: const Size(740, 360));
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('tool-more')), findsOneWidget);
  });

  testWidgets('drawing makes undo work; undo and redo from the pills', (
    tester,
  ) async {
    await pumpApp(tester);
    await drawLine(tester);
    expect(enabled(tester, 'undo'), isTrue);
    await tester.tap(find.byKey(const ValueKey('undo')));
    await tester.pump();
    expect(enabled(tester, 'undo'), isFalse);
    expect(enabled(tester, 'redo'), isTrue);
    await tester.tap(find.byKey(const ValueKey('redo')));
    await tester.pump();
    expect(enabled(tester, 'undo'), isTrue);
  });

  testWidgets('Ctrl+Z and Ctrl+Shift+Z undo and redo', (tester) async {
    await pumpApp(tester);
    await drawLine(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(enabled(tester, 'undo'), isFalse);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(enabled(tester, 'undo'), isTrue);
  });

  testWidgets('each page keeps its own drawing', (tester) async {
    await pumpApp(tester);
    await drawLine(tester);
    await tester.tap(find.byKey(const ValueKey('page-next')));
    await tester.pump();
    expect(enabled(tester, 'undo'), isFalse, reason: 'the new page is empty');
    await tester.tap(find.byKey(const ValueKey('page-previous')));
    await tester.pump();
    expect(
      enabled(tester, 'undo'),
      isTrue,
      reason: 'page 1 still has its line',
    );
  });

  testWidgets(
    'the zoom pill follows two-finger zoom and resets to 100% when tapped',
    (tester) async {
      await pumpApp(tester);
      final a = await tester.startGesture(const Offset(600, 400), pointer: 1);
      final b = await tester.startGesture(const Offset(700, 400), pointer: 2);
      await a.moveTo(const Offset(550, 400));
      await b.moveTo(const Offset(750, 400));
      await a.up();
      await b.up();
      await tester.pump();
      expect(find.text('200%'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('zoom-label')));
      await tester.pump();
      expect(find.text('100%'), findsOneWidget);
    },
  );

  testWidgets('tapping the chosen eraser again shows the three eraser types', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('tool-eraser')));
    await tester.pumpAndSettle();
    expect(find.text('Pixel eraser'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('tool-eraser')));
    await tester.pumpAndSettle();
    expect(find.text('Part eraser'), findsOneWidget);
    expect(find.text('Lasso eraser'), findsOneWidget);
    await tester.tap(find.text('Pixel eraser'));
    await tester.pumpAndSettle();
    expect(find.text('Pixel eraser'), findsNothing, reason: 'the panel closes');
    await tester.tap(find.byKey(const ValueKey('tool-eraser')));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.byKey(const ValueKey('eraser-mode-pixel'))),
      isSemantics(isSelected: true),
    );
  });

  testWidgets('the ruler button opens the geometry tools (no "later beta")', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('tool-ruler')));
    await tester.pump();
    expect(find.byKey(const ValueKey('panel-ruler')), findsOneWidget);
    expect(find.textContaining('later beta'), findsNothing);
  });

  testWidgets('autosaves shortly after drawing', (tester) async {
    final store = await pumpApp(tester);
    await drawLine(tester);
    expect(store.saves, 0);
    await tester.pump(const Duration(milliseconds: 1200));
    expect(store.saves, 1);
    final pages = store.saved!['pages'] as List;
    expect((pages.single as Map)['items'], hasLength(1));
  });

  testWidgets('opens the saved board where it was left (a 0.2.0 file)', (
    tester,
  ) async {
    final saved = MemoryBoardStore({
      'format': 'boarded-board',
      'version': 1,
      'pageIndex': 1,
      'pages': [
        {
          'view': {'scale': 1, 'x': 0, 'y': 0},
          'strokes': [],
        },
        {
          'view': {'scale': 1.5, 'x': 0, 'y': 0},
          'strokes': [
            {
              'kind': 'pen',
              'color': '#FF000000',
              'width': 3,
              'points': [1, 1, 50, 50],
            },
          ],
        },
      ],
    });
    await pumpApp(tester, store: saved);
    await tester.pump();
    expect(find.text('2 / 2'), findsOneWidget);
    expect(find.text('150%'), findsOneWidget);
    expect(enabled(tester, 'undo'), isFalse, reason: 'history starts fresh');
  });

  testWidgets('a board from a newer version is set aside, not overwritten', (
    tester,
  ) async {
    final saved = MemoryBoardStore({
      'format': 'boarded-board',
      'version': 99,
      'pages': [],
    });
    await pumpApp(tester, store: saved);
    await tester.pump();
    expect(saved.setAsideCount, 1);
    expect(find.text('1 / 1'), findsOneWidget);
  });

  testWidgets(
    'a board that cannot be read is moved aside before anything is saved',
    (tester) async {
      final store = BrokenStore();
      await pumpApp(tester, store: store);
      await tester.pump();
      expect(store.setAsideCount, 1);
    },
  );

  testWidgets(
    'if the old board cannot even be moved aside, nothing overwrites it',
    (tester) async {
      final store = BrokenStore(canSetAside: false);
      await pumpApp(tester, store: store);
      await tester.pump();
      expect(
        find.textContaining('could not open its saved board'),
        findsOneWidget,
      );
      await drawLine(tester);
      await tester.pump(const Duration(seconds: 2));
      expect(store.saves, 0);
    },
  );

  testWidgets('the speed meter turns on, and stays on next time', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final settings = MemorySettingsStore();
    bool overlayOn() => tester
        .widget<MaterialApp>(find.byType(MaterialApp))
        .showPerformanceOverlay;

    await tester.pumpWidget(
      BoardedApp(store: MemoryBoardStore(), settings: settings),
    );
    await tester.pump();
    expect(overlayOn(), isFalse);
    await tester.tap(find.byKey(const ValueKey('actions-handle')));
    await tester.pumpAndSettle();
    expect(find.text('Show speed'), findsOneWidget);
    expect(find.text('Frame times, to check for lag'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('action-show-speed')));
    await tester.pumpAndSettle();
    expect(overlayOn(), isTrue);
    expect(settings.values['showSpeed'], isTrue);

    // Next time the app starts, it is still on.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      BoardedApp(store: MemoryBoardStore(), settings: settings),
    );
    await tester.pump();
    expect(overlayOn(), isTrue);
    // And it can be turned off again.
    await tester.tap(find.byKey(const ValueKey('actions-handle')));
    await tester.pumpAndSettle();
    expect(find.text('Hide speed'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('action-show-speed')));
    await tester.pumpAndSettle();
    expect(overlayOn(), isFalse);
    expect(settings.values['showSpeed'], isFalse);
  });

  testWidgets('delete everything asks first, and undo brings it back', (
    tester,
  ) async {
    await pumpApp(tester);
    expect(enabled(tester, 'clear-all'), isFalse, reason: 'empty page');
    await drawLine(tester);
    await drawLine(tester, y: 400);
    expect(enabled(tester, 'clear-all'), isTrue);

    await tester.tap(find.byKey(const ValueKey('clear-all')));
    await tester.pumpAndSettle();
    expect(find.text('Delete everything on this page?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('clear-all-cancel')));
    await tester.pumpAndSettle();
    expect(enabled(tester, 'clear-all'), isTrue, reason: 'Cancel keeps it');

    await tester.tap(find.byKey(const ValueKey('clear-all')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('clear-all-confirm')));
    await tester.pumpAndSettle();
    expect(enabled(tester, 'clear-all'), isFalse, reason: 'all gone');

    await tester.tap(find.byKey(const ValueKey('undo')));
    await tester.pump();
    expect(enabled(tester, 'clear-all'), isTrue, reason: 'one undo: both back');
    await tester.tap(find.byKey(const ValueKey('undo')));
    await tester.pump();
    expect(enabled(tester, 'clear-all'), isTrue, reason: 'still one line');
  });

  testWidgets('the toolbar: a hand under select; a bigger select arrow', (
    tester,
  ) async {
    await pumpApp(tester);
    final select = find.byKey(const ValueKey('tool-select'));
    final hand = find.byKey(const ValueKey('tool-hand'));
    expect(hand, findsOneWidget);
    expect(tester.getCenter(hand).dy, greaterThan(tester.getCenter(select).dy));
    final arrow = tester.getSize(
      find.descendant(of: select, matching: find.byType(SvgPicture)),
    );
    final palm = tester.getSize(
      find.descendant(of: hand, matching: find.byType(SvgPicture)),
    );
    expect(arrow.width, closeTo(palm.width * 1.2, 0.01));
  });

  testWidgets('pen and highlighter keep their colour when not chosen', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('tool-select')));
    await tester.pump();
    for (final tool in ['tool-pen', 'tool-marker']) {
      final picture = tester.widget<SvgPicture>(
        find.descendant(
          of: find.byKey(ValueKey(tool)),
          matching: find.byType(SvgPicture),
        ),
      );
      expect(
        (picture.bytesLoader as SvgAssetLoader).colorMapper,
        isNotNull,
        reason: '$tool is tinted while not chosen',
      );
    }
  });

  testWidgets('split screen icons: board on the right is the mirror image', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('actions-handle')));
    await tester.pumpAndSettle();
    Iterable<Transform> flips(String key) => tester.widgetList<Transform>(
      find.descendant(
        of: find.byKey(ValueKey(key)),
        matching: find.byType(Transform),
      ),
    );
    bool mirrored(String key) =>
        flips(key).any((t) => t.transform.storage[0] == -1);
    expect(mirrored('action-split-left'), isFalse);
    expect(mirrored('action-split-right'), isTrue);
  });
}
