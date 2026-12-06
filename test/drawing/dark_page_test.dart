import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:boarded/board/page_background.dart';
import 'package:boarded/drawing/drawing_surface.dart';
import 'package:boarded/drawing/items.dart';
import 'package:boarded/drawing/page_content.dart';
import 'package:boarded/drawing/zoom_pan.dart';
import 'package:boarded/tools/tool.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const black = Color(0xFF000000);
const shot = ValueKey('shot');

class Screen {
  Screen(this.bytes, this.width);
  final Uint8List bytes;
  final int width;

  double luminance(int x, int y) {
    final i = (y * width + x) * 4;
    return Color.fromARGB(
      255,
      bytes[i],
      bytes[i + 1],
      bytes[i + 2],
    ).computeLuminance();
  }

  /// The lightest pixel in the box from ([x0], [y0]) to ([x1], [y1]).
  double lightestIn(int x0, int y0, int x1, int y1) {
    var light = 0.0;
    for (var y = y0; y <= y1; y++) {
      final (l, _) = range(y, x0, x1);
      if (l > light) light = l;
    }
    return light;
  }

  /// The lightest and darkest pixels on the row [y] from [x0] to [x1].
  (double, double) range(int y, int x0, int x1) {
    var light = 0.0, dark = 1.0;
    for (var x = x0; x <= x1; x++) {
      final l = luminance(x, y);
      if (l > light) light = l;
      if (l < dark) dark = l;
    }
    return (light, dark);
  }
}

Future<ToolController> pumpPage(
  WidgetTester tester,
  Color colour, {
  PageContent? content,
}) async {
  tester.view.physicalSize = const Size(800, 600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final tools = ToolController();
  final page = PageBackgroundNotifier(PageBackground(colour: colour));
  addTearDown(page.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: RepaintBoundary(
        key: shot,
        child: DrawingSurface(
          content: content ?? PageContent(),
          viewport: ZoomPan(),
          tools: tools,
          background: page,
        ),
      ),
    ),
  );
  return tools;
}

Future<Screen> capture(WidgetTester tester) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(shot));
  final screen = await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final width = image.width;
    image.dispose();
    return Screen(data!.buffer.asUint8List(), width);
  });
  return screen!;
}

void main() {
  testWidgets('the eraser ring shows on a black page and on a white one', (
    tester,
  ) async {
    for (final (colour, light) in [
      (black, true),
      (const Color(0xFFFFFFFF), false),
    ]) {
      final tools = await pumpPage(tester, colour);
      tools
        ..choose(Tool.eraser)
        ..eraserMode = EraserMode.pixel;
      final g = await tester.startGesture(const Offset(400, 300));
      await g.moveTo(const Offset(401, 300));
      await tester.pump();
      final s = await capture(tester);
      // The ring is 28 px across: its edge is 14 px from the middle.
      final (lightest, darkest) = s.range(300, 408, 420);
      if (light) {
        expect(lightest, greaterThan(0.5), reason: 'a light edge on black');
      } else {
        expect(darkest, lessThan(0.5), reason: 'a dark edge on white');
      }
      await g.up();
      await tester.pump();
    }
  });

  testWidgets('the lasso shows on a black page', (tester) async {
    final tools = await pumpPage(tester, black);
    tools
      ..choose(Tool.eraser)
      ..eraserMode = EraserMode.lasso;
    final g = await tester.startGesture(const Offset(200, 300));
    for (final p in const [
      Offset(400, 300),
      Offset(400, 400),
      Offset(200, 400),
    ]) {
      await g.moveTo(p);
    }
    await tester.pump();
    final s = await capture(tester);
    expect(
      s.lightestIn(290, 295, 310, 305),
      greaterThan(0.5),
      reason: 'the top edge of the loop',
    );
    await g.up();
  });

  testWidgets('the selection box shows on a black page', (tester) async {
    final tools = await pumpPage(tester, black);
    tools.choose(Tool.select);
    final g = await tester.startGesture(const Offset(200, 200));
    await g.moveTo(const Offset(300, 250));
    await g.moveTo(const Offset(400, 300));
    await tester.pump();
    final s = await capture(tester);
    expect(
      s.lightestIn(290, 195, 310, 205),
      greaterThan(0.5),
      reason: 'the top edge of the box',
    );
    await g.up();
  });

  testWidgets('the selection frame shows on a black page', (tester) async {
    final content = PageContent([
      Stroke(
        kind: StrokeKind.pen,
        color: const Color(0xFF444444),
        width: 4,
        points: const [Offset(300, 300), Offset(500, 300)],
      ),
    ]);
    final tools = await pumpPage(tester, black, content: content);
    tools.choose(Tool.select);
    await tester.tapAt(const Offset(400, 300));
    await tester.pump();
    final s = await capture(tester);
    // The frame's bottom edge (its top has the Duplicate / Delete bar over it).
    // The frame is 6 px around the line, so its bottom is at 308.
    final lightest = s.lightestIn(340, 304, 360, 314);
    expect(lightest, greaterThan(0.5));
  });
}
