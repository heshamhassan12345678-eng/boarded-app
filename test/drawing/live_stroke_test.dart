import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:boarded/drawing/items.dart';
import 'package:boarded/drawing/live_stroke.dart';
import 'package:boarded/drawing/stroke_painter.dart';
import 'package:flutter_test/flutter_test.dart';

const w = 400, h = 300;

Future<Uint8List> render(void Function(ui.Canvas canvas) draw) async {
  final recorder = ui.PictureRecorder();
  draw(ui.Canvas(recorder));
  final image = recorder.endRecording().toImageSync(w, h);
  final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  image.dispose();
  return bytes.buffer.asUint8List();
}

/// How many painted pixels differ by more than [by] in any channel.
(int differ, int painted, int worst) compare(Uint8List a, Uint8List b, int by) {
  var differ = 0, painted = 0, worst = 0;
  for (var i = 0; i < a.length; i += 4) {
    if (a[i + 3] == 0 && b[i + 3] == 0) continue;
    painted++;
    var d = 0;
    for (var c = 0; c < 4; c++) {
      d = math.max(d, (a[i + c] - b[i + c]).abs());
    }
    worst = math.max(worst, d);
    if (d > by) differ++;
  }
  return (differ, painted, worst);
}

/// A wandering 400-point line, like handwriting, with changing pressure.
(List<Offset>, List<double>) wobblyLine(int seed) {
  final r = math.Random(seed);
  final points = <Offset>[], pressures = <double>[];
  var y = 150.0, p = 0.5;
  for (var i = 0; i < 400; i++) {
    y += (r.nextDouble() - 0.5) * 3 + 2 * math.sin(i / 9);
    p = (p + (r.nextDouble() - 0.5) * 0.08).clamp(0.1, 0.95);
    points.add(Offset(20 + i * 0.9, y.clamp(20, 280)));
    pressures.add(p);
  }
  return (points, pressures);
}

LiveStroke liveOf(
  StrokeKind kind,
  ui.Color color,
  double width,
  List<Offset> points,
  List<double>? pressures,
) {
  final live = LiveStroke(
    kind: kind,
    color: color,
    width: width,
    withPressure: pressures != null,
  );
  for (var i = 0; i < points.length; i++) {
    live.add(points[i], pressures?[i] ?? 0.5);
  }
  return live;
}

void main() {
  final cases = <String, (StrokeKind, ui.Color, double, bool)>{
    'pen with pressure': (StrokeKind.pen, const ui.Color(0xFF1A237E), 4, true),
    'pen, even width': (StrokeKind.pen, const ui.Color(0xFF1A237E), 4, false),
    'see-through pen with pressure': (
      StrokeKind.pen,
      const ui.Color(0x801A237E),
      4,
      true,
    ),
    'highlighter': (
      StrokeKind.highlighter,
      const ui.Color(0x67F2FD16),
      20,
      false,
    ),
  };

  for (final MapEntry(key: name, value: (kind, color, width, pressure))
      in cases.entries) {
    test('live line looks like the finished line: $name', () async {
      for (final seed in [1, 2, 3]) {
        final (points, pressures) = wobblyLine(seed);
        final finished = Stroke(
          kind: kind,
          color: color,
          width: width,
          points: points,
          pressures: pressure ? pressures : null,
        );
        final live = liveOf(
          kind,
          color,
          width,
          points,
          pressure ? pressures : null,
        );
        final a = await render((c) => paintStroke(c, finished));
        final b = await render(live.paint);
        final (differ, painted, worst) = compare(a, b, 40);
        expect(painted, greaterThan(2000), reason: 'the line is drawn');
        expect(
          differ / painted,
          lessThanOrEqualTo(0.01),
          reason: '$name seed $seed: $differ of $painted pixels, worst $worst',
        );
      }
    });
  }

  test('no dark joints in see-through lines', () async {
    final points = [for (var i = 0; i < 600; i++) Offset(10 + i * 0.63, 150)];
    final live = liveOf(
      StrokeKind.highlighter,
      const ui.Color(0x67F2FD16),
      20,
      points,
      null,
    );
    final px = await render(live.paint);
    var low = 255, high = 0;
    for (var x = 30; x < 370; x++) {
      final a = px[(150 * w + x) * 4 + 3];
      low = math.min(low, a);
      high = math.max(high, a);
    }
    expect(high - low, lessThanOrEqualTo(3), reason: 'alpha $low..$high');
  });

  test('each move costs the same however long the line is', () {
    double perMove(int at) {
      final (points, pressures) = wobblyLine(7);
      final live = LiveStroke(
        kind: StrokeKind.pen,
        color: const ui.Color(0xFF000000),
        width: 3,
        withPressure: true,
      );
      for (var i = 0; i < at; i++) {
        live.add(points[i % 400] + Offset(0, i / 400), pressures[i % 400]);
      }
      final times = <int>[];
      final watch = Stopwatch();
      for (var i = 0; i < 60; i++) {
        watch
          ..reset()
          ..start();
        live.add(points[i % 400] + const Offset(0, 9), 0.5);
        final recorder = ui.PictureRecorder();
        live.paint(ui.Canvas(recorder));
        recorder.endRecording().dispose();
        watch.stop();
        times.add(watch.elapsedMicroseconds);
      }
      times.sort();
      return times[times.length ~/ 2].toDouble();
    }

    perMove(100); // warm up
    final short = perMove(100), long = perMove(2000);
    expect(long / short, lessThanOrEqualTo(3), reason: '$short µs vs $long µs');
  });
}
