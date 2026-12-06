import 'dart:math' as math;
import 'dart:ui';

import 'package:boarded/drawing/items.dart';

/// A full board, as a teacher might leave it after a lesson: [strokes] lines of
/// handwriting (pen with pressure) in rows, [highlights] highlighter marks over
/// them, and [cutShapes] shapes partly rubbed out by the pixel eraser.
/// The same [seed] always gives the same board.
List<BoardItem> bigBoard({
  int strokes = 3000,
  int highlights = 300,
  int cutShapes = 150,
  int seed = 1,
}) {
  final r = math.Random(seed);
  final items = <BoardItem>[];
  const rowHeight = 60.0, rowWidth = 4000.0;
  var x = 20.0, y = 40.0;
  for (var s = 0; s < strokes; s++) {
    final n = 40 + r.nextInt(80);
    final points = <Offset>[], pressures = <double>[];
    var px = x, py = y + r.nextDouble() * 20;
    final phase = r.nextDouble() * math.pi;
    for (var i = 0; i < n; i++) {
      px += 0.8 + r.nextDouble() * 1.2;
      py = y + 18 * math.sin(phase + i / 5) + r.nextDouble() * 2;
      points.add(Offset(px, py));
      pressures.add(0.35 + 0.4 * r.nextDouble());
    }
    items.add(
      Stroke(
        kind: StrokeKind.pen,
        color: const Color(0xFF1A1A1A),
        width: 3,
        points: points,
        pressures: pressures,
      ),
    );
    x = px + 12 + r.nextDouble() * 20;
    if (x > rowWidth - 200) {
      x = 20;
      y += rowHeight;
    }
  }
  final height = y + rowHeight;
  for (var h = 0; h < highlights; h++) {
    final hx = r.nextDouble() * (rowWidth - 400), hy = r.nextDouble() * height;
    items.add(
      Stroke(
        kind: StrokeKind.highlighter,
        color: const Color(0x67F2FD16),
        width: 20,
        points: [
          for (var i = 0; i < 60; i++) Offset(hx + i * 5, hy + r.nextDouble()),
        ],
      ),
    );
  }
  for (var c = 0; c < cutShapes; c++) {
    final a = Offset(
      r.nextDouble() * (rowWidth - 300),
      r.nextDouble() * (height - 200),
    );
    final b = a + Offset(120 + r.nextDouble() * 160, 80 + r.nextDouble() * 120);
    final track = [
      for (var i = 0; i < 20; i++)
        Offset.lerp(a, b, i / 19)! + Offset(r.nextDouble() * 8, 0),
    ];
    items.add(
      ShapeItem(
        kind: c.isEven ? ShapeKind.rectangle : ShapeKind.ellipse,
        a: a,
        b: b,
        color: const Color(0xFF1E88E5),
        width: 4,
        cuts: [Cut.track(track, 14)],
      ),
    );
  }
  return items;
}

/// The area [bigBoard] covers (for fitting it on screen).
Rect boardBounds(List<BoardItem> items) =>
    items.map((i) => i.bounds).reduce((a, b) => a.expandToInclude(b));

/// The median of [runs] timings of [body], in milliseconds, after 3 warm-up runs.
double timeIt(void Function() body, {int runs = 15}) {
  for (var i = 0; i < 3; i++) {
    body();
  }
  final times = <double>[];
  final watch = Stopwatch();
  for (var i = 0; i < runs; i++) {
    watch
      ..reset()
      ..start();
    body();
    watch.stop();
    times.add(watch.elapsedMicroseconds / 1000);
  }
  times.sort();
  return times[times.length ~/ 2];
}

/// Like [timeIt], for work that ends in the engine (rasterising).
Future<double> timeItAsync(
  Future<void> Function() body, {
  int runs = 15,
}) async {
  for (var i = 0; i < 3; i++) {
    await body();
  }
  final times = <double>[];
  final watch = Stopwatch();
  for (var i = 0; i < runs; i++) {
    watch
      ..reset()
      ..start();
    await body();
    watch.stop();
    times.add(watch.elapsedMicroseconds / 1000);
  }
  times.sort();
  return times[times.length ~/ 2];
}
