import 'package:boarded/drawing/drawing_surface.dart';
import 'package:boarded/drawing/zoom_pan.dart';
import 'package:boarded/geometry/geometry_painter.dart';
import 'package:boarded/geometry/geometry_tool.dart';
import 'package:boarded/geometry/geometry_tools.dart';
import 'package:boarded/tools/tool.dart';
import 'package:boarded/tools/toolbar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../board_screen_test.dart' show pumpApp;

DrawingSurface surface(WidgetTester tester) =>
    tester.widget<DrawingSurface>(find.byType(DrawingSurface));

GeometryTools geometry(WidgetTester tester) => surface(tester).geometry!;

/// The middle of the visible board, in page coordinates.
Offset visibleMiddle(WidgetTester tester) {
  final box = tester.getRect(find.byType(DrawingSurface));
  return surface(tester).viewport.toPage(box.size.center(Offset.zero));
}

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

ToolController toolsOf(WidgetTester tester) =>
    tester.widget<Toolbar>(find.byType(Toolbar)).tools;

void main() {
  testWidgets('the ruler is a tool of its own: chosen, the pen is not', (
    tester,
  ) async {
    await pumpApp(tester);
    await tapKey(tester, 'tool-ruler');
    expect(find.byKey(const ValueKey('panel-ruler')), findsOneWidget);
    expect(toolsOf(tester).tool, Tool.ruler);
    expect(tester.widget<Toolbar>(find.byType(Toolbar)).openPanel, Tool.ruler);
    for (final kind in GeometryKind.values) {
      expect(find.byKey(ValueKey('geometry-${kind.name}')), findsOneWidget);
      expect(find.text(kind.label), findsOneWidget);
    }
    await tapKey(tester, 'tool-ruler');
    expect(find.byKey(const ValueKey('panel-ruler')), findsNothing);
    expect(toolsOf(tester).tool, Tool.ruler, reason: 'still the ruler');
    // The pen again: only the pen is chosen, the ruler's panel stays shut.
    await tapKey(tester, 'tool-pen');
    expect(toolsOf(tester).tool, Tool.pen);
    expect(tester.widget<Toolbar>(find.byType(Toolbar)).openPanel, isNull);
  });

  testWidgets('a tool is laid in the middle of the page, and taken away', (
    tester,
  ) async {
    await pumpApp(tester);
    await tapKey(tester, 'tool-ruler');
    await tapKey(tester, 'geometry-ruler');
    final ruler = geometry(tester).of(GeometryKind.ruler)!;
    expect((ruler.centre - visibleMiddle(tester)).distance, lessThan(1e-6));
    expect(ruler.angle, 0);

    // A second tool goes 1.5 cm right and down of the first.
    await tapKey(tester, 'geometry-protractor');
    final protractor = geometry(tester).of(GeometryKind.protractor)!;
    expect(
      protractor.centre - ruler.centre,
      const Offset(1.5, 1.5) * GeometryTools.boardUnitsPerCm,
    );

    // Tapped again in the panel: taken away.
    await tapKey(tester, 'geometry-ruler');
    expect(geometry(tester).of(GeometryKind.ruler), isNull);
    expect(geometry(tester).tools, hasLength(1));

    // The × on the tool takes it away too.
    final g = geometry(tester);
    final view = surface(tester).viewport;
    final at = closeButtonAt(
      g.of(GeometryKind.protractor)!,
      g.unitsPerCm,
      view,
    );
    final origin = tester.getTopLeft(find.byType(DrawingSurface));
    await tester.tapAt(origin + at);
    await tester.pumpAndSettle();
    expect(geometry(tester).tools, isEmpty);
  });

  testWidgets('a tool stays on the page it was put on', (tester) async {
    await pumpApp(tester);
    await tapKey(tester, 'tool-ruler');
    await tapKey(tester, 'geometry-ruler');
    final first = geometry(tester);
    expect(first.tools, hasLength(1));
    await tapKey(tester, 'page-next');
    expect(geometry(tester), isNot(same(first)));
    expect(geometry(tester).tools, isEmpty);
    await tapKey(tester, 'page-previous');
    expect(geometry(tester), same(first));
    expect(geometry(tester).of(GeometryKind.ruler), isNotNull);
  });

  testWidgets('nothing is drawn again while nothing moves', (tester) async {
    await pumpApp(tester);
    await tapKey(tester, 'tool-ruler');
    await tapKey(tester, 'geometry-ruler');
    await tapKey(tester, 'tool-ruler'); // close the panel
    final g = geometry(tester);
    final before = g.paints;
    expect(before, greaterThan(0));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(g.paints, before);
  });

  testWidgets('every tool can be drawn zoomed far out and far in', (
    tester,
  ) async {
    await pumpApp(tester);
    await tapKey(tester, 'tool-ruler');
    for (final kind in GeometryKind.values) {
      await tapKey(tester, 'geometry-${kind.name}');
    }
    final view = surface(tester).viewport;
    for (final scale in const [ZoomPan.minScale, ZoomPan.maxScale]) {
      final before = geometry(tester).paints;
      view.setView(scale, Offset.zero);
      await tester.pump();
      expect(geometry(tester).paints, greaterThan(before));
      expect(tester.takeException(), isNull);
    }
  });

  test('mm marks only where they are 3 px apart, else 5 mm, else 10 mm', () {
    expect(visibleTickStep(4), 1);
    expect(visibleTickStep(1.2), 5);
    expect(visibleTickStep(0.4), 10);
  });
}
