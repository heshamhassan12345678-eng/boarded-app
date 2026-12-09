import 'dart:typed_data';
import 'dart:ui' show Offset, Rect;

import 'package:xml/xml.dart';

import 'drawingml.dart';
import 'ooxml.dart';
import 'pptx_package.dart';
import 'slide_model.dart';
import 'tables.dart';
import 'text_styles.dart';
import 'theme.dart';

/// Reads a whole PowerPoint into Boarded's slide model. Pure Dart: it runs in
/// a background isolate. Throws a [SlideFileException] for files that are not
/// PowerPoints; anything inside that cannot be read is left out or marked.
Deck parsePptx(Uint8List bytes) {
  final p = PptxPackage.read(bytes);
  final parts = slideParts(p);
  final reader = _DeckReader(p, {
    for (final (i, part) in parts.indexed) part: i,
  });
  return Deck(
    size: slideSizeEmu(p),
    slides: [for (final part in parts) reader.slide(part)],
    images: reader.images,
  );
}

/// What the `a:hlinkClick` [click] of [owner] does, if Boarded can do it:
/// PowerPoint's jumps (next, previous, first, last, last viewed, end of the
/// show), a jump to one of the slides shown ([slideIndex]: part to index), or
/// a web page or e-mail address. Macros, programs, sounds, other files and
/// other presentations do nothing in Boarded.
SlideLink? readSlideLink(
  PptxPackage p,
  String owner,
  XmlElement? click,
  Map<String, int> slideIndex,
) {
  if (click == null) return null;
  final action = attr(click, 'action') ?? '';
  final rel = relAttr(click, 'id');
  if (action.startsWith('ppaction://hlinkshowjump')) {
    final jump = Uri.tryParse(action)?.queryParameters['jump'];
    return switch (jump) {
      'nextslide' => const JumpLink(SlideJump.next),
      'previousslide' => const JumpLink(SlideJump.previous),
      'firstslide' => const JumpLink(SlideJump.first),
      'lastslide' => const JumpLink(SlideJump.last),
      'lastslideviewed' => const JumpLink(SlideJump.lastViewed),
      'endshow' => const JumpLink(SlideJump.end),
      _ => null,
    };
  }
  if (action == 'ppaction://hlinksldjump') {
    final index = slideIndex[p.target(owner, rel)];
    return index == null ? null : SlideIndexLink(index);
  }
  if (action.isEmpty && rel != null && rel.isNotEmpty) {
    final r = p.rels(owner)[rel];
    if (r == null || !r.external) return null;
    final scheme = Uri.tryParse(r.target)?.scheme.toLowerCase();
    if (scheme == 'http' || scheme == 'https' || scheme == 'mailto') {
      return WebLink(r.target);
    }
  }
  return null;
}

/// A shape's own `a:hlinkClick` (in its `p:cNvPr`), if any.
XmlElement? clickOf(XmlElement shape) {
  for (final nv in ['nvSpPr', 'nvPicPr', 'nvGrpSpPr', 'nvCxnSpPr']) {
    final click = at(shape, [nv, 'cNvPr', 'hlinkClick']);
    if (click != null) return click;
  }
  return null;
}

/// Where a shape tree comes from; placeholders are drawn only on slides.
enum _Level { slide, layout, master }

class _DeckReader {
  _DeckReader(this.p, this.slideIndex);

  final PptxPackage p;

  /// The slides shown: part path to index.
  final Map<String, int> slideIndex;

  SlideLink? link(String owner, XmlElement? click) =>
      readSlideLink(p, owner, click, slideIndex);
  final Map<String, Uint8List> images = {};
  late final size = slideSizeEmu(p);

  /// The presentation's table styles (`ppt/tableStyles.xml`).
  late final XmlElement? tableStyles = root(
    related(p.presentationPart, 'tableStyles'),
  );

  String? related(String? part, String type) {
    if (part == null) return null;
    for (final r in p.rels(part).values) {
      if (!r.external && r.type.endsWith('/$type')) return r.target;
    }
    return null;
  }

  XmlElement? root(String? part) =>
      part == null ? null : p.xml(part)?.rootElement;

  /// Keeps the picture [rel] of [part]; its key in [images].
  String? keep(String part, String? rel) {
    final target = p.target(part, rel);
    if (target == null) return null;
    if (images.containsKey(target)) return target;
    final bytes = p.bytes(target);
    if (bytes == null) return null;
    images[target] = bytes;
    return target;
  }

  SlideModel slide(String part) {
    final slide = root(part);
    if (slide == null) {
      return SlideModel(
        elements: [MissingElement(box: Offset.zero & size, label: 'Slide')],
      );
    }
    final layoutPart = related(part, 'slideLayout');
    final masterPart = related(layoutPart, 'slideMaster');
    final layout = root(layoutPart), master = root(masterPart);
    final theme = root(related(masterPart, 'theme'));
    var map = colourMap(child(master, 'clrMap'));
    for (final e in [layout, slide]) {
      final over = at(e, ['clrMapOvr', 'overrideClrMapping']);
      if (over != null) map = {...map, ...colourMap(over)};
    }
    final colours = ColorContext(scheme: themeColours(theme), map: map);
    final formats = at(theme, ['themeElements', 'fmtScheme']);
    DrawingContext ctx(String owner) => DrawingContext(
      colours: colours,
      formats: formats,
      keepImage: (rel) => keep(owner, rel),
      readLink: (click) => link(owner, click),
    );

    Fill? background;
    for (final (e, owner) in [
      (slide, part),
      (layout, layoutPart),
      (master, masterPart),
    ]) {
      final bg = at(e, ['cSld', 'bg']);
      if (bg == null || owner == null) continue;
      background =
          readFill(child(bg, 'bgPr'), ctx(owner)) ??
          refFill(child(bg, 'bgRef'), ctx(owner));
      break;
    }

    final tree = _TreeReader(
      this,
      layout: layout,
      master: master,
      fonts: ThemeFonts.of(theme),
      defaultText: child(root(p.presentationPart), 'defaultTextStyle'),
    );
    final showMaster = boolAttr(slide, 'showMasterSp', true);
    return SlideModel(
      background: background,
      elements: [
        if (showMaster &&
            boolAttr(layout, 'showMasterSp', true) &&
            masterPart != null)
          ...tree.read(
            at(master, ['cSld', 'spTree']),
            _Level.master,
            ctx(masterPart),
            masterPart,
          ),
        if (showMaster && layoutPart != null)
          ...tree.read(
            at(layout, ['cSld', 'spTree']),
            _Level.layout,
            ctx(layoutPart),
            layoutPart,
          ),
        ...tree.read(
          at(slide, ['cSld', 'spTree']),
          _Level.slide,
          ctx(part),
          part,
        ),
      ],
    );
  }
}

/// Reads shape trees, finding what a slide's placeholder takes from its
/// layout and master.
class _TreeReader {
  _TreeReader(
    this.deck, {
    required this.layout,
    required this.master,
    required this.fonts,
    required this.defaultText,
  });

  final _DeckReader deck;
  final XmlElement? layout, master;
  final ThemeFonts fonts;

  /// The presentation's `p:defaultTextStyle`.
  final XmlElement? defaultText;

  /// The elements of a shape tree (or of a group) that [owner] holds.
  List<SlideElement> read(
    XmlElement? tree,
    _Level level,
    DrawingContext ctx,
    String owner,
  ) {
    final out = <SlideElement>[];
    for (final e in tree?.childElements ?? const <XmlElement>[]) {
      switch (e.name.local) {
        case 'sp' || 'cxnSp':
          out.addAll([?_shape(e, level, ctx)]);
        case 'grpSp':
          out.addAll([?_group(e, level, ctx, owner)]);
        case 'pic':
          out.addAll([?_picture(e, level, ctx)]);
        case 'graphicFrame':
          out.addAll([?_frame(e, level, ctx, owner)]);
        case 'AlternateContent':
          // What a newer PowerPoint adds (equations, ink...) comes with a
          // fallback older readers draw: so does Boarded.
          out.addAll(read(child(e, 'Fallback'), level, ctx, owner));
      }
    }
    return out;
  }

  SlideElement? _group(
    XmlElement e,
    _Level level,
    DrawingContext ctx,
    String owner,
  ) {
    final props = child(e, 'grpSpPr');
    final place = placementOf(child(props, 'xfrm'));
    final inner = ctx.copyWith(groupFill: readFill(props, ctx));
    final children = read(e, level, inner, owner);
    if (place == null || children.isEmpty) return null;
    return GroupElement(
      box: place.box,
      rotation: place.rotation,
      flipH: place.flipH,
      flipV: place.flipV,
      link: ctx.readLink(clickOf(e)),
      childBox: place.childBox ?? place.box,
      children: children,
    );
  }

  SlideElement? _shape(XmlElement e, _Level level, DrawingContext ctx) {
    final ph = placeholderOf(e);
    if (ph != null && level != _Level.slide) return null;
    // The shape, then (for a placeholder) its layout's and master's.
    final chain = [e, ...?(ph == null ? null : _inherited(ph))];
    final props = [for (final s in chain) _props(s)];
    final place = props.map((p) => placementOf(child(p, 'xfrm'))).nonNulls;
    if (place.isEmpty) return null;
    final where = place.first;
    final style = chain.map((s) => child(s, 'style')).nonNulls.firstOrNull;
    Fill? fill;
    for (final p in props) {
      fill = readFill(p, ctx);
      if (fill != null) break;
    }
    var outline = refOutline(child(style, 'lnRef'), ctx);
    for (final p in props.reversed) {
      outline = readOutline(child(p, 'ln'), ctx, outline);
    }
    final TextSources sources;
    if (ph == null) {
      sources = TextSources(
        lists: [?defaultText],
        fontRef: child(style, 'fontRef'),
      );
    } else {
      final kind = switch (_masterType(_typeOf(ph, chain))) {
        'title' => 'titleStyle',
        'body' => 'bodyStyle',
        _ => 'otherStyle',
      };
      sources = TextSources(
        bodies: [for (final s in chain.skip(1)) ?child(s, 'txBody')],
        lists: [
          ?at(master, ['txStyles', kind]),
          ?defaultText,
        ],
        fontRef: child(style, 'fontRef'),
      );
    }
    return ShapeElement(
      box: where.box,
      rotation: where.rotation,
      flipH: where.flipH,
      flipV: where.flipV,
      link: ctx.readLink(clickOf(e)),
      geometry:
          props.map(geometryOf).nonNulls.firstOrNull ??
          const PresetGeometry('rect'),
      fill: fill ?? refFill(child(style, 'fillRef'), ctx) ?? const NoFill(),
      outline: outline,
      text: readText(child(e, 'txBody'), sources, ctx, fonts),
    );
  }

  SlideElement? _picture(XmlElement e, _Level level, DrawingContext ctx) {
    final ph = placeholderOf(e);
    if (ph != null && level != _Level.slide) return null;
    final chain = [e, ...?(ph == null ? null : _inherited(ph))];
    final place = chain
        .map((s) => placementOf(child(_props(s), 'xfrm')))
        .nonNulls
        .firstOrNull;
    if (place == null) return null;
    final blipFill = child(e, 'blipFill');
    final key = ctx.keepImage(relAttr(child(blipFill, 'blip'), 'embed'));
    if (key == null) {
      return MissingElement(box: place.box, label: 'Picture');
    }
    final lower = key.toLowerCase();
    if (lower.endsWith('.emf') || lower.endsWith('.wmf')) {
      return MissingElement(box: place.box, label: 'Picture (EMF)');
    }
    final props = _props(e);
    return PictureElement(
      box: place.box,
      rotation: place.rotation,
      flipH: place.flipH,
      flipV: place.flipV,
      link: ctx.readLink(clickOf(e)),
      image: key,
      crop: cropOf(child(blipFill, 'srcRect')),
      geometry: geometryOf(props) ?? const PresetGeometry('rect'),
      outline: readOutline(
        child(props, 'ln'),
        ctx,
        refOutline(at(e, ['style', 'lnRef']), ctx),
      ),
    );
  }

  /// A graphic frame: a table, SmartArt, a chart or an embedded object.
  SlideElement? _frame(
    XmlElement e,
    _Level level,
    DrawingContext ctx,
    String owner,
  ) {
    final place = placementOf(child(e, 'xfrm'));
    if (place == null) return null;
    final data = at(e, ['graphic', 'graphicData']);
    final uri = attr(data, 'uri') ?? '';
    if (uri.endsWith('/table') && child(data, 'tbl') != null) {
      return readTable(
        child(data, 'tbl')!,
        place.box,
        ctx,
        styles: deck.tableStyles,
        textDefaults: [?defaultText],
        fonts: fonts,
      );
    }
    if (uri.endsWith('/diagram')) {
      return _smartArt(data!, place.box, ctx, owner) ??
          MissingElement(box: place.box, label: 'SmartArt');
    }
    if (uri.endsWith('/chart')) {
      return MissingElement(box: place.box, label: 'Chart');
    }
    if (uri.endsWith('/ole')) {
      // Embedded objects keep a picture of themselves.
      final pic = descendantsNamed(data!, 'pic').firstOrNull;
      final key = ctx.keepImage(
        relAttr(at(pic, ['blipFill', 'blip']), 'embed'),
      );
      if (key != null) {
        return PictureElement(box: place.box, image: key);
      }
      return MissingElement(box: place.box, label: 'Embedded object');
    }
    return MissingElement(box: place.box, label: 'Object');
  }

  /// SmartArt as the shapes PowerPoint saved for it (`dsp:drawing`), in a
  /// group the size of its frame.
  SlideElement? _smartArt(
    XmlElement data,
    Rect box,
    DrawingContext ctx,
    String owner,
  ) {
    final ids = child(data, 'relIds');
    final model = deck.p.target(owner, relAttr(ids, 'dm'));
    final ext = model == null
        ? null
        : descendantsNamed(deck.p.xml(model)!, 'dataModelExt').firstOrNull;
    // The drawing hangs off the slide: by the data model's pointer, else the
    // slide's only diagram drawing.
    final drawing =
        deck.p.target(owner, attr(ext, 'relId')) ??
        deck.related(owner, 'diagramDrawing');
    final tree = at(deck.root(drawing), ['spTree']);
    if (drawing == null || tree == null) return null;
    final children = read(
      tree,
      _Level.slide,
      ctx.copyWith(
        keepImage: (rel) => deck.keep(drawing, rel),
        readLink: (click) => deck.link(drawing, click),
      ),
      drawing,
    );
    if (children.isEmpty) return null;
    return GroupElement(
      box: box,
      childBox: Rect.fromLTWH(0, 0, box.width, box.height),
      children: children,
    );
  }

  /// A placeholder's type: its own, else the layout placeholder's it follows.
  static String _typeOf(XmlElement ph, List<XmlElement> chain) =>
      attr(ph, 'type') ??
      chain
          .skip(1)
          .map(placeholderOf)
          .map((p) => attr(p, 'type'))
          .nonNulls
          .firstOrNull ??
      'obj';

  static XmlElement? _props(XmlElement shape) => child(shape, 'spPr');

  /// The layout's and the master's shapes a slide placeholder takes after.
  List<XmlElement> _inherited(XmlElement ph) {
    final inLayout = findPlaceholder(
      layout,
      type: attr(ph, 'type') ?? 'obj',
      idx: attr(ph, 'idx'),
    );
    final type = attr(inLayout == null ? ph : placeholderOf(inLayout), 'type');
    final inMaster = findPlaceholder(master, type: _masterType(type ?? 'obj'));
    return [?inLayout, ?inMaster];
  }
}

/// The `p:ph` of a shape, if it is a placeholder.
XmlElement? placeholderOf(XmlElement shape) {
  for (final nv in ['nvSpPr', 'nvPicPr', 'nvGraphicFramePr', 'nvCxnSpPr']) {
    final ph = at(shape, [nv, 'nvPr', 'ph']);
    if (ph != null) return ph;
  }
  return null;
}

/// The master placeholder kind a layout or slide placeholder of [type]
/// takes its look from.
String _masterType(String type) => switch (type) {
  'ctrTitle' || 'title' => 'title',
  'dt' || 'ftr' || 'sldNum' => type,
  _ => 'body',
};

/// The placeholder in [root]'s shape tree with index [idx] (first), or of
/// [type] (titles match each other).
XmlElement? findPlaceholder(XmlElement? root, {String? type, String? idx}) {
  final tree = at(root, ['cSld', 'spTree']);
  if (tree == null) return null;
  final all = [
    for (final s in descendantsNamed(tree, 'sp'))
      if (placeholderOf(s) case final ph?) (s, ph),
  ];
  if (idx != null) {
    for (final (s, ph) in all) {
      if (attr(ph, 'idx') == idx) return s;
    }
  }
  if (type == null) return null;
  for (final (s, ph) in all) {
    if ((attr(ph, 'type') ?? 'obj') == type) return s;
  }
  const titles = {'title', 'ctrTitle'};
  if (titles.contains(type)) {
    for (final (s, ph) in all) {
      if (titles.contains(attr(ph, 'type'))) return s;
    }
  }
  return null;
}
