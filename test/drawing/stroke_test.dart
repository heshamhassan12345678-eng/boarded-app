import 'dart:convert';
import 'dart:ui' show Color, Offset, Rect;

import 'package:boarded/drawing/stroke.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final pen = Stroke(
    kind: StrokeKind.pen,
    color: const Color(0xFF123456),
    width: 3,
    points: const [Offset(1.04, 2), Offset(10.26, 20.5)],
    pressures: const [0.25, 0.751],
  );

  test('bounds include half the width', () {
    expect(pen.bounds, Rect.fromLTRB(1.04 - 1.5, 0.5, 10.26 + 1.5, 22));
  });

  test(
    'JSON round trip keeps kind, colour, width, points (0.1 px) and pressure',
    () {
      final back = Stroke.fromJson(
        jsonDecode(jsonEncode(pen.toJson())) as Map<String, dynamic>,
      );
      expect(back.kind, StrokeKind.pen);
      expect(back.color, const Color(0xFF123456));
      expect(back.width, 3);
      expect(back.points, const [Offset(1.0, 2), Offset(10.3, 20.5)]);
      expect(back.pressures, [0.25, 0.75]);
    },
  );

  test('JSON leaves pressure out when there is none', () {
    final hl = Stroke(
      kind: StrokeKind.highlighter,
      color: const Color(0x67F2FD16),
      width: 20,
      points: const [Offset.zero],
    );
    final json = hl.toJson();
    expect(json.containsKey('pressure'), isFalse);
    final back = Stroke.fromJson(json);
    expect(back.kind, StrokeKind.highlighter);
    expect(back.color, const Color(0x67F2FD16));
    expect(back.pressures, isNull);
  });

  test('bad JSON is rejected with a FormatException', () {
    expect(() => Stroke.fromJson({'kind': 'pen'}), throwsFormatException);
    expect(
      () => Stroke.fromJson({
        'kind': 'crayon',
        'color': '#FF000000',
        'width': 1,
        'points': [0, 0],
      }),
      throwsFormatException,
    );
    expect(
      () => Stroke.fromJson({
        'kind': 'pen',
        'color': '#FF000000',
        'width': 1,
        'points': [0, 0, 1],
      }),
      throwsFormatException,
    );
  });
}
