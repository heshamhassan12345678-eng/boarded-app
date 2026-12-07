import 'package:boarded/drawing/drawing_surface.dart';
import 'package:boarded/drawing/page_content.dart';
import 'package:boarded/drawing/selection.dart';
import 'package:boarded/drawing/zoom_pan.dart';
import 'package:boarded/geometry/geometry_tool.dart';
import 'package:boarded/geometry/geometry_tools.dart';
import 'package:boarded/tools/tool.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// A drawing surface with geometry tools, filling an 800 x 600 screen at 100%.
class GeometryRig {
  final content = PageContent();
  final viewport = ZoomPan();
  final tools = ToolController();
  final geometry = GeometryTools(unitsPerCm: GeometryTools.boardUnitsPerCm);
  final selection = Selection();

  /// Puts [kind] on the page at [centre], turned by [angle] (radians).
  GeometryTool place(GeometryKind kind, Offset centre, {double angle = 0}) {
    geometry.toggle(kind, centre);
    final t = geometry.of(kind)!.copyWith(centre: centre, angle: angle);
    geometry.update(t);
    return t;
  }

  GeometryTool of(GeometryKind kind) => geometry.of(kind)!;

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Stack(
          children: [
            Positioned.fill(
              child: DrawingSurface(
                content: content,
                viewport: viewport,
                tools: tools,
                selection: selection,
                geometry: geometry,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
