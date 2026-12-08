import 'dart:typed_data';

import 'package:xml/xml.dart';

import 'drawingml.dart';
import 'ooxml.dart';
import 'pptx_package.dart';
import 'slide_model.dart';
import 'text_styles.dart';
import 'theme.dart';

/// Reads a whole PowerPoint into Boarded's slide model. Pure Dart: it runs in
/// a background isolate. Throws a [SlideFileException] for files that are not
/// PowerPoints; anything inside that cannot be read is left out or marked.
Deck parsePptx(Uint8List bytes) {
  final p = PptxPackage.read(bytes);
  final reader = _DeckReader(p);
  return Deck(
    size: slideSizeEmu(p),
    slides: [for (final part in slideParts(p)) reader.slide(part)],
    images: reader.images,
  );
}

/// Where a shape tree comes from; placeholders are drawn only on slides.
enum _Level { slide, layout, master }

class _DeckReader {
  _DeckReader(this.p);

  final PptxPackage p;
  final Map<String, Uint8List> images = {};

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
    if (slide == null) return const SlideModel(elements: []);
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
          ),
        if (showMaster && layoutPart != null)
          ...tree.read(
            at(layout, ['cSld', 'spTree']),
            _Level.layout,
            ctx(layoutPart),
          ),
        ...tree.read(at(slide, ['cSld', 'spTree']), _Level.slide, ctx(part)),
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

  List<SlideElement> read(XmlElement? tree, _Level level, DrawingContext ctx) {
    final out = <SlideElement>[];
    for (final e in tree?.childElements ?? const <XmlElement>[]) {
      final element = switch (e.name.local) {
        'sp' || 'cxnSp' => _shape(e, level, ctx),
        'grpSp' => _group(e, level, ctx),
        _ => null,
      };
      if (element != null) out.add(element);
    }
    return out;
  }

  SlideElement? _group(XmlElement e, _Level level, DrawingContext ctx) {
    final props = child(e, 'grpSpPr');
    final place = placementOf(child(props, 'xfrm'));
    final inner = ctx.copyWith(groupFill: readFill(props, ctx));
    final children = read(e, level, inner);
    if (place == null || children.isEmpty) return null;
    return GroupElement(
      box: place.box,
      rotation: place.rotation,
      flipH: place.flipH,
      flipV: place.flipV,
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
      geometry:
          props.map(geometryOf).nonNulls.firstOrNull ??
          const PresetGeometry('rect'),
      fill: fill ?? refFill(child(style, 'fillRef'), ctx) ?? const NoFill(),
      outline: outline,
      text: readText(child(e, 'txBody'), sources, ctx, fonts),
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
