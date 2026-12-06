import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui' show Offset, Size;

import 'package:boarded/drawing/ink_chunks.dart';
import 'package:boarded/drawing/ink_snapshot.dart';
import 'package:boarded/drawing/item_painter.dart';
import 'package:boarded/drawing/items.dart';
import 'package:boarded/drawing/zoom_pan.dart';
import 'package:flutter_test/flutter_test.dart';

const size = Size(320, 240);

List<BoardItem> scribbles(int n, {int seed = 3}) {
  final r = math.Random(seed);
  return [
    for (var i = 0; i < n; i++)
      Stroke(
        kind: i.isEven ? StrokeKind.pen : StrokeKind.highlighter,
        color: i.isEven
            ? const ui.Color(0xFF1A237E)
            : const ui.Color(0x67F2FD16),
        width: i.isEven ? 3 : 16,
        points: [
          for (
            var k = 0, x = r.nextDouble() * 600, y = r.nextDouble() * 500;
            k < 30;
            k++
          )
            Offset(x + k * 4, y + 20 * math.sin(k / 4 + i)),
        ],
      ),
  ];
}

class Rig {
  Rig(this.items) : chunks = InkChunks()..update(items);

  List<BoardItem> items;
  final InkChunks chunks;
  final snapshot = InkSnapshot();

  void setItems(List<BoardItem> next) {
    items = next;
    chunks.update(next);
    snapshot.contentChanged(next);
  }

  /// One frame of the ink layer, through the snapshot.
  Future<Uint8List> frame(ZoomPan view) => _render(
    (c) => snapshot.paint(
      c,
      size,
      view: view,
      dpr: 1,
      items: items,
      drawInk: chunks.paint,
      drawItem: (c, item) => paintItem(c, item),
    ),
  );

  /// The same frame drawn directly, as the reference.
  Future<Uint8List> direct(ZoomPan view) => _render((c) {
    c
      ..save()
      ..translate(view.offset.dx, view.offset.dy)
      ..scale(view.scale);
    for (final item in items) {
      paintItem(c, item);
    }
    c.restore();
  });

  void dispose() {
    snapshot.dispose();
    chunks.dispose();
  }
}

Future<Uint8List> _render(void Function(ui.Canvas) draw) async {
  final recorder = ui.PictureRecorder();
  draw(ui.Canvas(recorder));
  final image = await recorder.endRecording().toImage(
    size.width.toInt(),
    size.height.toInt(),
  );
  final data = (await image.toByteData())!;
  image.dispose();
  return data.buffer.asUint8List();
}

/// The share of painted pixels that differ by more than [by].
double differing(Uint8List a, Uint8List b, {int by = 40}) {
  var differ = 0, painted = 0;
  for (var i = 0; i < a.length; i += 4) {
    if (a[i + 3] == 0 && b[i + 3] == 0) continue;
    painted++;
    for (var c = 0; c < 4; c++) {
      if ((a[i + c] - b[i + c]).abs() > by) {
        differ++;
        break;
      }
    }
  }
  return painted == 0 ? 1 : differ / painted;
}

void main() {
  test('settled, the snapshot looks exactly like drawing the ink', () async {
    final rig = Rig(scribbles(60));
    final view = ZoomPan(scale: 0.8, offset: const Offset(-40, -30));
    final a = await rig.frame(view), b = await rig.direct(view);
    expect(differing(a, b), lessThanOrEqualTo(0.002));
    expect(rig.snapshot.taken, 1);
    rig.dispose();
  });

  test('moving shows the same picture, without drawing it again', () async {
    final rig = Rig(scribbles(60));
    final view = ZoomPan(scale: 0.8, offset: const Offset(-40, -30));
    await rig.frame(view);
    view.panBy(const Offset(10, -7));
    rig.snapshot.viewChanged();
    expect(rig.snapshot.moving, isTrue);
    final a = await rig.frame(view), b = await rig.direct(view);
    expect(differing(a, b), lessThanOrEqualTo(0.02));
    expect(rig.snapshot.taken, 1, reason: 'the old snapshot was moved');
    rig.dispose();
  });

  test('settles sharp after 150 ms', () async {
    final rig = Rig(scribbles(20));
    var repaints = 0;
    rig.snapshot.addListener(() => repaints++);
    rig.snapshot.viewChanged();
    expect(rig.snapshot.moving, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 220));
    expect(rig.snapshot.moving, isFalse);
    expect(repaints, 1, reason: 'one repaint to draw it sharp');
    rig.dispose();
  });

  test('zooming out past the snapshot takes a new one', () async {
    final rig = Rig(scribbles(60));
    final view = ZoomPan(scale: 1, offset: Offset.zero);
    await rig.frame(view);
    view.panBy(const Offset(30, 20)); // inside the margin
    rig.snapshot.viewChanged();
    await rig.frame(view);
    expect(rig.snapshot.taken, 1);
    view.zoomAt(const Offset(160, 120), 0.4);
    rig.snapshot.viewChanged();
    final a = await rig.frame(view), b = await rig.direct(view);
    expect(rig.snapshot.taken, 2);
    expect(differing(a, b), lessThanOrEqualTo(0.02));
    rig.dispose();
  });

  test(
    'a new line is drawn on top of the snapshot, without a new one',
    () async {
      final rig = Rig(scribbles(60));
      final view = ZoomPan(scale: 0.8, offset: const Offset(-40, -30));
      await rig.frame(view);
      rig.setItems([
        ...rig.items,
        Stroke(
          kind: StrokeKind.pen,
          color: const ui.Color(0xFFFF0000),
          width: 6,
          points: const [Offset(100, 100), Offset(300, 200)],
        ),
      ]);
      final a = await rig.frame(view), b = await rig.direct(view);
      expect(rig.snapshot.taken, 1);
      expect(differing(a, b), lessThanOrEqualTo(0.002));
      rig.dispose();
    },
  );

  test(
    'while erasing the ink is drawn directly, then snapped once settled',
    () async {
      final rig = Rig(scribbles(60));
      final view = ZoomPan(scale: 0.8, offset: const Offset(-40, -30));
      await rig.frame(view);
      rig.setItems(rig.items.sublist(1)); // the first line rubbed out
      final a = await rig.frame(view), b = await rig.direct(view);
      expect(differing(a, b), lessThanOrEqualTo(0.002));
      expect(rig.snapshot.taken, 1, reason: 'no snapshot while still erasing');
      await Future<void>.delayed(const Duration(milliseconds: 220));
      await rig.frame(view);
      expect(rig.snapshot.taken, 2);
      rig.dispose();
    },
  );

  test('a screen too big for one picture is drawn directly', () async {
    final snapshot = InkSnapshot(maxSide: 200);
    final items = scribbles(10);
    final chunks = InkChunks()..update(items);
    await _render(
      (c) => snapshot.paint(
        c,
        size,
        view: ZoomPan(),
        dpr: 1,
        items: items,
        drawInk: chunks.paint,
        drawItem: (c, item) => paintItem(c, item),
      ),
    );
    expect(snapshot.taken, 0);
    snapshot.dispose();
    chunks.dispose();
  });
}
