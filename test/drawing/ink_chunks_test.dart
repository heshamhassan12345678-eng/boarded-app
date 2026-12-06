import 'dart:ui' as ui;
import 'dart:ui' show Offset, Rect;

import 'package:boarded/drawing/ink_chunks.dart';
import 'package:boarded/drawing/items.dart';
import 'package:flutter_test/flutter_test.dart';

Stroke dash(double x, double y) => Stroke(
  kind: StrokeKind.pen,
  color: const ui.Color(0xFF000000),
  width: 2,
  points: [Offset(x, y), Offset(x + 6, y + 1), Offset(x + 12, y)],
);

/// [n] short lines, written in rows, the way a board fills up.
List<BoardItem> writing(int n, {double x0 = 0, double y0 = 0}) => [
  for (var i = 0; i < n; i++) dash(x0 + (i % 40) * 20, y0 + (i ~/ 40) * 20),
];

Future<ui.Color> pixelAt(InkChunks ink, Offset at, Rect visible) async {
  final recorder = ui.PictureRecorder();
  ink.paint(ui.Canvas(recorder), visible);
  final image = recorder.endRecording().toImageSync(
    visible.width.ceil(),
    visible.height.ceil(),
  );
  final data = (await image.toByteData(
    format: ui.ImageByteFormat.rawStraightRgba,
  ))!;
  final i = (at.dy.round() * image.width + at.dx.round()) * 4;
  return ui.Color.fromARGB(
    data.getUint8(i + 3),
    data.getUint8(i),
    data.getUint8(i + 1),
    data.getUint8(i + 2),
  );
}

void main() {
  test('adding a line re-records only the last chunk', () {
    final items = writing(2000);
    final ink = InkChunks()..update(items);
    expect(ink.recordedLastUpdate, greaterThan(5), reason: 'first time: all');
    ink.update([...items, dash(5, 900)]);
    expect(ink.recordedLastUpdate, 1);
    ink.dispose();
  });

  test('erasing in the middle re-records only nearby chunks', () {
    final items = writing(2000);
    final ink = InkChunks()..update(items);
    for (final gone in [3, 700, 1000, 1999]) {
      final after = [...items]..removeAt(gone);
      ink.update(after);
      expect(ink.recordedLastUpdate, lessThanOrEqualTo(2), reason: '$gone');
      ink.update(items);
    }
    ink.dispose();
  });

  test('nothing changed: nothing is recorded', () {
    final items = writing(500);
    final ink = InkChunks()..update(items);
    ink.update(items);
    expect(ink.recordedLastUpdate, 0);
    ink.dispose();
  });

  test('order on top stays right across chunks', () async {
    final items = writing(600, y0: 200);
    // A filled square early on, and a red line drawn over it much later.
    items[5] = const ShapeItem(
      kind: ShapeKind.rectangle,
      a: Offset(20, 20),
      b: Offset(80, 80),
      color: ui.Color(0xFF00AA00),
      width: 2,
      fill: ui.Color(0xFF00AA00),
    );
    items[400] = Stroke(
      kind: StrokeKind.pen,
      color: const ui.Color(0xFFFF0000),
      width: 10,
      points: const [Offset(10, 50), Offset(90, 50)],
    );
    final ink = InkChunks()..update(items);
    expect(ink.chunkBounds.length, greaterThan(2), reason: 'several chunks');
    const visible = Rect.fromLTWH(0, 0, 100, 100);
    expect(
      await pixelAt(ink, const Offset(50, 50), visible),
      isSameColorAs(const ui.Color(0xFFFF0000)),
    );
    ink.update([...items]..removeAt(200));
    expect(
      await pixelAt(ink, const Offset(50, 50), visible),
      isSameColorAs(const ui.Color(0xFFFF0000)),
    );
    expect(
      await pixelAt(ink, const Offset(50, 30), visible),
      isSameColorAs(const ui.Color(0xFF00AA00)),
    );
    ink.dispose();
  });

  test('off-screen chunks are not drawn', () {
    // Ten lessons' worth of writing, each in its own part of the board.
    final items = [
      for (var g = 0; g < 10; g++) ...writing(300, x0: g * 2000.0),
    ];
    final ink = InkChunks()..update(items);
    final total = ink.chunkBounds.length;
    final visible = const Rect.fromLTWH(6000, 0, 900, 200);
    final drawn = ink.paint(ui.Canvas(ui.PictureRecorder()), visible);
    expect(drawn, greaterThan(0));
    expect(
      drawn,
      lessThanOrEqualTo((total / 4).ceil()),
      reason: '$drawn of $total',
    );
    // Every chunk left out really is off screen.
    final overlapping = ink.chunkBounds
        .where((b) => b.overlaps(visible))
        .length;
    expect(drawn, overlapping);
    ink.dispose();
  });

  test('a chunk covers all its ink, tips and thick corners included', () {
    final items = <BoardItem>[
      const LineItem(
        a: Offset(0, 0),
        b: Offset(100, 0),
        color: ui.Color(0xFF000000),
        width: 8,
        end: TipStyle.triangle,
      ),
      const ShapeItem(
        kind: ShapeKind.triangle,
        a: Offset(200, 0),
        b: Offset(260, 30),
        color: ui.Color(0xFF000000),
        width: 12,
      ),
    ];
    final ink = InkChunks()..update(items);
    final covered = ink.chunkBounds.reduce((a, b) => a.expandToInclude(b));
    // The tip of the arrow and the sharp corners of a thick triangle.
    expect(covered.right, greaterThanOrEqualTo(260 + 12 * 2 - 1));
    expect(covered.top, lessThanOrEqualTo(-12));
    ink.dispose();
  });
}
