import 'dart:ui' show Rect;

import 'package:xml/xml.dart';

import 'drawingml.dart';
import 'ooxml.dart';
import 'slide_model.dart';
import 'text_styles.dart';

/// Reads a table (`a:tbl`) placed in [box], styled by its table style: from
/// the presentation's `tableStyles.xml` ([styles]), else the one built in
/// here (PowerPoint's default, which files from other apps often name without
/// defining).
TableElement readTable(
  XmlElement tbl,
  Rect box,
  DrawingContext ctx, {
  required XmlElement? styles,
  required List<XmlElement> textDefaults,
  required ThemeFonts fonts,
}) {
  final columns = [
    for (final c in childrenNamed(child(tbl, 'tblGrid'), 'gridCol'))
      intAttr(c, 'w', 0).toDouble(),
  ];
  final rows = childrenNamed(tbl, 'tr').toList();
  final heights = [for (final r in rows) intAttr(r, 'h', 0).toDouble()];
  final props = child(tbl, 'tblPr');
  bool flag(String name) => boolAttr(props, name, false);
  final style = _style(_styleId(props), styles);
  final firstRow = flag('firstRow'), lastRow = flag('lastRow');
  final firstCol = flag('firstCol'), lastCol = flag('lastCol');

  /// The style's parts that apply to a cell, weakest first.
  List<XmlElement> partsFor(int r, int c) {
    final dataRow = r - (firstRow ? 1 : 0), dataCol = c - (firstCol ? 1 : 0);
    return [
      ?child(style, 'wholeTbl'),
      if (flag('bandCol') && dataCol >= 0)
        ?child(style, dataCol.isEven ? 'band1V' : 'band2V'),
      if (flag('bandRow') && dataRow >= 0)
        ?child(style, dataRow.isEven ? 'band1H' : 'band2H'),
      if (firstCol && c == 0) ?child(style, 'firstCol'),
      if (lastCol && c == columns.length - 1) ?child(style, 'lastCol'),
      if (firstRow && r == 0) ?child(style, 'firstRow'),
      if (lastRow && r == rows.length - 1) ?child(style, 'lastRow'),
    ];
  }

  final cells = <TableCell>[];
  for (var r = 0; r < rows.length; r++) {
    var c = 0;
    for (final tc in childrenNamed(rows[r], 'tc')) {
      final column = c++;
      if (boolAttr(tc, 'hMerge', false) || boolAttr(tc, 'vMerge', false)) {
        continue;
      }
      final colSpan = intAttr(tc, 'gridSpan', 1);
      final rowSpan = intAttr(tc, 'rowSpan', 1);
      final parts = partsFor(r, column);
      final tcPr = child(tc, 'tcPr');

      Fill fill = const NoFill();
      for (final part in parts) {
        final tcStyle = child(part, 'tcStyle');
        fill =
            readFill(child(tcStyle, 'fill'), ctx) ??
            refFill(child(tcStyle, 'fillRef'), ctx) ??
            fill;
      }
      fill = readFill(tcPr, ctx) ?? fill;

      Outline? border(String outer, String inner, bool atEdge, String own) {
        Outline? o;
        for (final part in parts) {
          final b = at(part, ['tcStyle', 'tcBdr', atEdge ? outer : inner]);
          if (b == null) continue;
          o =
              readOutline(child(b, 'ln'), ctx, null) ??
              refOutline(child(b, 'lnRef'), ctx) ??
              o;
        }
        return readOutline(child(tcPr, own), ctx, o);
      }

      final lastColumn = column + colSpan >= columns.length;
      final lastRowHere = r + rowSpan >= rows.length;
      cells.add(
        TableCell(
          row: r,
          column: column,
          rowSpan: rowSpan,
          columnSpan: colSpan,
          fill: fill,
          left: border('left', 'insideV', column == 0, 'lnL'),
          right: border('right', 'insideV', lastColumn, 'lnR'),
          top: border('top', 'insideH', r == 0, 'lnT'),
          bottom: border('bottom', 'insideH', lastRowHere, 'lnB'),
          insetsEmu: (
            intAttr(tcPr, 'marL', 91440).toDouble(),
            intAttr(tcPr, 'marT', 45720).toDouble(),
            intAttr(tcPr, 'marR', 91440).toDouble(),
            intAttr(tcPr, 'marB', 45720).toDouble(),
          ),
          anchor: switch (attr(tcPr, 'anchor')) {
            'ctr' => TextAnchor.middle,
            'b' => TextAnchor.bottom,
            _ => TextAnchor.top,
          },
          text: readText(
            child(tc, 'txBody'),
            TextSources(lists: [?_textStyle(parts), ...textDefaults]),
            ctx,
            fonts,
          ),
        ),
      );
    }
  }
  return TableElement(
    box: box,
    columnsEmu: columns,
    rowsEmu: heights,
    cells: cells,
  );
}

String? _styleId(XmlElement? props) =>
    child(props, 'tableStyleId')?.innerText.trim();

XmlElement? _style(String? id, XmlElement? styles) {
  if (id == null) return null;
  for (final s in childrenNamed(styles, 'tblStyle')) {
    if (attr(s, 'styleId') == id) return s;
  }
  final builtIn = _builtIn[id];
  return builtIn == null ? null : XmlDocument.parse(builtIn).rootElement;
}

/// The table style's text settings for a cell (bold, italic, colour) as a
/// list style its text can take them from.
XmlElement? _textStyle(List<XmlElement> parts) {
  String? bold, italic;
  XmlElement? colour;
  for (final part in parts) {
    final t = child(part, 'tcTxStyle');
    if (t == null) continue;
    bold = attr(t, 'b') ?? bold;
    italic = attr(t, 'i') ?? italic;
    for (final c in t.childElements) {
      if (c.name.local != 'fontRef' && c.name.local != 'font') colour = c;
    }
  }
  if (bold == null && italic == null && colour == null) return null;
  String flag(String name, String? v) =>
      v == null ? '' : ' $name="${v == 'on' || v == '1' ? 1 : 0}"';
  final fill = colour == null
      ? ''
      : '<a:solidFill>${colour.toXmlString()}</a:solidFill>';
  final level =
      '<a:defRPr${flag('b', bold)}${flag('i', italic)}>$fill</a:defRPr>';
  return XmlDocument.parse(
    '<a:lstStyle xmlns:a="$_a">'
    '${[for (var i = 1; i <= 9; i++) '<a:lvl${i}pPr>$level</a:lvl${i}pPr>'].join()}'
    '</a:lstStyle>',
  ).rootElement;
}

const _a = 'http://schemas.openxmlformats.org/drawingml/2006/main';

String _ln(String w, String colour) =>
    '<a:ln w="$w" cmpd="sng"><a:solidFill><a:schemeClr val="$colour"/>'
    '</a:solidFill></a:ln>';

String _solid(String colour, [String mod = '']) =>
    '<a:fill><a:solidFill><a:schemeClr val="$colour">$mod</a:schemeClr>'
    '</a:solidFill></a:fill>';

const _headerText =
    '<a:tcTxStyle b="on"><a:fontRef idx="minor"><a:prstClr val="black"/>'
    '</a:fontRef><a:schemeClr val="lt1"/></a:tcTxStyle>';

/// PowerPoint's default table style, "Medium Style 2 - Accent 1".
final _builtIn = {
  '{5C22544A-7EE6-4342-B048-85BDC9FD1C3A}':
      '<a:tblStyle xmlns:a="$_a" styleId="{5C22544A-7EE6-4342-B048-85BDC9FD1C3A}" '
      'styleName="Medium Style 2 - Accent 1">'
      '<a:wholeTbl><a:tcTxStyle><a:fontRef idx="minor"><a:prstClr val="black"/>'
      '</a:fontRef><a:schemeClr val="dk1"/></a:tcTxStyle><a:tcStyle><a:tcBdr>'
      '${[
        for (final side in ['left', 'right', 'top', 'bottom', 'insideH', 'insideV']) '<a:$side>${_ln('12700', 'lt1')}</a:$side>',
      ].join()}'
      '</a:tcBdr>${_solid('accent1', '<a:tint val="20000"/>')}</a:tcStyle></a:wholeTbl>'
      '<a:band1H><a:tcStyle><a:tcBdr/>${_solid('accent1', '<a:tint val="40000"/>')}'
      '</a:tcStyle></a:band1H><a:band2H><a:tcStyle><a:tcBdr/></a:tcStyle></a:band2H>'
      '<a:band1V><a:tcStyle><a:tcBdr/>${_solid('accent1', '<a:tint val="40000"/>')}'
      '</a:tcStyle></a:band1V><a:band2V><a:tcStyle><a:tcBdr/></a:tcStyle></a:band2V>'
      '<a:lastCol>$_headerText<a:tcStyle><a:tcBdr/>${_solid('accent1')}</a:tcStyle></a:lastCol>'
      '<a:firstCol>$_headerText<a:tcStyle><a:tcBdr/>${_solid('accent1')}</a:tcStyle></a:firstCol>'
      '<a:lastRow>$_headerText<a:tcStyle><a:tcBdr><a:top>${_ln('38100', 'lt1')}</a:top>'
      '</a:tcBdr>${_solid('accent1')}</a:tcStyle></a:lastRow>'
      '<a:firstRow>$_headerText<a:tcStyle><a:tcBdr><a:bottom>${_ln('38100', 'lt1')}'
      '</a:bottom></a:tcBdr>${_solid('accent1')}</a:tcStyle></a:firstRow>'
      '</a:tblStyle>',
};
