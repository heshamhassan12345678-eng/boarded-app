import 'dart:math' as math;

import 'package:boarded/drawing/items.dart';
import 'package:boarded/drawing/zoom_pan.dart';
import 'package:boarded/geometry/edge_drawing.dart';
import 'package:boarded/geometry/geometry_gestures.dart';
import 'package:boarded/geometry/geometry_painter.dart';
import 'package:boarded/geometry/geometry_tool.dart';
import 'package:boarded/geometry/geometry_tools.dart';
import 'package:boarded/tools/tool.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'geometry_rig.dart';

const double deg = math.pi / 180;
const zooms = [0.25, 0.5, 1.0, 4.0];
const angles = [0.0, 30 * deg, 135 * deg, -100 * deg];
const flat = [
  GeometryKind.ruler,
  GeometryKind.protractor,
  GeometryKind.setSquare45,
  GeometryKind.setSquare60,
];

/// One tool, alone, at [zoom], turned by [angle].
(GeometryTools, ZoomPan) one(GeometryKind kind, double zoom, double angle) {
  final g = GeometryTools(unitsPerCm: GeometryTools.boardUnitsPerCm)
    ..toggle(kind, const Offset(500, 400));
  g.update(g.of(kind)!.copyWith(angle: angle));
  return (g, ZoomPan(scale: zoom, offset: const Offset(-60, 25)));
}

/// Points filling the × (screen), its rim included.
Iterable<Offset> disc(Offset centre, double radius) sync* {
  for (var r = 0.0; r <= radius; r += radius / 4) {
    for (var a = 0; a < 360; a += 15) {
      yield centre + Offset(math.cos(a * deg), math.sin(a * deg)) * r;
    }
  }
}

void main() {
  test('the × sits outside each tool, so it covers none of its marks', () {
    for (final kind in flat) {
      for (final zoom in zooms) {
        for (final angle in angles) {
          final (g, view) = one(kind, zoom, angle);
          final t = g.of(kind)!;
          final at = closeButtonAt(t, g.unitsPerCm, view);
          for (final p in disc(at, closeButtonSize / 2)) {
            final local = toLocal(t, view.toPage(p), g.unitsPerCm);
            expect(
              bodyOf(kind).contains(local),
              isFalse,
              reason: '$kind at ${zoom * 100}%, ${angle / deg}°: $p',
            );
          }
        }
      }
    }
  });

  test('a pen anywhere beside a drawing edge draws: it never lands on the ×', () {
    for (final kind in flat) {
      for (final zoom in zooms) {
        for (final angle in angles) {
          final (g, view) = one(kind, zoom, angle);
          final t = g.of(kind)!;
          for (final e in edgesOf(kind)) {
            for (var i = 0; i <= 50; i++) {
              // Along the edge, a hair inside its ends (exactly on them is
              // rounding either way).
              final along = 0.001 + 0.998 * i / 50;
              // (just inside the zones' ends: exactly on them is rounding)
              for (final px in const [
                -drawZoneInside + 0.1,
                -4.0,
                0.0,
                10.0,
                drawZoneOutside - 0.1,
              ]) {
                final page = switch (e) {
                  StraightEdge() =>
                    toPage(t, Offset.lerp(e.a, e.b, along)!, g.unitsPerCm) +
                        turnToPage(t, e.outward) * (px / zoom),
                  ArcEdge() => () {
                    final a = e.from + (e.to - e.from) * along;
                    final r = e.radius * g.unitsPerCm + px / zoom;
                    return toPage(t, e.centre, g.unitsPerCm) +
                        turnToPage(t, Offset(math.cos(a), math.sin(a))) * r;
                  }(),
                };
                final hit = hitTest(
                  g,
                  view,
                  view.toScreen(page),
                  mayDraw: true,
                );
                expect(
                  hit,
                  isA<DrawHit>(),
                  reason:
                      '$kind at ${zoom * 100}%, ${angle / deg}°, $px px '
                      'from the edge (${edgeDistance(e, t, g.unitsPerCm, page)})',
                );
              }
            }
          }
        }
      }
    }
  });

  test('a closed-up compass: its needle moves it, its pencil opens it', () {
    for (final zoom in zooms) {
      final g = GeometryTools(unitsPerCm: GeometryTools.boardUnitsPerCm)
        ..toggle(GeometryKind.compass, const Offset(400, 300));
      g.update(g.of(GeometryKind.compass)!.copyWith(radius: compassMinRadius));
      final view = ZoomPan(scale: zoom);
      final parts = compassParts(g.of(GeometryKind.compass)!, g.unitsPerCm);
      final needle = view.toScreen(parts.needle);
      final pencil = view.toScreen(parts.pencil);
      expect(
        hitTest(g, view, needle, mayDraw: true),
        isA<MoveHit>(),
        reason: 'needle at ${zoom * 100}%',
      );
      expect(
        hitTest(g, view, pencil, mayDraw: true),
        isA<CompassOpenHit>(),
        reason: 'pencil at ${zoom * 100}%',
      );
    }
  });

  group('a selection under a tool', () {
    /// A short line lying on the ruler, selected with the select tool.
    Future<(GeometryRig, Stroke)> selected(WidgetTester tester) async {
      final r = GeometryRig()
        ..place(GeometryKind.ruler, const Offset(400, 300));
      final line = Stroke(
        kind: StrokeKind.pen,
        color: Color(0xFF000000),
        width: 3,
        points: const [Offset(300, 300), Offset(360, 310)],
      );
      r.content.add(line);
      r.tools.choose(Tool.select);
      r.selection.set({line});
      await r.pump(tester);
      return (r, line);
    }

    Future<void> drag(WidgetTester tester, Offset from, Offset by) async {
      final g = await tester.startGesture(from);
      await g.moveTo(from + by / 2);
      await g.moveTo(from + by);
      await g.up();
      await tester.pump();
    }

    testWidgets('inside its frame, the selection moves, not the tool', (
      tester,
    ) async {
      final (r, line) = await selected(tester);
      await drag(tester, const Offset(330, 305), const Offset(40, 20));
      expect(r.of(GeometryKind.ruler).centre, const Offset(400, 300));
      final moved = r.content.items.single as Stroke;
      expect(moved.points.first, const Offset(340, 320));
    });

    testWidgets('on the tool outside the frame, the tool moves', (
      tester,
    ) async {
      final (r, _) = await selected(tester);
      await drag(tester, const Offset(600, 300), const Offset(0, 30));
      expect(r.of(GeometryKind.ruler).centre, const Offset(400, 330));
    });
  });
}
