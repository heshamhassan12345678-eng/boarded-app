import 'dart:typed_data';
import 'dart:ui' show Color, Rect, Size, TextAlign;

// What Boarded reads from a PowerPoint: plain, immutable values (sizes and
// boxes in EMU, 914400 to the inch), made in a background isolate and sent
// back whole. Nothing here knows about XML or the canvas.

/// A whole presentation.
class Deck {
  const Deck({required this.size, required this.slides, required this.images});

  /// The slide size, in EMU.
  final Size size;
  final List<SlideModel> slides;

  /// Every picture's bytes, by its part path (shared pictures are kept once).
  final Map<String, Uint8List> images;
}

/// One slide, with what its layout and master add behind it.
class SlideModel {
  const SlideModel({this.background, required this.elements});

  final Fill? background;

  /// Back to front: master shapes, layout shapes, then the slide's own.
  final List<SlideElement> elements;
}

/// Something on a slide, in its [box] (EMU), turned [rotation] degrees
/// clockwise about the box's centre, then mirrored.
sealed class SlideElement {
  const SlideElement({
    required this.box,
    this.rotation = 0,
    this.flipH = false,
    this.flipV = false,
    this.link,
  });

  final Rect box;
  final double rotation;
  final bool flipH, flipV;

  /// What clicking it does in a slide show (an action button, a link).
  final SlideLink? link;
}

/// What clicking a shape or a piece of text does in a slide show.
sealed class SlideLink {
  const SlideLink();
}

/// PowerPoint's own jumps.
enum SlideJump { next, previous, first, last, lastViewed, end }

class JumpLink extends SlideLink {
  const JumpLink(this.jump);
  final SlideJump jump;

  @override
  bool operator ==(Object other) => other is JumpLink && other.jump == jump;
  @override
  int get hashCode => jump.hashCode;
}

/// To slide [index] (from 0, among the slides shown).
class SlideIndexLink extends SlideLink {
  const SlideIndexLink(this.index);
  final int index;

  @override
  bool operator ==(Object other) =>
      other is SlideIndexLink && other.index == index;
  @override
  int get hashCode => index.hashCode;
}

/// A web page or an e-mail address.
class WebLink extends SlideLink {
  const WebLink(this.url);
  final String url;

  @override
  bool operator ==(Object other) => other is WebLink && other.url == url;
  @override
  int get hashCode => url.hashCode;
}

/// A shape: its outline, how it is filled and stroked.
class ShapeElement extends SlideElement {
  const ShapeElement({
    required super.box,
    super.rotation,
    super.flipH,
    super.flipV,
    super.link,
    required this.geometry,
    this.fill = const NoFill(),
    this.outline,
    this.text,
  });

  final Geometry geometry;
  final Fill fill;
  final Outline? outline;

  /// The text in the shape, if it has any.
  final TextBody? text;
}

/// Shapes kept together; [childBox] is the space their own boxes are in,
/// mapped onto [box].
class GroupElement extends SlideElement {
  const GroupElement({
    required super.box,
    super.rotation,
    super.flipH,
    super.flipV,
    super.link,
    required this.childBox,
    required this.children,
  });

  final Rect childBox;
  final List<SlideElement> children;
}

/// A picture ([image] is its key in [Deck.images]), cut to [crop] (fractions
/// of the picture) and shaped by [geometry] (a rectangle, or an ellipse...).
class PictureElement extends SlideElement {
  const PictureElement({
    required super.box,
    super.rotation,
    super.flipH,
    super.flipV,
    super.link,
    required this.image,
    this.crop,
    this.geometry = const PresetGeometry('rect'),
    this.outline,
  });

  final String image;
  final Rect? crop;
  final Geometry geometry;
  final Outline? outline;
}

/// A table: column widths and row heights (EMU) and its cells. A merged cell
/// spans several; the cells it covers are not listed.
class TableElement extends SlideElement {
  const TableElement({
    required super.box,
    required this.columnsEmu,
    required this.rowsEmu,
    required this.cells,
  });

  final List<double> columnsEmu, rowsEmu;
  final List<TableCell> cells;
}

class TableCell {
  const TableCell({
    required this.row,
    required this.column,
    this.rowSpan = 1,
    this.columnSpan = 1,
    this.fill = const NoFill(),
    this.left,
    this.right,
    this.top,
    this.bottom,
    this.insetsEmu = (91440, 45720, 91440, 45720),
    this.anchor = TextAnchor.top,
    this.text,
  });

  final int row, column, rowSpan, columnSpan;
  final Fill fill;
  final Outline? left, right, top, bottom;

  /// The cell's margins (EMU: left, top, right, bottom) and where its text
  /// sits up and down.
  final (double, double, double, double) insetsEmu;
  final TextAnchor anchor;
  final TextBody? text;
}

/// Something Boarded cannot draw (a chart with no picture saved, an embedded
/// object...): a grey box with [label].
class MissingElement extends SlideElement {
  const MissingElement({required super.box, required this.label});

  final String label;
}

// --- Geometry ------------------------------------------------------------

/// A shape's outline: one of DrawingML's preset shapes, or its own paths.
sealed class Geometry {
  const Geometry();
}

/// A preset shape by its DrawingML name (`rect`, `rightArrow`...), with the
/// adjust values the file sets (the rest keep their defaults).
class PresetGeometry extends Geometry {
  const PresetGeometry(this.name, [this.adjust = const {}]);

  final String name;
  final Map<String, double> adjust;
}

/// A shape drawn from its own paths (`a:custGeom`).
class CustomGeometry extends Geometry {
  const CustomGeometry(this.definition);

  final ShapeDefinition definition;
}

/// A named value and the formula that gives it (`*/ w 1 2`).
class ShapeGuide {
  const ShapeGuide(this.name, this.formula);

  final String name, formula;
}

/// How a shape is drawn, as DrawingML writes it: adjust values with their
/// defaults, guides worked out in order, and paths whose numbers may name a
/// guide.
class ShapeDefinition {
  const ShapeDefinition({
    this.adjust = const [],
    this.guides = const [],
    this.paths = const [],
  });

  final List<ShapeGuide> adjust;
  final List<ShapeGuide> guides;
  final List<GeometryPath> paths;
}

/// One path of a shape, in its own coordinate space ([w] × [h], or the
/// shape's size when null).
class GeometryPath {
  const GeometryPath({
    this.w,
    this.h,
    this.fill = PathFill.norm,
    this.stroke = true,
    required this.commands,
  });

  final double? w, h;

  /// How the path is filled: not at all, or with the shape's fill, made
  /// lighter or darker (the faces of a cube or a can).
  final PathFill fill;
  final bool stroke;
  final List<PathCommand> commands;
}

/// DrawingML's path fill modes.
enum PathFill { none, norm, lighten, lightenLess, darken, darkenLess }

/// A step of a path. Numbers are kept as written: a value or a guide's name.
sealed class PathCommand {
  const PathCommand();
}

class MoveTo extends PathCommand {
  const MoveTo(this.x, this.y);
  final String x, y;
}

class LineTo extends PathCommand {
  const LineTo(this.x, this.y);
  final String x, y;
}

/// An arc from the current point: radii, start angle and sweep (60000ths of
/// a degree).
class ArcTo extends PathCommand {
  const ArcTo(this.wR, this.hR, this.stAng, this.swAng);
  final String wR, hR, stAng, swAng;
}

class QuadTo extends PathCommand {
  const QuadTo(this.x1, this.y1, this.x, this.y);
  final String x1, y1, x, y;
}

class CubicTo extends PathCommand {
  const CubicTo(this.x1, this.y1, this.x2, this.y2, this.x, this.y);
  final String x1, y1, x2, y2, x, y;
}

class ClosePath extends PathCommand {
  const ClosePath();
}

// --- Fills and outlines ----------------------------------------------------

sealed class Fill {
  const Fill();
}

class NoFill extends Fill {
  const NoFill();
}

class SolidFill extends Fill {
  const SolidFill(this.color);
  final Color color;
}

/// Colours blended between [stops] (position 0..1, colour): along [angle]
/// degrees (clockwise from left-to-right), or out from the middle when
/// [radial].
class GradientFill extends Fill {
  const GradientFill(this.stops, {this.angle = 0, this.radial = false});

  final List<(double, Color)> stops;
  final double angle;
  final bool radial;
}

/// A picture ([image] is its key in [Deck.images]), cut to [crop] (fractions
/// of the picture), stretched over the shape (or tiled).
class PictureFill extends Fill {
  const PictureFill(this.image, {this.crop, this.tile = false});

  final String image;
  final Rect? crop;
  final bool tile;
}

/// DrawingML's dash names.
enum DashStyle {
  solid,
  dot,
  dash,
  lgDash,
  dashDot,
  lgDashDot,
  lgDashDotDot,
  sysDash,
  sysDot,
  sysDashDot,
  sysDashDotDot,
}

/// The end of a line: DrawingML's arrow heads.
enum LineEnd { none, triangle, stealth, diamond, oval, arrow }

enum LineCap { flat, round, square }

/// How a shape is stroked: width (EMU), what the line is filled with, dashes,
/// ends (with their size as multiples of the width: across, along).
class Outline {
  const Outline({
    this.widthEmu = 9525,
    this.fill = const NoFill(),
    this.dash = DashStyle.solid,
    this.head = LineEnd.none,
    this.tail = LineEnd.none,
    this.headSize = (3, 3),
    this.tailSize = (3, 3),
    this.cap = LineCap.flat,
  });

  final double widthEmu;
  final Fill fill;
  final DashStyle dash;
  final LineEnd head, tail;
  final (double, double) headSize, tailSize;
  final LineCap cap;

  Outline copyWith({
    double? widthEmu,
    Fill? fill,
    DashStyle? dash,
    LineEnd? head,
    LineEnd? tail,
    (double, double)? headSize,
    (double, double)? tailSize,
    LineCap? cap,
  }) => Outline(
    widthEmu: widthEmu ?? this.widthEmu,
    fill: fill ?? this.fill,
    dash: dash ?? this.dash,
    head: head ?? this.head,
    tail: tail ?? this.tail,
    headSize: headSize ?? this.headSize,
    tailSize: tailSize ?? this.tailSize,
    cap: cap ?? this.cap,
  );
}

// --- Text ----------------------------------------------------------------

enum TextAnchor { top, middle, bottom }

/// How text sits in its shape: insets (EMU: left, top, right, bottom),
/// anchor, wrapping, and the shrink PowerPoint saved for text that is too
/// long (font scale, and how much less line spacing).
class BodyProps {
  const BodyProps({
    this.insetsEmu = (91440, 45720, 91440, 45720),
    this.anchor = TextAnchor.top,
    this.wrap = true,
    this.fontScale = 1,
    this.lineSpaceReduction = 0,
  });

  final (double, double, double, double) insetsEmu;
  final TextAnchor anchor;
  final bool wrap;
  final double fontScale, lineSpaceReduction;
}

class TextBody {
  const TextBody({this.props = const BodyProps(), required this.paragraphs});

  final BodyProps props;
  final List<TextParagraph> paragraphs;
}

/// Space as a share of the line ([fraction], 1 = single) or in points.
sealed class Spacing {
  const Spacing();
}

class SpacingPercent extends Spacing {
  const SpacingPercent(this.fraction);
  final double fraction;
}

class SpacingPoints extends Spacing {
  const SpacingPoints(this.points);
  final double points;
}

class TextParagraph {
  const TextParagraph({
    this.align = TextAlign.left,
    this.level = 0,
    this.marginLeftEmu = 0,
    this.indentEmu = 0,
    this.lineSpacing,
    this.spaceBefore,
    this.spaceAfter,
    this.rtl = false,
    this.bullet,
    required this.runs,
    this.endSizePt = 18,
  });

  final TextAlign align;
  final int level;

  /// The text starts [marginLeftEmu] in; the first line (and its bullet) at
  /// [marginLeftEmu] + [indentEmu].
  final double marginLeftEmu, indentEmu;
  final Spacing? lineSpacing, spaceBefore, spaceAfter;
  final bool rtl;
  final Bullet? bullet;

  /// Runs of text in one style; a line break is a run of "\n".
  final List<TextRun> runs;

  /// The text size of an empty paragraph (its height).
  final double endSizePt;
}

class TextRun {
  const TextRun({
    required this.text,
    this.sizePt = 18,
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.strike = false,
    this.color = const Color(0xFF000000),
    this.font = 'Calibri',
    this.complexFont,
    this.baseline = 0,
    this.link,
  });

  final String text;
  final double sizePt;
  final bool bold, italic, underline, strike;
  final Color color;

  /// The font for Latin text, and for Arabic and other complex scripts.
  final String font;
  final String? complexFont;

  /// Raised (positive) or lowered, as a share of the size (0.3 = superscript).
  final double baseline;

  /// What clicking this text does in a slide show.
  final SlideLink? link;
}

/// What starts a paragraph of a list.
sealed class Bullet {
  const Bullet({this.font, this.color, this.sizePercent = 1});

  final String? font;
  final Color? color;
  final double sizePercent;
}

class CharBullet extends Bullet {
  const CharBullet(this.char, {super.font, super.color, super.sizePercent});
  final String char;
}

/// A numbered list: DrawingML's [scheme] (`arabicPeriod`, `alphaLcParenR`...),
/// the first number, and this paragraph's [number].
class NumberBullet extends Bullet {
  const NumberBullet(
    this.scheme, {
    this.startAt = 1,
    this.number = 1,
    super.font,
    super.color,
    super.sizePercent,
  });

  final String scheme;
  final int startAt, number;
}
