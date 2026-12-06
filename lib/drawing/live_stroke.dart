import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart' show visibleForTesting;

import 'items.dart';
import 'stroke_painter.dart';

/// The line being drawn right now. It grows in place: finished parts are built
/// once, in chunks of [chunk] pieces, and only the newest part is rebuilt on each
/// move, so a long line costs no more per move than a short one.
///
/// It looks like the same line drawn whole ([paintStroke]); a see-through colour
/// is drawn opaque on one layer with the colour's opacity, so the chunks do not
/// show darker where they meet.
class LiveStroke {
  LiveStroke({
    required this.kind,
    required this.color,
    required this.width,
    required this.withPressure,
  });

  final StrokeKind kind;
  final Color color;
  final double width;

  /// Whether the pressures are used (a stylus); kept either way.
  final bool withPressure;

  final List<Offset> points = [];
  final List<double> pressures = [];

  /// Pieces built so far: [_frozen] holds pieces 1 up to (not including) [_frozenTo].
  final List<Path> _frozen = [];
  int _frozenTo = 1;
  Rect? _bounds;

  static const int chunk = 32;

  /// How many pieces have been built, all lines together (tests: a move
  /// builds only the newest pieces, never the whole line again).
  @visibleForTesting
  static int debugPiecesBuilt = 0;

  bool get _pressure => withPressure && kind == StrokeKind.pen;

  void add(Offset p, double pressure) {
    points.add(p);
    pressures.add(pressure);
    final dot = Rect.fromCircle(center: p, radius: width);
    _bounds = _bounds?.expandToInclude(dot) ?? dot;
    // Piece i is final once p[i+1] exists (its end and its width depend on it).
    while (_frozenTo + chunk - 1 <= points.length - 2) {
      _frozen.add(_build(_frozenTo, _frozenTo + chunk));
      _frozenTo += chunk;
    }
  }

  Path _build(int from, int to) {
    debugPiecesBuilt += to - from;
    return _pressure
        ? pressureOutlinePieces(points, pressures, width, from, to)
        : centreLinePieces(points, from, to);
  }

  void paint(Canvas canvas) {
    if (points.isEmpty) return;
    final seeThrough = color.a < 1;
    if (seeThrough) {
      canvas.saveLayer(
        _bounds!.inflate(width),
        Paint()..color = Color.fromRGBO(0, 0, 0, color.a),
      );
    }
    final paint = Paint()
      ..isAntiAlias = true
      ..color = color.withValues(alpha: 1);
    if (points.length == 1) {
      final w = _pressure ? pressureWidth(width, pressures.first) : width;
      canvas.drawCircle(points.first, w / 2, paint);
    } else {
      if (_pressure) {
        paint.style = PaintingStyle.fill;
      } else {
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
      }
      for (final part in _frozen) {
        canvas.drawPath(part, paint);
      }
      canvas.drawPath(
        _build(math.min(_frozenTo, points.length - 1), points.length),
        paint,
      );
    }
    if (seeThrough) canvas.restore();
  }
}
