import 'dart:ui' show Color, Offset;

import 'package:boarded/drawing/page_content.dart';
import 'package:boarded/drawing/items.dart';
import 'package:flutter_test/flutter_test.dart';

Stroke line(double y) => Stroke(
  kind: StrokeKind.pen,
  color: const Color(0xFF000000),
  width: 2,
  points: [Offset(0, y), Offset(10, y)],
);

void main() {
  test('add, undo, redo', () {
    final page = PageContent();
    expect(page.canUndo, isFalse);
    page.add(line(1));
    expect(page.items, hasLength(1));
    expect(page.canUndo, isTrue);
    page.undo();
    expect(page.items, isEmpty);
    expect(page.canRedo, isTrue);
    page.redo();
    expect(page.items, hasLength(1));
    expect(page.canRedo, isFalse);
  });

  test('a new change after undo clears redo', () {
    final page = PageContent()
      ..add(line(1))
      ..undo()
      ..add(line(2));
    expect(page.canRedo, isFalse);
    expect((page.items.single as Stroke).points.first.dy, 2);
  });

  test('a gesture previews many times but is one undo step', () {
    final page = PageContent()
      ..add(line(1))
      ..add(line(2));
    final before = page.items;
    page.preview([page.items.first]);
    page.preview(const []);
    page.commit(before);
    expect(page.items, isEmpty);
    page.undo();
    expect(page.items, hasLength(2));
  });

  test('a gesture that changed nothing adds no undo step', () {
    final page = PageContent()..add(line(1));
    page.commit(page.items);
    page.undo();
    expect(page.items, isEmpty);
    expect(page.canUndo, isFalse);
  });

  test('history keeps the last ${PageContent.historyLimit} steps', () {
    final page = PageContent();
    for (var i = 0; i < PageContent.historyLimit + 20; i++) {
      page.add(line(i.toDouble()));
    }
    var undone = 0;
    while (page.canUndo) {
      page.undo();
      undone++;
    }
    expect(undone, PageContent.historyLimit);
    expect(page.items, hasLength(20));
  });

  test('notifies listeners on every change', () {
    final page = PageContent();
    var n = 0;
    page.addListener(() => n++);
    page
      ..add(line(1))
      ..undo()
      ..redo();
    expect(n, 3);
  });

  test('clear empties the page in one undo step', () {
    final c = PageContent([line(1), line(2)]);
    c.clear();
    expect(c.items, isEmpty);
    c.undo();
    expect(c.items, hasLength(2));
    final empty = PageContent()..clear();
    expect(empty.canUndo, isFalse, reason: 'nothing to clear');
  });
}
