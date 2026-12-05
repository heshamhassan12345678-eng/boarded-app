import 'dart:convert';

import 'package:boarded/app.dart';
import 'package:boarded/drawing/image_library.dart';
import 'package:boarded/more/dice_window.dart';
import 'package:boarded/more/insert_image.dart';
import 'package:boarded/storage/board_store.dart';
import 'package:boarded/storage/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// A 1 x 1 red PNG.
final redPixel = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFBQIAX8jx0gAAAABJRU5ErkJggg==',
);

class Rig {
  final store = MemoryBoardStore();
  final settings = MemorySettingsStore();
  final images = ImageLibrary(null);
  PickedImage? picked;
}

Future<Rig> pumpApp(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final rig = Rig();
  await tester.pumpWidget(
    BoardedApp(
      store: rig.store,
      settings: rig.settings,
      images: rig.images,
      pickImage: () async => rig.picked,
    ),
  );
  await tester.pump();
  return rig;
}

Future<void> openMore(WidgetTester tester, String name) async {
  await tester.tap(find.byKey(const ValueKey('tool-more')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey('more-$name')));
  await tester.pump();
}

Future<void> press(WidgetTester tester, List<String> keys) async {
  for (final k in keys) {
    await tester.tap(find.byKey(ValueKey('calc-$k')));
    await tester.pump();
  }
}

String textOf(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(ValueKey(key))).data!;

Future<List<Map<String, dynamic>>> savedItems(
  WidgetTester tester,
  MemoryBoardStore store,
) async {
  await tester.pump(const Duration(milliseconds: 1200));
  final page = (store.saved!['pages'] as List).first as Map;
  return [
    for (final i in page['items'] as List) Map<String, dynamic>.from(i as Map),
  ];
}

void main() {
  testWidgets('the calculator works out what is typed on its keys', (
    tester,
  ) async {
    await pumpApp(tester);
    await openMore(tester, 'calculator');
    expect(find.byKey(const ValueKey('window-calculator')), findsOneWidget);
    expect(find.byKey(const ValueKey('panel-more')), findsNothing);
    await press(tester, ['2', '+', '3', '×', '4', '=']);
    expect(textOf(tester, 'calc-result'), '14');
    // A new digit after an answer starts a new sum; an operator continues it.
    await press(tester, ['×', '2', '=']);
    expect(textOf(tester, 'calc-result'), '28');
    await press(tester, ['5', '!', '=']);
    expect(textOf(tester, 'calc-result'), '120');
  });

  testWidgets('the calculator does trigonometry in degrees or radians', (
    tester,
  ) async {
    await pumpApp(tester);
    await openMore(tester, 'calculator');
    await press(tester, ['sin', '3', '0', ')', '=']);
    expect(textOf(tester, 'calc-result'), '0.5');
    await press(tester, ['DEG', 'AC', 'sin', 'π', '÷', '2', ')', '=']);
    expect(textOf(tester, 'calc-result'), '1');
    await press(tester, ['AC', '5', '÷', '0', '=']);
    expect(textOf(tester, 'calc-result'), "Can't divide by 0");
  });

  testWidgets('windows close with ×, move by their title bar, open once', (
    tester,
  ) async {
    await pumpApp(tester);
    await openMore(tester, 'calculator');
    await openMore(tester, 'calculator');
    final window = find.byKey(const ValueKey('window-calculator'));
    expect(window, findsOneWidget);
    final before = tester.getTopLeft(window);
    await tester.drag(
      find.byKey(const ValueKey('window-drag-calculator')),
      const Offset(150, 60),
    );
    await tester.pump();
    expect(tester.getTopLeft(window) - before, const Offset(150, 60));
    await tester.tap(find.byKey(const ValueKey('window-close-calculator')));
    await tester.pump();
    expect(window, findsNothing);
  });

  testWidgets('the timer counts down and says when time is up', (tester) async {
    await pumpApp(tester);
    await openMore(tester, 'timer');
    await tester.tap(find.byKey(const ValueKey('timer-preset-1')));
    await tester.pump();
    expect(textOf(tester, 'timer-time'), '01:00');
    await tester.tap(find.byKey(const ValueKey('timer-start')));
    await tester.pump(const Duration(seconds: 30));
    expect(textOf(tester, 'timer-time'), '00:30');
    expect(find.byKey(const ValueKey('timer-done')), findsNothing);
    await tester.pump(const Duration(seconds: 31));
    expect(textOf(tester, 'timer-time'), '00:00');
    expect(find.byKey(const ValueKey('timer-done')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('timer-reset')));
    await tester.pump();
    expect(textOf(tester, 'timer-time'), '01:00');
  });

  testWidgets('the stopwatch runs, pauses and resets', (tester) async {
    await pumpApp(tester);
    await openMore(tester, 'stopwatch');
    await tester.tap(find.byKey(const ValueKey('stopwatch-start')));
    await tester.pump(const Duration(milliseconds: 3250));
    expect(textOf(tester, 'stopwatch-time'), '00:03.2');
    await tester.tap(find.byKey(const ValueKey('stopwatch-start'))); // pause
    await tester.pump(const Duration(seconds: 5));
    expect(textOf(tester, 'stopwatch-time'), '00:03.2');
    await tester.tap(find.byKey(const ValueKey('stopwatch-reset')));
    await tester.pump();
    expect(textOf(tester, 'stopwatch-time'), '00:00.0');
  });

  testWidgets('a sticky note goes in the middle of the board, ready to type', (
    tester,
  ) async {
    final rig = await pumpApp(tester);
    await openMore(tester, 'note');
    await tester.pump();
    expect(find.byKey(const ValueKey('text-editor')), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('text-editor')),
      'Homework: page 12',
    );
    await tester.tapAt(const Offset(1100, 100));
    await tester.pump();
    final note = (await savedItems(tester, rig.store)).single;
    expect(note['type'], 'note');
    expect(note['text'], 'Homework: page 12');
    final rect = (note['rect'] as List).cast<num>();
    final centre = Offset(
      (rect[0] + rect[2] / 2).toDouble(),
      (rect[1] + rect[3] / 2).toDouble(),
    );
    expect((centre - const Offset(640, 400)).distance, lessThan(2));
  });

  testWidgets('insert image puts the picture on the board, selected', (
    tester,
  ) async {
    final rig = await pumpApp(tester)
      ..picked = (bytes: redPixel, name: 'dot.png');
    await openMore(tester, 'image');
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
    }
    final item = (await savedItems(tester, rig.store)).single;
    expect(item['type'], 'image');
    expect(item['image'] as String, endsWith('.png'));
    expect(find.byKey(const ValueKey('select-delete')), findsOneWidget);
  });

  testWidgets('choosing no picture changes nothing', (tester) async {
    final rig = await pumpApp(tester);
    await openMore(tester, 'image');
    await tester.pump(const Duration(milliseconds: 1200));
    expect(rig.store.saves, 0);
  });

  testWidgets(
    'the name picker keeps the class list and picks without repeats',
    (tester) async {
      final rig = await pumpApp(tester);
      await openMore(tester, 'picker');
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('picker-names')),
        'Ali\n  Bea \n\nCem\n',
      );
      await tester.tap(find.byKey(const ValueKey('picker-save')));
      await tester.pump();
      expect(rig.settings.values['classList'], ['Ali', 'Bea', 'Cem']);
      final picked = <String>{};
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byKey(const ValueKey('picker-pick')));
        await tester.pump(const Duration(seconds: 1));
        picked.add(textOf(tester, 'picker-result'));
      }
      expect(picked, {'Ali', 'Bea', 'Cem'});
    },
  );

  testWidgets('the name picker opens with the saved class list', (
    tester,
  ) async {
    final rig = await pumpApp(tester);
    rig.settings.values = {
      'classList': ['Dina', 'Eli'],
    };
    await openMore(tester, 'picker');
    await tester.pump();
    expect(find.byKey(const ValueKey('picker-names')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('picker-pick')));
    await tester.pump(const Duration(seconds: 1));
    expect(['Dina', 'Eli'], contains(textOf(tester, 'picker-result')));
  });

  testWidgets('dice: roll one to three, with the total', (tester) async {
    await pumpApp(tester);
    await openMore(tester, 'dice');
    await tester.tap(find.byKey(const ValueKey('dice-count-3')));
    await tester.tap(find.byKey(const ValueKey('dice-roll')));
    await tester.pump(const Duration(seconds: 1));
    final values = [
      for (var i = 0; i < 3; i++)
        tester.widget<DieFace>(find.byKey(ValueKey('dice-face-$i'))).value,
    ];
    expect(values.every((v) => v >= 1 && v <= 6), isTrue);
    expect(
      textOf(tester, 'dice-total'),
      'Total ${values.reduce((a, b) => a + b)}',
    );
  });
}
