import 'dart:math' as math;

import 'package:flutter/foundation.dart' show Listenable;
import 'package:flutter/painting.dart';
import 'package:flutter/rendering.dart' show CustomPainter;

import '../drawing/zoom_pan.dart';
import 'geometry_tool.dart';
import 'geometry_tools.dart';

/// The × that takes a tool away: its diameter on screen, at any zoom.
const double closeButtonSize = 28;

/// How far apart scale marks are drawn (in mm, or degrees on the protractor)
/// when one step is [screenPxPerStep] pixels on screen: every step where they
/// are 3 px apart, otherwise every 5th, otherwise every 10th.
int visibleTickStep(double screenPxPerStep) => screenPxPerStep >= 3
    ? 1
    : screenPxPerStep * 5 >= 3
    ? 5
    : 10;

/// Where the × of tool [t] is (surface coordinates): near its corner that is
/// furthest up and right on screen, moved in towards the tool.
Offset closeButtonAt(GeometryTool t, double unitsPerCm, ZoomPan view) {
  if (t.kind == GeometryKind.compass) {
    final parts = compassParts(t, unitsPerCm);
    final handle = view.toScreen(parts.handle);
    final along = view.toScreen(parts.pencil) - view.toScreen(parts.needle);
    final d = along.distance == 0 ? const Offset(1, 0) : along / along.distance;
    return handle + d * 32;
  }
  final middle = view.toScreen(toPage(t, _middleOf(t.kind), unitsPerCm));
  Offset? best;
  var bestScore = double.negativeInfinity;
  for (final local in _corners(t.kind)) {
    final p = view.toScreen(toPage(t, local, unitsPerCm));
    final score = p.dx - p.dy;
    if (score > bestScore) {
      bestScore = score;
      best = p;
    }
  }
  final towards = middle - best!;
  final inwards = towards.distance == 0
      ? Offset.zero
      : towards / towards.distance * 22;
  return best + inwards;
}

/// The tool whose × is under [screen] (surface coordinates), the top one first.
GeometryKind? closeButtonHit(GeometryTools g, ZoomPan view, Offset screen) {
  for (final t in g.tools.reversed) {
    final at = closeButtonAt(t, g.unitsPerCm, view);
    if ((at - screen).distance <= closeButtonSize / 2 + 4) return t.kind;
  }
  return null;
}

Offset _middleOf(GeometryKind kind) =>
    kind == GeometryKind.protractor ? const Offset(0, -3.5) : Offset.zero;

List<Offset> _corners(GeometryKind kind) => switch (kind) {
  GeometryKind.ruler => const [
    Offset(-15.5, -1.6),
    Offset(15.5, -1.6),
    Offset(15.5, 1.6),
    Offset(-15.5, 1.6),
  ],
  GeometryKind.setSquare45 || GeometryKind.setSquare60 => [
    for (final e in edgesOf(kind).cast<StraightEdge>()) e.a,
  ],
  GeometryKind.protractor => [
    const Offset(protractorRadius, protractorStrip),
    const Offset(-protractorRadius, protractorStrip),
    for (var d = 0; d <= 180; d += 15)
      Offset(math.cos(-d * math.pi / 180), math.sin(-d * math.pi / 180)) *
          protractorRadius,
  ],
  GeometryKind.compass => const [],
};

// The look (see the spec): clear plastic with dark marks.
const Color _body = Color(0x8CFFFFFF);
const Color _outline = Color(0xFF5A5F66);
const Color _mark = Color(0xFF2B2F33);
const Color _metal = Color(0xCC5A5F66);
const Color _pill = Color(0xCC202124);

/// Numbers are laid out at this size and scaled to the size they are printed.
const double _layoutSize = 12;
final Map<String, TextPainter> _numbers = {};

TextPainter _number(String text) => _numbers[text] ??= TextPainter(
  text: TextSpan(
    text: text,
    style: const TextStyle(
      fontFamily: 'Inter',
      fontSize: _layoutSize,
      color: _mark,
    ),
  ),
  textDirection: TextDirection.ltr,
)..layout();

/// Paints the geometry tools of one surface above its ink, the × of each, and
/// what is shown while one is used (the line being drawn, a label).
class GeometryPainter extends CustomPainter {
  GeometryPainter(this.tools, this.view)
    : super(repaint: Listenable.merge([tools, view]));

  final GeometryTools tools;
  final ZoomPan view;

  @override
  void paint(Canvas canvas, Size size) {
    tools.painted();
    final upc = tools.unitsPerCm, scale = view.scale;
    // One screen pixel, in cm.
    final px = 1 / (scale * upc);
    for (final t in tools.tools) {
      canvas
        ..save()
        ..translate(view.offset.dx, view.offset.dy)
        ..scale(scale)
        ..translate(t.centre.dx, t.centre.dy)
        ..rotate(t.kind == GeometryKind.compass ? t.pencilAngle : t.angle)
        ..scale(upc);
      switch (t.kind) {
        case GeometryKind.compass:
          _compass(canvas, t.radius, px);
        default:
          final body = bodyOf(t.kind);
          canvas
            ..drawPath(body, Paint()..color = _body)
            ..drawPath(
              body,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = px
                ..color = _outline,
            );
          _marks(canvas, t.kind, px);
      }
      canvas.restore();
    }
    // The × buttons above every tool, so one tool never hides another's.
    for (final t in tools.tools) {
      _close(canvas, closeButtonAt(t, upc, view));
    }
    final feedback = tools.feedback;
    if (feedback != null) _feedback(canvas, feedback);
  }

  void _marks(Canvas canvas, GeometryKind kind, double px) {
    final ticks = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = px
      ..color = _mark;
    final pxPerCm = 1 / px;
    switch (kind) {
      case GeometryKind.ruler:
        _scale(
          canvas,
          ticks,
          px,
          from: const Offset(-rulerLength / 2, -rulerHalfWidth),
          along: const Offset(1, 0),
          inwards: const Offset(0, 1),
          length: rulerLength,
        );
      case GeometryKind.setSquare45 || GeometryKind.setSquare60:
        final e = edgesOf(kind).cast<StraightEdge>().toList();
        // The two legs, measured from the right angle (e[0].a == e[2].b).
        for (final (from, to, edge) in [
          (e[0].a, e[0].b, e[0]),
          (e[2].b, e[2].a, e[2]),
        ]) {
          final d = to - from;
          _scale(
            canvas,
            ticks,
            px,
            from: from,
            along: d / d.distance,
            inwards: -edge.outward,
            length: d.distance.floorToDouble(),
            skipZero: true,
          );
        }
      case GeometryKind.protractor:
        canvas
          ..drawLine(
            const Offset(-protractorRadius, 0),
            const Offset(protractorRadius, 0),
            ticks,
          )
          ..drawLine(Offset.zero, const Offset(0, -0.6), ticks)
          ..drawCircle(Offset.zero, 0.12, ticks);
        const radians = math.pi / 180;
        final step = visibleTickStep(protractorRadius * radians * pxPerCm);
        for (var m = 0; m <= 180; m += step) {
          final dir = Offset(math.cos(-m * radians), math.sin(-m * radians));
          final len = m % 10 == 0
              ? 0.8
              : m % 5 == 0
              ? 0.5
              : 0.3;
          canvas.drawLine(
            dir * protractorRadius,
            dir * (protractorRadius - len),
            ticks,
          );
        }
        final numberStep = 10 * protractorRadius * radians * pxPerCm >= 18
            ? 10
            : 30;
        for (var m = 0; m <= 180; m += numberStep) {
          final dir = Offset(math.cos(-m * radians), math.sin(-m * radians));
          // The 0 and 180 at the ends sit just above the baseline.
          final lift = m == 0 || m == 180 ? const Offset(0, -0.4) : Offset.zero;
          _print(canvas, '$m', dir * 6.75 + lift, 0.36);
          _print(canvas, '${180 - m}', dir * 5.85 + lift, 0.28);
        }
      case GeometryKind.compass:
        break;
    }
  }

  /// A cm scale [length] cm long from [from] along [along], its marks going
  /// [inwards], numbered every cm (or every 5 or 10 when crowded).
  void _scale(
    Canvas canvas,
    Paint ticks,
    double px, {
    required Offset from,
    required Offset along,
    required Offset inwards,
    required double length,
    bool skipZero = false,
  }) {
    final pxPerCm = 1 / px;
    final step = visibleTickStep(pxPerCm / 10);
    final mms = (length * 10).round();
    for (var mm = 0; mm <= mms; mm += step) {
      final len = mm % 10 == 0
          ? 0.6
          : mm % 5 == 0
          ? 0.42
          : 0.25;
      final at = from + along * (mm / 10);
      canvas.drawLine(at, at + inwards * len, ticks);
    }
    final numberStep = pxPerCm >= 22
        ? 1
        : pxPerCm * 5 >= 22
        ? 5
        : 10;
    for (var cm = skipZero ? numberStep : 0; cm <= length; cm += numberStep) {
      _print(
        canvas,
        '$cm',
        from + along * cm.toDouble() + inwards * 0.95,
        0.38,
      );
    }
  }

  /// [text] centred on [at], [height] cm tall (in the tool's own frame).
  void _print(Canvas canvas, String text, Offset at, double height) {
    final tp = _number(text);
    final k = height / _layoutSize;
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..scale(k);
    tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
    canvas.restore();
  }

  /// The compass in its frame: needle at the origin, pencil along +x.
  void _compass(Canvas canvas, double radius, double px) {
    final half = radius / 2;
    final rise = math.sqrt(math.max(0, compassLeg * compassLeg - half * half));
    final hinge = Offset(half, -rise);
    final handle = hinge + const Offset(0, -compassHandle);
    final legs = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 0.22
      ..color = _metal;
    canvas
      ..drawLine(hinge, Offset.zero, legs)
      ..drawLine(hinge, Offset(radius, 0), legs)
      ..drawLine(hinge, handle, legs..strokeWidth = 0.18)
      ..drawCircle(hinge, 0.3, Paint()..color = _outline)
      ..drawCircle(handle, 0.45, Paint()..color = _metal)
      ..drawCircle(
        handle,
        0.45,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = px
          ..color = const Color(0xFFFFFFFF),
      )
      ..drawCircle(Offset.zero, 0.09, Paint()..color = _mark)
      ..drawCircle(Offset(radius, 0), 0.14, Paint()..color = _mark);
  }

  void _close(Canvas canvas, Offset at) {
    const r = closeButtonSize / 2;
    canvas.drawCircle(at, r, Paint()..color = _pill);
    final cross = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2
      ..color = const Color(0xFFFFFFFF);
    const arm = 5.0;
    canvas
      ..drawLine(
        at + const Offset(-arm, -arm),
        at + const Offset(arm, arm),
        cross,
      )
      ..drawLine(
        at + const Offset(arm, -arm),
        at + const Offset(-arm, arm),
        cross,
      );
  }

  void _feedback(Canvas canvas, GeometryFeedback f) {
    if (f.ink.length >= 2) {
      final path = Path()..addPolygon(f.ink, false);
      canvas
        ..save()
        ..translate(view.offset.dx, view.offset.dy)
        ..scale(view.scale)
        ..drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = f.width
            ..color = f.colour,
        )
        ..restore();
    }
    final label = f.label, at = f.labelAt;
    if (label == null || at == null) return;
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 15,
          color: Color(0xFFFFFFFF),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final topLeft = view.toScreen(at) + const Offset(16, -40);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(topLeft.dx, topLeft.dy, tp.width + 16, tp.height + 8),
        const Radius.circular(10),
      ),
      Paint()..color = _pill,
    );
    tp.paint(canvas, topLeft + const Offset(8, 4));
  }

  @override
  bool shouldRepaint(GeometryPainter old) =>
      old.tools != tools || old.view != view;
}
