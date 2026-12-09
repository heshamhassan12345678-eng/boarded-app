import 'dart:math' as math;
import 'dart:ui' show Offset, Rect, Size;

import 'slide_model.dart';
import 'slide_text.dart';

/// The link under [at] (EMU) on [slide]: the front-most shape, picture or
/// group with one, or linked text, as a slide show finds it. [slop] (EMU)
/// widens every target a little, for fingers.
SlideLink? linkAt(
  SlideModel slide,
  Offset at, {
  double slop = 0,
  FontChoice fonts = const FontChoice(),
}) {
  for (final e in slide.elements.reversed) {
    final link = _linkIn(e, at, slop, fonts);
    if (link != null) return link;
  }
  return null;
}

/// Whether [slide] has anything to click (so taps need no looking when not).
bool hasLinks(SlideModel slide) => slide.elements.any(_hasLink);

bool _hasLink(SlideElement e) =>
    e.link != null ||
    switch (e) {
      GroupElement(:final children) => children.any(_hasLink),
      ShapeElement(:final text?) => text.paragraphs.any(
        (p) => p.runs.any((r) => r.link != null),
      ),
      _ => false,
    };

/// [p] turned back by [degrees] about the origin.
Offset _unturn(Offset p, double degrees) {
  if (degrees == 0) return p;
  final a = -degrees * math.pi / 180;
  final c = math.cos(a), s = math.sin(a);
  return Offset(p.dx * c - p.dy * s, p.dx * s + p.dy * c);
}

SlideLink? _linkIn(SlideElement e, Offset at, double slop, FontChoice fonts) {
  final b = e.box;
  final half = Offset(b.width / 2, b.height / 2);
  // Into the element's own space: the painter's turn and mirror undone.
  var local = _unturn(at - b.center, e.rotation);
  local = Offset(
    e.flipH ? -local.dx : local.dx,
    e.flipV ? -local.dy : local.dy,
  );
  local += half;
  final inside = (Offset.zero & b.size).inflate(slop).contains(local);

  switch (e) {
    case GroupElement(:final childBox, :final children):
      if (!inside) return null;
      final sx = childBox.width == 0 ? 1.0 : b.width / childBox.width;
      final sy = childBox.height == 0 ? 1.0 : b.height / childBox.height;
      final inner = Offset(local.dx / sx, local.dy / sy) + childBox.topLeft;
      final innerSlop = slop / math.sqrt((sx * sy).abs().clamp(1e-9, 1e9));
      for (final child in children.reversed) {
        final link = _linkIn(child, inner, innerSlop, fonts);
        if (link != null) return link;
      }
      return e.link;
    case ShapeElement(:final text):
      if (inside && e.link != null) return e.link;
      if (text == null) return null;
      // Text turns with its shape but is never mirrored (as it is drawn).
      final turn = e.rotation + (e.flipV ? 180 : 0);
      final inText = _unturn(at - b.center, turn) + half;
      for (final (box, link) in linkBoxes(text, Offset.zero & b.size, fonts)) {
        if (box.inflate(slop).contains(inText)) return link;
      }
      return null;
    default:
      return inside ? e.link : null;
  }
}

/// [page] (the view's page units, where the slide lies in [slideRect]) as
/// EMU on a deck of [deckSize].
Offset pageToEmu(Offset page, Rect slideRect, Size deckSize) => Offset(
  (page.dx - slideRect.left) / slideRect.width * deckSize.width,
  (page.dy - slideRect.top) / slideRect.height * deckSize.height,
);
