import 'dart:convert';
import 'dart:ui' as ui;

import 'package:boarded/drawing/erasers.dart';
import 'package:boarded/drawing/item_painter.dart';
import 'package:boarded/drawing/items.dart';
import 'package:boarded/drawing/lasso_cut.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const black = Color(0xFF000000);
const yellow = Color(0xFFFFF59D);

/// An outlined (or filled) rectangle from (100, 100) to (300, 200).
ShapeItem box({bool filled = false}) => ShapeItem(
  kind: ShapeKind.rectangle,
  a: const Offset(100, 100),
  b: const Offset(300, 200),
  color: black,
  width: 4,
  fill: filled ? const Color(0x38000000) : null,
);

Stroke penLine(double y, {double from = 0, double to = 400}) => Stroke(
  kind: StrokeKind.pen,
  color: black,
  width: 3,
  points: [Offset(from, y), Offset(to, y)],
);

/// A band from x = 150 to x = 250, crossing the box's top and bottom edges.
const band = [
  Offset(150, 50),
  Offset(250, 50),
  Offset(250, 250),
  Offset(150, 250),
];

BoardItem roundTrip(BoardItem item) => BoardItem.fromJson(
  jsonDecode(jsonEncode(item.toJson())) as Map<String, dynamic>,
);

bool seesNear(List<Offset> points, Offset p) =>
    points.any((q) => (q - p).distance < 3);

void main() {
  group('pixel eraser on shapes and arrows', () {
    test('cuts a shape where it rubs; the rest stays', () {
      final out = eraseAlong(
        [box()],
        const Offset(100, 130),
        const Offset(100, 170),
        6,
      );
      final cut = out.single as ShapeItem;
      expect(cut.cuts.single.kind, CutKind.track);
      expect(seesNear(cut.visibleSamples, const Offset(100, 150)), isFalse);
      expect(seesNear(cut.visibleSamples, const Offset(100, 105)), isTrue);
      expect(
        cut.touchedBy(const Offset(100, 150), const Offset(100, 150), 1),
        isFalse,
      );
    });

    test('one rub is one track, however many steps it takes', () {
      List<BoardItem> items = [box()];
      final path = [for (var y = 120.0; y <= 180; y += 5) Offset(100, y)];
      for (var i = 1; i < path.length; i++) {
        items = eraseAlong(items, path[i - 1], path[i], 6);
      }
      final cut = items.single as ShapeItem;
      expect(cut.cuts.single.points, path);
    });

    test('rubbing the empty middle of an outlined shape changes nothing', () {
      final items = <BoardItem>[box()];
      expect(
        identical(
          eraseAlong(items, const Offset(180, 150), const Offset(220, 150), 6),
          items,
        ),
        isTrue,
      );
    });

    test('a filled shape is rubbed out inside too', () {
      final out = eraseAlong(
        [box(filled: true)],
        const Offset(180, 150),
        const Offset(220, 150),
        6,
      );
      expect((out.single as ShapeItem).cuts, hasLength(1));
    });

    test('rubbing all of a shape away removes it', () {
      expect(
        eraseAlong(
          [box()],
          const Offset(200, 150),
          const Offset(200, 150),
          300,
        ),
        isEmpty,
      );
    });

    test('arrows are cut; text, notes and pictures stay whole', () {
      final arrow = LineItem(
        a: Offset.zero,
        b: const Offset(200, 0),
        color: black,
        width: 4,
        end: TipStyle.triangle,
      );
      final note = NoteItem(
        rect: const Rect.fromLTWH(80, -40, 60, 80),
        text: 'x',
        color: yellow,
      );
      final text = TextItem(
        position: const Offset(90, -10),
        text: 'Hi',
        style: const TextItemStyle(size: 20, color: black),
      );
      final image = ImageItem(
        rect: const Rect.fromLTWH(85, -20, 40, 40),
        imageId: 'a.png',
      );
      final out = eraseAlong(
        [arrow, note, text, image],
        const Offset(100, -30),
        const Offset(100, 30),
        6,
      );
      expect((out[0] as LineItem).cuts, hasLength(1));
      expect(out[1], same(note));
      expect(out[2], same(text));
      expect(out[3], same(image));
    });

    test('cuts are saved and loaded, and move and resize with the item', () {
      final cut =
          eraseAlong(
                [box()],
                const Offset(100, 130),
                const Offset(100, 170),
                6,
              ).single
              as ShapeItem;
      final loaded = roundTrip(cut) as ShapeItem;
      expect(loaded.cuts.single.kind, CutKind.track);
      expect(loaded.cuts.single.points, cut.cuts.single.points);
      expect(loaded.cuts.single.radius, cut.cuts.single.radius);

      final moved = cut.transformed(delta: const Offset(10, 20));
      expect(
        moved.cuts.single.points.first,
        cut.cuts.single.points.first + const Offset(10, 20),
      );
      final big = cut.transformed(scale: 2, origin: const Offset(100, 100));
      expect(big.cuts.single.radius, cut.cuts.single.radius * 2);
      expect(big.cuts.single.points.last, const Offset(100, 240));
    });

    test('the rubbed-out part is not painted', () async {
      final cut = eraseAlong(
        [box()],
        const Offset(100, 130),
        const Offset(100, 170),
        6,
      ).single;
      final recorder = ui.PictureRecorder();
      paintItem(Canvas(recorder), cut);
      final image = recorder.endRecording().toImageSync(320, 220);
      final bytes = (await image.toByteData())!;
      int alphaAt(int x, int y) => bytes.getUint8((y * 320 + x) * 4 + 3);
      expect(alphaAt(100, 150), 0, reason: 'rubbed out');
      expect(alphaAt(100, 110), greaterThan(200), reason: 'left edge, top');
      expect(alphaAt(200, 100), greaterThan(200), reason: 'top edge');
    });
  });

  group('lasso select cuts', () {
    test(
      'a pen line crossing the loop is cut there; the inside part is chosen',
      () {
        final line = penLine(150);
        final result = cutWithLoop([line], band);
        expect(result.items, hasLength(3));
        final chosen = result.chosen.single as Stroke;
        expect(result.items[1], same(chosen));
        expect(chosen.points.first.dx, closeTo(150, 1.5));
        expect(chosen.points.last.dx, closeTo(250, 1.5));
        expect(chosen.color, line.color);
        expect(chosen.width, line.width);
        final left = result.items[0] as Stroke,
            right = result.items[2] as Stroke;
        expect(left.points.first.dx, 0);
        expect(left.points.last.dx, closeTo(150, 1.5));
        expect(right.points.first.dx, closeTo(250, 1.5));
        expect(right.points.last.dx, 400);
      },
    );

    test(
      'a shape crossing the loop becomes two parts; the inside one is chosen',
      () {
        final result = cutWithLoop([box()], band);
        expect(result.items, hasLength(2));
        final inside = result.chosen.single as ShapeItem;
        final outside =
            result.items.firstWhere((i) => !identical(i, inside)) as ShapeItem;
        expect(inside.cuts.single.kind, CutKind.outside);
        expect(outside.cuts.single.kind, CutKind.inside);
        expect(inside.bounds.left, closeTo(150, 3));
        expect(inside.bounds.right, closeTo(250, 3));
        expect(outside.hitBy(const Offset(100, 150), 2), isTrue);
        expect(inside.hitBy(const Offset(100, 150), 2), isFalse);
        expect(inside.hitBy(const Offset(200, 150), 2), isTrue);
        expect(outside.hitBy(const Offset(200, 150), 2), isFalse);
      },
    );

    test(
      'text, notes and pictures are chosen whole when mostly inside, never cut',
      () {
        final inside = NoteItem(
          rect: const Rect.fromLTWH(160, 100, 80, 80),
          text: 'in',
          color: yellow,
        );
        final half = NoteItem(
          rect: const Rect.fromLTWH(200, 100, 100, 80),
          text: 'half',
          color: yellow,
        );
        final items = <BoardItem>[inside, half];
        final result = cutWithLoop(items, band);
        expect(identical(result.items, items), isTrue);
        expect(result.chosen, [inside]);
      },
    );

    test('things wholly inside are chosen as they are; nothing is cut', () {
      final short = penLine(150, from: 170, to: 230);
      final items = <BoardItem>[short, penLine(400)];
      final result = cutWithLoop(items, band);
      expect(identical(result.items, items), isTrue);
      expect(result.chosen.single, same(short));
    });

    test('an outlined shape is still picked by tapping inside it', () {
      expect(box().hitBy(const Offset(200, 150), 2), isTrue);
      expect(box().hitBy(const Offset(400, 150), 2), isFalse);
    });
  });
}
