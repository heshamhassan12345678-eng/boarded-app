import 'dart:math' as math;
import 'dart:ui' show Picture, PictureRecorder;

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

/// Where the × of tool [t] is (surface coordinates): hanging just outside a
/// corner where no edge draws, a fixed number of screen pixels out, so at any
/// zoom it covers none of the tool's marks and a pen beside an edge never lands
/// on it: past the ruler's right end, outside a set square's right angle,
/// below the protractor's right end. The compass's is beside its handle, clear
/// of the handle's grip.
Offset closeButtonAt(GeometryTool t, double unitsPerCm, ZoomPan view) {
  if (t.kind == GeometryKind.compass) {
    final parts = compassParts(t, unitsPerCm);
    final handle = view.toScreen(parts.handle);
    final along = view.toScreen(parts.pencil) - view.toScreen(parts.needle);
    final d = along.distance == 0 ? const Offset(1, 0) : along / along.distance;
    return handle + d * 48;
  }
  final (corner, out) = _closeAt(t.kind);
  return view.toScreen(toPage(t, corner, unitsPerCm)) + turnToPage(t, out);
}

/// How far the ×'s middle is from its corner, in screen px: its tap area
/// (radius [closeButtonSize] / 2 + 4) stays clear of the drawing edges'
/// zones, which reach only as far as the edges' ends.
const double _straightOut = 22, _diagonalOut = 30 * math.sqrt1_2;

/// Where the × hangs on [kind]: a corner (in its centimetres), then the way
/// out from it to the ×'s middle (screen px, in the tool's directions).
(Offset, Offset) _closeAt(GeometryKind kind) => switch (kind) {
  GeometryKind.ruler => (
    const Offset(rulerLength / 2 + rulerEndMargin, 0),
    const Offset(_straightOut, 0),
  ),
  // The right angle; its legs run right and up, so out is left and down.
  GeometryKind.setSquare45 || GeometryKind.setSquare60 => (
    (edgesOf(kind).first as StraightEdge).a,
    const Offset(-_diagonalOut, _diagonalOut),
  ),
  GeometryKind.protractor => (
    const Offset(protractorRadius, protractorStrip),
    const Offset(_diagonalOut, _diagonalOut),
  ),
  GeometryKind.compass => (Offset.zero, Offset.zero),
};

/// The tool whose × is under [screen] (surface coordinates), the top one first.
GeometryKind? closeButtonHit(GeometryTools g, ZoomPan view, Offset screen) {
  for (final t in g.tools.reversed) {
    final at = closeButtonAt(t, g.unitsPerCm, view);
    if ((at - screen).distance <= closeButtonSize / 2 + 4) return t.kind;
  }
  return null;
}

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
  }

  void _marks(Canvas canvas, GeometryKind kind, double px) {
    final pxPerCm = 1 / px;
    final (tickStep, numberStep) = _steps(kind, pxPerCm);
    canvas
      ..drawPath(
        _tickPaths[(kind, tickStep)] ??= _ticks(kind, tickStep),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = px
          ..color = _mark,
      )
      ..drawPicture(
        _numberPictures[(kind, numberStep)] ??= _numbersOf(kind, numberStep),
      );
  }

  /// How often marks and numbers are drawn at [pxPerCm] screen px per cm:
  /// mm (or degrees) and cm, or every 5th, or every 10th, when crowded.
  static (int, int) _steps(GeometryKind kind, double pxPerCm) {
    if (kind == GeometryKind.protractor) {
      final pxPerDegree = protractorRadius * math.pi / 180 * pxPerCm;
      return (visibleTickStep(pxPerDegree), pxPerDegree * 10 >= 18 ? 10 : 30);
    }
    final numbers = pxPerCm >= 22
        ? 1
        : pxPerCm * 5 >= 22
        ? 5
        : 10;
    return (visibleTickStep(pxPerCm / 10), numbers);
  }

  // The marks and numbers change only with how crowded they are: each set is
  // made once (one path, one picture) and drawn through the tool's transform.
  static final Map<(GeometryKind, int), Path> _tickPaths = {};
  static final Map<(GeometryKind, int), Picture> _numberPictures = {};

  /// The cm scales on [kind]: from where, which way, which way inwards, how
  /// long (cm), and whether its 0 is left unnumbered (a set square's corner).
  static List<(Offset, Offset, Offset, double, bool)> _scales(
    GeometryKind kind,
  ) => switch (kind) {
    GeometryKind.ruler => const [
      (
        Offset(-rulerLength / 2, -rulerHalfWidth),
        Offset(1, 0),
        Offset(0, 1),
        rulerLength,
        false,
      ),
    ],
    GeometryKind.setSquare45 || GeometryKind.setSquare60 => () {
      final e = edgesOf(kind).cast<StraightEdge>().toList();
      // The two legs, measured from the right angle (e[0].a == e[2].b).
      return [
        for (final (from, to, edge) in [
          (e[0].a, e[0].b, e[0]),
          (e[2].b, e[2].a, e[2]),
        ])
          (
            from,
            (to - from) / (to - from).distance,
            -edge.outward,
            (to - from).distance.floorToDouble(),
            true,
          ),
      ];
    }(),
    _ => const [],
  };

  static Path _ticks(GeometryKind kind, int step) {
    final path = Path();
    void line(Offset a, Offset b) => path
      ..moveTo(a.dx, a.dy)
      ..lineTo(b.dx, b.dy);
    if (kind == GeometryKind.protractor) {
      line(
        const Offset(-protractorRadius, 0),
        const Offset(protractorRadius, 0),
      );
      line(Offset.zero, const Offset(0, -0.6));
      path.addOval(Rect.fromCircle(center: Offset.zero, radius: 0.12));
      const radians = math.pi / 180;
      for (var m = 0; m <= 180; m += step) {
        final dir = Offset(math.cos(-m * radians), math.sin(-m * radians));
        final len = m % 10 == 0
            ? 0.8
            : m % 5 == 0
            ? 0.5
            : 0.3;
        line(dir * protractorRadius, dir * (protractorRadius - len));
      }
      return path;
    }
    for (final (from, along, inwards, length, _) in _scales(kind)) {
      final mms = (length * 10).round();
      for (var mm = 0; mm <= mms; mm += step) {
        final len = mm % 10 == 0
            ? 0.6
            : mm % 5 == 0
            ? 0.42
            : 0.25;
        final at = from + along * (mm / 10);
        line(at, at + inwards * len);
      }
    }
    return path;
  }

  static Picture _numbersOf(GeometryKind kind, int step) {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    if (kind == GeometryKind.protractor) {
      const radians = math.pi / 180;
      for (var m = 0; m <= 180; m += step) {
        final dir = Offset(math.cos(-m * radians), math.sin(-m * radians));
        // The 0 and 180 at the ends sit just above the baseline.
        final lift = m == 0 || m == 180 ? const Offset(0, -0.4) : Offset.zero;
        _print(canvas, '$m', dir * 6.75 + lift, 0.36);
        _print(canvas, '${180 - m}', dir * 5.85 + lift, 0.28);
      }
    }
    for (final (from, along, inwards, length, skipZero) in _scales(kind)) {
      for (var cm = skipZero ? step : 0; cm <= length; cm += step) {
        _print(
          canvas,
          '$cm',
          from + along * cm.toDouble() + inwards * 0.95,
          0.38,
        );
      }
    }
    return recorder.endRecording();
  }

  /// [text] centred on [at], [height] cm tall (in the tool's own frame).
  static void _print(Canvas canvas, String text, Offset at, double height) {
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

  @override
  bool shouldRepaint(GeometryPainter old) =>
      old.tools != tools || old.view != view;
}

/// What is shown while a tool is used (the line being drawn along it, a
/// label), in a layer of its own: it changes on every move, the tools do not.
class GeometryFeedbackPainter extends CustomPainter {
  GeometryFeedbackPainter(this.tools, this.view)
    : super(repaint: Listenable.merge([tools.live, view]));

  final GeometryTools tools;
  final ZoomPan view;

  @override
  void paint(Canvas canvas, Size size) {
    final feedback = tools.feedback;
    if (feedback != null) _feedback(canvas, feedback);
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
  bool shouldRepaint(GeometryFeedbackPainter old) =>
      old.tools != tools || old.view != view;
}
