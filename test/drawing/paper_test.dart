import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:boarded/board/page_background.dart';
import 'package:boarded/drawing/paper.dart';
import 'package:flutter_test/flutter_test.dart';

const side = 200;
const black = ui.Color(0xFF000000);
const navy = ui.Color(0xFF1B2B48);

/// A 200×200 picture of [bg]: the page from [from] at [scale] screen px per unit.
class Shot {
  Shot(this.bytes);
  final Uint8List bytes;

  /// How dark the pixel is on a white page: 0 = page, 255 = black line.
  int ink(int x, int y) => 255 - bytes[(y * side + x) * 4];

  ui.Color colour(int x, int y) {
    final i = (y * side + x) * 4;
    return ui.Color.fromARGB(
      bytes[i + 3],
      bytes[i],
      bytes[i + 1],
      bytes[i + 2],
    );
  }

  int get maxInk {
    var most = 0;
    for (var y = 0; y < side; y++) {
      for (var x = 0; x < side; x++) {
        most = math.max(most, ink(x, y));
      }
    }
    return most;
  }
}

Future<Shot> shot(
  PageBackground bg, {
  double scale = 1,
  ui.Offset from = ui.Offset.zero,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)
    ..scale(scale)
    ..translate(-from.dx, -from.dy);
  final visible = ui.Rect.fromLTWH(
    from.dx,
    from.dy,
    side / scale,
    side / scale,
  );
  paintPaper(canvas, visible, scale, bg);
  final image = recorder.endRecording().toImageSync(side, side);
  final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  image.dispose();
  return Shot(data.buffer.asUint8List());
}

PageBackground blackLines(PaperStyle style) =>
    PageBackground(style: style, lineColour: black);

void main() {
  test(
    'a default page draws nothing: the app\'s own white shows through',
    () async {
      Future<int> alphaAt(PageBackground bg) async {
        final page = PageBackgroundNotifier(bg);
        final recorder = ui.PictureRecorder();
        page.paint(
          ui.Canvas(recorder),
          const ui.Rect.fromLTWH(0, 0, 8, 8),
          1,
          1,
        );
        page.dispose();
        final image = recorder.endRecording().toImageSync(8, 8);
        final data = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        image.dispose();
        return data.getUint8(4 * 9 + 3);
      }

      expect(await alphaAt(const PageBackground()), 0, reason: 'nothing drawn');
      expect(
        await alphaAt(const PageBackground(colour: ui.Color(0xFFFAF3E0))),
        255,
      );
      expect(
        await alphaAt(const PageBackground(style: PaperStyle.plain, size: 80)),
        0,
        reason: 'a size alone changes nothing on a plain page',
      );
    },
  );

  test('plain: the page colour everywhere', () async {
    final s = await shot(const PageBackground(colour: navy));
    for (var y = 0; y < side; y += 7) {
      for (var x = 0; x < side; x += 7) {
        expect(s.colour(x, y), navy, reason: '($x, $y)');
      }
    }
    expect((await shot(const PageBackground())).maxInk, 0);
  });

  test('lines: across the page every 40 units, nothing up and down', () async {
    final s = await shot(blackLines(PaperStyle.lines));
    for (final y in [40, 80, 120, 160]) {
      expect(s.ink(100, y), greaterThan(200), reason: 'line at $y');
    }
    expect(s.ink(100, 60), 0);
    expect(s.ink(40, 20), 0, reason: 'no lines up and down');
    expect(s.ink(100, 39), 0, reason: 'a crisp line, one pixel high');
  });

  test('squares: lines both ways', () async {
    final s = await shot(blackLines(PaperStyle.squares));
    expect(s.ink(100, 40), greaterThan(200));
    expect(s.ink(40, 100), greaterThan(200));
    expect(s.ink(60, 60), 0);
  });

  test('dots: where squares would cross, nothing between', () async {
    final s = await shot(blackLines(PaperStyle.dots));
    expect(s.ink(40, 40), greaterThan(150));
    expect(s.ink(80, 120), greaterThan(150));
    expect(s.ink(60, 40), 0);
    expect(s.ink(50, 40), 0);
    expect(s.ink(40, 60), 0);
  });

  test('graph paper: strong lines every 40, light ones every 8', () async {
    final s = await shot(blackLines(PaperStyle.graph));
    expect(s.ink(40, 100), greaterThan(200));
    expect(s.ink(100, 80), greaterThan(200));
    expect(s.ink(48, 100), inInclusiveRange(40, 200), reason: 'light line');
    expect(s.ink(100, 56), inInclusiveRange(40, 200), reason: 'light line');
    expect(s.ink(44, 100), 0, reason: 'between the light lines');
  });

  test('handwriting: groups of four lines with a gap between groups', () async {
    final s = await shot(blackLines(PaperStyle.handwriting));
    // The first group: 0, 40, 80 (the base line, thicker), 120; then a gap to 200.
    expect(s.ink(100, 40), greaterThan(200), reason: 'middle line');
    expect(s.ink(100, 79), greaterThan(200), reason: 'base line, two pixels');
    expect(s.ink(100, 80), greaterThan(200), reason: 'base line, two pixels');
    expect(s.ink(100, 39), 0, reason: 'the middle line is thinner');
    expect(
      s.ink(100, 120),
      inInclusiveRange(80, 200),
      reason: 'outer: lighter',
    );
    expect(s.ink(100, 0), inInclusiveRange(80, 200), reason: 'outer: lighter');
    for (final y in [20, 60, 100, 140, 160, 180, 199]) {
      expect(s.ink(100, y), 0, reason: 'nothing at $y');
    }
    expect(s.ink(60, 100), 0, reason: 'no lines up and down');
  });

  test('isometric: upright lines and lines at 30 degrees', () async {
    final s = await shot(blackLines(PaperStyle.isometric));
    final across = 40 * math.sqrt(3) / 2; // 34.64
    expect(s.ink(across.floor(), 40), greaterThan(200), reason: 'upright');
    expect(s.ink(across.floor() + 3, 40), 0);
    // The 30° line through (0, 40) is at y = 45.77 when x = 10.
    expect(s.ink(10, 45), greaterThan(100), reason: '30° line');
    // The middle of a triangle is empty.
    expect(s.ink(11, 20), 0);
  });

  test('lines closer than 4 px are not drawn; 4 to 8 px fade in', () async {
    final far = await shot(blackLines(PaperStyle.squares), scale: 0.09);
    expect(far.maxInk, 0, reason: 'squares 3.6 px apart are skipped');
    final faint = await shot(blackLines(PaperStyle.squares), scale: 0.15);
    expect(faint.maxInk, inInclusiveRange(60, 200), reason: '6 px: faded');
    final full = await shot(blackLines(PaperStyle.squares));
    expect(full.maxInk, greaterThan(240));
  });

  test('the paper is fixed to the page: it moves with it', () async {
    final s = await shot(
      blackLines(PaperStyle.lines),
      from: const ui.Offset(0, 20),
    );
    expect(s.ink(100, 20), greaterThan(200), reason: 'line 40 is 20 px down');
    expect(s.ink(100, 40), 0);
    final zoomed = await shot(blackLines(PaperStyle.lines), scale: 2);
    expect(zoomed.ink(100, 80), greaterThan(200), reason: 'line 40 at 200%');
    expect(zoomed.ink(100, 40), 0);
  });

  test('lines follow the page colour unless chosen', () async {
    final s = await shot(
      const PageBackground(colour: navy, style: PaperStyle.lines),
    );
    final line = s.colour(100, 40), page = s.colour(100, 60);
    expect(page, navy);
    expect(line.r, greaterThan(page.r), reason: 'faint white over navy');
  });
}
