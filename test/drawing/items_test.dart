import 'dart:convert';

import 'package:boarded/drawing/erasers.dart';
import 'package:boarded/drawing/items.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const black = Color(0xFF000000);

BoardItem roundTrip(BoardItem item) => BoardItem.fromJson(
  jsonDecode(jsonEncode(item.toJson())) as Map<String, dynamic>,
);

void main() {
  final shape = ShapeItem(
    kind: ShapeKind.star,
    a: const Offset(10, 20),
    b: const Offset(110, 80),
    color: black,
    width: 3,
    fill: const Color(0x401E88E5),
    line: LineStyle.dashed,
  );
  final line = LineItem(
    a: const Offset(0, 0),
    b: const Offset(100, 0),
    color: black,
    width: 4,
    start: TipStyle.dot,
    end: TipStyle.triangle,
    curve: 0.25,
    line: LineStyle.dotted,
  );
  final text = TextItem(
    position: const Offset(5, 5),
    text: 'Hello مرحبا',
    style: const TextItemStyle(
      size: 24,
      color: black,
      bold: true,
      underline: true,
    ),
  );
  final note = NoteItem(
    rect: const Rect.fromLTWH(200, 200, 220, 180),
    text: 'Homework',
    color: const Color(0xFFFFF59D),
  );
  final image = ImageItem(
    rect: const Rect.fromLTWH(0, 300, 160, 90),
    imageId: 'abc123.png',
  );

  test('every kind of item survives saving and loading', () {
    final s = roundTrip(shape) as ShapeItem;
    expect(
      (s.kind, s.a, s.b, s.width, s.fill, s.line),
      (ShapeKind.star, shape.a, shape.b, 3.0, shape.fill, LineStyle.dashed),
    );
    final l = roundTrip(line) as LineItem;
    expect(
      (l.a, l.b, l.start, l.end, l.curve, l.line),
      (line.a, line.b, TipStyle.dot, TipStyle.triangle, 0.25, LineStyle.dotted),
    );
    final t = roundTrip(text) as TextItem;
    expect(t.text, 'Hello مرحبا');
    expect(
      (t.style.size, t.style.bold, t.style.underline, t.style.italic),
      (24.0, true, true, false),
    );
    final n = roundTrip(note) as NoteItem;
    expect((n.rect, n.text, n.color), (note.rect, 'Homework', note.color));
    final i = roundTrip(image) as ImageItem;
    expect((i.rect, i.imageId), (image.rect, 'abc123.png'));
  });

  test('strokes saved by 0.2.0 (no "type") still load', () {
    final item = BoardItem.fromJson({
      'kind': 'pen',
      'color': '#FF000000',
      'width': 3,
      'points': [1, 2, 3, 4],
    });
    expect(item, isA<Stroke>());
  });

  test('unknown item types are rejected', () {
    expect(
      () => BoardItem.fromJson({'type': 'hologram'}),
      throwsFormatException,
    );
  });

  test('moving and resizing scales around the origin', () {
    final moved = shape.transformed(
      delta: const Offset(5, 0),
      scale: 2,
      origin: const Offset(10, 20),
    );
    expect(
      moved.bounds.topLeft,
      const Offset(15 - 3, 20 - 3),
    ); // includes half the doubled width
    final r = note.transformed(scale: 0.5, origin: note.rect.topLeft).rect;
    expect(r, const Rect.fromLTWH(200, 200, 110, 90));
  });

  test('part eraser removes shapes, lines, notes and images it touches', () {
    final items = <BoardItem>[shape, line, note, image];
    expect(
      eraseWhole(items, const Offset(60, -10), const Offset(60, 10), 4),
      isNot(contains(line)),
    );
    expect(
      eraseWhole(items, const Offset(300, 150), const Offset(300, 210), 4),
      isNot(contains(note)),
    );
    expect(
      eraseWhole(items, const Offset(80, 330), const Offset(90, 330), 4),
      isNot(contains(image)),
    );
    final untouched = eraseWhole(
      items,
      const Offset(600, 600),
      const Offset(610, 610),
      4,
    );
    expect(identical(untouched, items), isTrue);
  });

  test('lasso eraser removes a shape inside the loop', () {
    const loop = [
      Offset(0, 0),
      Offset(130, 0),
      Offset(130, 100),
      Offset(0, 100),
    ];
    expect(eraseInside(<BoardItem>[shape, note], loop), [note]);
  });

  test('pixel eraser cuts shapes, but never text or notes', () {
    final items = <BoardItem>[shape, text, note];
    final out = eraseAlong(
      items,
      const Offset(0, 0),
      const Offset(400, 400),
      20,
    );
    expect((out[0] as ShapeItem).cuts, hasLength(1));
    expect(out[1], same(text));
    expect(out[2], same(note));
  });
}
