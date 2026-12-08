import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:archive/archive.dart';
import 'package:boarded/slides/pptx_parser.dart';
import 'package:boarded/slides/slide_model.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List bytes(String name) =>
    File('test/slides/data/$name.pptx').readAsBytesSync();

Deck parse(String name) => parsePptx(bytes(name));

const ns =
    'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
    'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" '
    'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"';
const rels =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

/// [deck] with these parts replaced, added ([parts]) or taken out ([drop]).
Uint8List edited(
  Uint8List deck, {
  Map<String, String> parts = const {},
  Set<String> drop = const {},
}) {
  final zip = ZipDecoder().decodeBytes(deck);
  final out = Archive();
  for (final f in zip) {
    if (drop.contains(f.name) || parts.containsKey(f.name)) continue;
    out.add(f);
  }
  parts.forEach((name, xml) => out.add(ArchiveFile.string(name, xml)));
  return Uint8List.fromList(ZipEncoder().encode(out));
}

String slide(String frame) =>
    '<p:sld $ns><p:cSld><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/>'
    '<p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/>$frame</p:spTree>'
    '</p:cSld></p:sld>';

String frame(String uri, String data) =>
    '<p:graphicFrame><p:nvGraphicFramePr><p:cNvPr id="4" name="Thing"/>'
    '<p:cNvGraphicFramePr/><p:nvPr/></p:nvGraphicFramePr><p:xfrm>'
    '<a:off x="914400" y="914400"/><a:ext cx="3657600" cy="2743200"/></p:xfrm>'
    '<a:graphic><a:graphicData uri="$uri">$data</a:graphicData></a:graphic>'
    '</p:graphicFrame>';

/// The layout relationship of slide 3 of `text.pptx`, kept when it changes.
String layoutRel() {
  final zip = ZipDecoder().decodeBytes(bytes('text'));
  final r = String.fromCharCodes(
    zip.findFile('ppt/slides/_rels/slide3.xml.rels')!.content,
  );
  return RegExp(r'<Relationship [^>]*slideLayout[^>]*/>').firstMatch(r)![0]!;
}

void main() {
  test('pictures: crop, one copy of a picture used twice', () {
    final deck = parse('pictures');
    final pics = deck.slides.single.elements.cast<PictureElement>();
    expect(pics, hasLength(4));
    expect(pics.elementAt(0).crop, isNull);
    expect(pics.elementAt(1).crop, const Rect.fromLTRB(0.1, 0, 0.8, 1));
    expect(pics.elementAt(0).image, pics.elementAt(1).image);
    expect(deck.images, hasLength(3));
    expect(pics.elementAt(2).image, endsWith('.jpg'));
  });

  test('a table: grid, merged cells, its style, a cell of its own', () {
    final t = parse('tables').slides.single.elements
        .whereType<TableElement>()
        .single;
    expect(t.columnsEmu, [2286000, 2286000, 2286000]);
    expect(t.rowsEmu, hasLength(4));
    expect(t.cells, hasLength(10));
    TableCell at(int r, int c) =>
        t.cells.singleWhere((x) => x.row == r && x.column == c);
    expect(at(1, 0).columnSpan, 2);
    expect(t.cells.where((x) => x.row == 1 && x.column == 1), isEmpty);
    expect(at(2, 2).rowSpan, 2);
    expect(t.cells.where((x) => x.row == 3 && x.column == 2), isEmpty);
    // Medium Style 2 - Accent 1: the header row in accent 1, white bold text.
    expect((at(0, 0).fill as SolidFill).color.toARGB32(), 0xFF4F81BD);
    final header = at(0, 0).text!.paragraphs.single.runs.single;
    expect(header.bold, isTrue);
    expect(header.color.toARGB32(), 0xFFFFFFFF);
    // Banded rows: the first data row is darker than the second.
    final band1 = (at(1, 0).fill as SolidFill).color;
    final band2 = (at(2, 0).fill as SolidFill).color;
    expect(band1.computeLuminance(), lessThan(band2.computeLuminance()));
    // A cell's own fill wins over the style.
    expect((at(3, 0).fill as SolidFill).color.toARGB32(), 0xFFFFFF00);
  });

  test('SmartArt: the drawing PowerPoint saved with it, as a group', () {
    const drawing =
        '<dsp:drawing xmlns:dsp="http://schemas.microsoft.com/office/drawing/2008/diagram" '
        'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"><dsp:spTree>'
        '<dsp:nvGrpSpPr><dsp:cNvPr id="0" name=""/><dsp:cNvGrpSpPr/></dsp:nvGrpSpPr>'
        '<dsp:grpSpPr/>'
        '<dsp:sp modelId="{1}"><dsp:nvSpPr><dsp:cNvPr id="0" name=""/><dsp:cNvSpPr/></dsp:nvSpPr>'
        '<dsp:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="1000000" cy="1000000"/></a:xfrm>'
        '<a:prstGeom prst="roundRect"><a:avLst/></a:prstGeom><a:solidFill><a:srgbClr val="4F81BD"/></a:solidFill></dsp:spPr>'
        '<dsp:txBody><a:bodyPr/><a:lstStyle/><a:p><a:r><a:t>One</a:t></a:r></a:p></dsp:txBody></dsp:sp>'
        '<dsp:sp modelId="{2}"><dsp:nvSpPr><dsp:cNvPr id="0" name=""/><dsp:cNvSpPr/></dsp:nvSpPr>'
        '<dsp:spPr><a:xfrm><a:off x="1200000" y="0"/><a:ext cx="1000000" cy="1000000"/></a:xfrm>'
        '<a:prstGeom prst="roundRect"><a:avLst/></a:prstGeom></dsp:spPr></dsp:sp>'
        '<dsp:sp modelId="{3}"><dsp:nvSpPr><dsp:cNvPr id="0" name=""/><dsp:cNvSpPr/></dsp:nvSpPr>'
        '<dsp:spPr><a:xfrm><a:off x="2400000" y="0"/><a:ext cx="1000000" cy="1000000"/></a:xfrm>'
        '<a:prstGeom prst="roundRect"><a:avLst/></a:prstGeom></dsp:spPr></dsp:sp>'
        '</dsp:spTree></dsp:drawing>';
    const data =
        '<dgm:dataModel xmlns:dgm="http://schemas.openxmlformats.org/drawingml/2006/diagram" '
        'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"><dgm:ptLst/>'
        '<dgm:extLst><a:ext uri="http://schemas.microsoft.com/office/drawing/2008/diagram">'
        '<dsp:dataModelExt xmlns:dsp="http://schemas.microsoft.com/office/drawing/2008/diagram" '
        'relId="rIdDraw" minVer="http://schemas.openxmlformats.org/drawingml/2006/diagram"/>'
        '</a:ext></dgm:extLst></dgm:dataModel>';
    final deck = edited(
      bytes('text'),
      parts: {
        'ppt/slides/slide3.xml': slide(
          frame(
            'http://schemas.openxmlformats.org/drawingml/2006/diagram',
            '<dgm:relIds xmlns:dgm="http://schemas.openxmlformats.org/drawingml/2006/diagram" '
                'r:dm="rIdDm" r:lo="rIdLo" r:qs="rIdQs" r:cs="rIdCs"/>',
          ),
        ),
        'ppt/slides/_rels/slide3.xml.rels':
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '${layoutRel()}'
            '<Relationship Id="rIdDm" Type="$rels/diagramData" Target="../diagrams/data1.xml"/>'
            '<Relationship Id="rIdDraw" Type="http://schemas.microsoft.com/office/2007/relationships/diagramDrawing" Target="../diagrams/drawing1.xml"/>'
            '</Relationships>',
        'ppt/diagrams/data1.xml': data,
        'ppt/diagrams/drawing1.xml': drawing,
      },
    );
    final group = parsePptx(deck).slides[2].elements.single as GroupElement;
    expect(group.box, const Rect.fromLTWH(914400, 914400, 3657600, 2743200));
    expect(group.childBox, const Rect.fromLTWH(0, 0, 3657600, 2743200));
    expect(group.children, hasLength(3));
    final first = group.children.first as ShapeElement;
    expect((first.fill as SolidFill).color.toARGB32(), 0xFF4F81BD);
    expect(first.text!.paragraphs.single.runs.single.text, 'One');
  });

  test('a chart without a saved picture is a labelled box', () {
    final deck = edited(
      bytes('text'),
      parts: {
        'ppt/slides/slide3.xml': slide(
          frame(
            'http://schemas.openxmlformats.org/drawingml/2006/chart',
            '<c:chart xmlns:c="http://schemas.openxmlformats.org/drawingml/2006/chart" r:id="rId9"/>',
          ),
        ),
      },
    );
    final missing = parsePptx(deck).slides[2].elements.single as MissingElement;
    expect(missing.label, 'Chart');
    expect(missing.box, const Rect.fromLTWH(914400, 914400, 3657600, 2743200));
  });

  test('a fallback picture is used for what cannot be drawn', () {
    // An equation: PowerPoint saves a picture of it as the fallback.
    final zip = ZipDecoder().decodeBytes(bytes('pictures'));
    final rels = String.fromCharCodes(
      zip.findFile('ppt/slides/_rels/slide1.xml.rels')!.content,
    );
    final pictureRel = RegExp(r'Id="(rId\d+)"[^>]*image').firstMatch(rels)![1]!;
    final deck = edited(
      bytes('pictures'),
      parts: {
        'ppt/slides/slide1.xml': slide(
          '<mc:AlternateContent xmlns:mc="http://schemas.openxmlformats.org/markup-compatibility/2006">'
          '<mc:Choice xmlns:a14="http://schemas.microsoft.com/office/drawing/2010/main" Requires="a14">'
          '<p:sp><p:nvSpPr><p:cNvPr id="2" name="Equation"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr>'
          '<p:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="100" cy="100"/></a:xfrm></p:spPr></p:sp>'
          '</mc:Choice><mc:Fallback>'
          '<p:sp><p:nvSpPr><p:cNvPr id="2" name="Equation"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr>'
          '<p:spPr><a:xfrm><a:off x="914400" y="914400"/><a:ext cx="1828800" cy="914400"/></a:xfrm>'
          '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom>'
          '<a:blipFill><a:blip r:embed="$pictureRel"/><a:stretch><a:fillRect/></a:stretch></a:blipFill>'
          '</p:spPr></p:sp></mc:Fallback></mc:AlternateContent>',
        ),
      },
    );
    final shape = parsePptx(deck).slides.single.elements.single as ShapeElement;
    expect(shape.box.left, 914400);
    expect(shape.fill, isA<PictureFill>());
  });

  test('a slide part that is missing: that slide is marked, the rest read', () {
    final deck = parsePptx(
      edited(bytes('hidden'), drop: {'ppt/slides/slide3.xml'}),
    );
    expect(deck.slides, hasLength(2));
    final marked = deck.slides[1].elements.single as MissingElement;
    expect(marked.label, 'Slide');
    expect(marked.box, Offset.zero & deck.size);
    expect(deck.slides[0].elements, isNotEmpty);
  });
}
