import 'dart:io';
import 'dart:ui' as ui;

import 'package:boarded/drawing/edit_requests.dart';
import 'package:boarded/drawing/selection.dart';
import 'package:boarded/pdf/pdf_notes_store.dart';
import 'package:boarded/slides/pptx_parser.dart';
import 'package:boarded/slides/slide_deck.dart';
import 'package:boarded/slides/slide_links.dart';
import 'package:boarded/slides/slide_model.dart';
import 'package:boarded/slides/slide_pane.dart';
import 'package:boarded/slides/slide_session.dart';
import 'package:boarded/tools/tool.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'parser_objects_test.dart' show bytes, edited, layoutRel, ns, rels;

const _inch = 914400; // EMU, in the XML
const _emu = 914400.0; // an inch, in EMU

String _xfrm(int x, int y, int w, int h) =>
    '<a:xfrm><a:off x="$x" y="$y"/><a:ext cx="$w" cy="$h"/></a:xfrm>';

String _shape(int id, String click, {String xfrm = '', String text = ''}) =>
    '<p:sp><p:nvSpPr><p:cNvPr id="$id" name="S$id">$click</p:cNvPr>'
    '<p:cNvSpPr/><p:nvPr/></p:nvSpPr><p:spPr>'
    '${xfrm.isEmpty ? _xfrm(id * _inch, 0, _inch, _inch) : xfrm}'
    '<a:prstGeom prst="actionButtonForwardNext"><a:avLst/></a:prstGeom>'
    '</p:spPr>$text</p:sp>';

String _jump(String to) =>
    '<a:hlinkClick r:id="" action="ppaction://hlinkshowjump?jump=$to"/>';

/// `text.pptx` with its third slide's shapes replaced by [shapes], and these
/// relationships: rId10 the first slide, rId11 a web page, rId12 a program.
SlideModel _slideWith(String shapes) {
  final slide =
      '<p:sld $ns><p:cSld><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/>'
      '<p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/>$shapes</p:spTree>'
      '</p:cSld></p:sld>';
  final slideRels =
      '<?xml version="1.0" encoding="UTF-8"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '${layoutRel()}'
      '<Relationship Id="rId10" Type="$rels/slide" Target="slide1.xml"/>'
      '<Relationship Id="rId11" Type="$rels/hyperlink" '
      'Target="https://example.org/lesson" TargetMode="External"/>'
      '<Relationship Id="rId12" Type="$rels/hyperlink" '
      'Target="file:///C:/game.exe" TargetMode="External"/>'
      '</Relationships>';
  final deck = parsePptx(
    edited(
      bytes('text'),
      parts: {
        'ppt/slides/slide3.xml': slide,
        'ppt/slides/_rels/slide3.xml.rels': slideRels,
      },
    ),
  );
  return deck.slides[2];
}

/// A deck made in the test, 16:9, with [slides].
Deck _deck(List<SlideModel> slides) => Deck(
  size: const ui.Size(12192000, 6858000),
  slides: slides,
  images: const {},
);

ShapeElement _button(ui.Rect box, SlideLink link, {double rotation = 0}) =>
    ShapeElement(
      box: box,
      rotation: rotation,
      geometry: const PresetGeometry('rect'),
      link: link,
    );

void main() {
  group('reading', () {
    test("PowerPoint's jumps, a slide, a web page; others do nothing", () {
      final s = _slideWith(
        [
          _shape(1, _jump('nextslide')),
          _shape(2, _jump('previousslide')),
          _shape(3, _jump('firstslide')),
          _shape(4, _jump('lastslide')),
          _shape(5, _jump('lastslideviewed')),
          _shape(6, _jump('endshow')),
          _shape(
            7,
            '<a:hlinkClick r:id="rId10" action="ppaction://hlinksldjump"/>',
          ),
          _shape(8, '<a:hlinkClick r:id="rId11"/>'),
          _shape(9, '<a:hlinkClick r:id="rId12"/>'), // a program: no
          _shape(
            10,
            '<a:hlinkClick r:id="" action="ppaction://macro?name=Go"/>',
          ),
          _shape(11, ''),
        ].join(),
      );
      expect(s.elements.map((e) => e.link).toList(), [
        const JumpLink(SlideJump.next),
        const JumpLink(SlideJump.previous),
        const JumpLink(SlideJump.first),
        const JumpLink(SlideJump.last),
        const JumpLink(SlideJump.lastViewed),
        const JumpLink(SlideJump.end),
        const SlideIndexLink(0),
        const WebLink('https://example.org/lesson'),
        null,
        null,
        null,
      ]);
    });

    test('a linked word, and a linked group', () {
      final s = _slideWith(
        '${_shape(1, '', text: '<p:txBody><a:bodyPr/><a:p><a:r><a:rPr lang="en-US"/>'
            '<a:t>Go </a:t></a:r><a:r><a:rPr lang="en-US">'
            '<a:hlinkClick r:id="rId11"/></a:rPr><a:t>here</a:t></a:r></a:p>'
            '</p:txBody>')}'
        '<p:grpSp><p:nvGrpSpPr><p:cNvPr id="20" name="G">${_jump('lastslide')}'
        '</p:cNvPr><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr>'
        '<a:xfrm><a:off x="0" y="0"/><a:ext cx="$_inch" cy="$_inch"/>'
        '<a:chOff x="0" y="0"/><a:chExt cx="$_inch" cy="$_inch"/></a:xfrm>'
        '</p:grpSpPr>${_shape(21, '')}</p:grpSp>',
      );
      final text = (s.elements[0] as ShapeElement).text!;
      expect(text.paragraphs.single.runs.map((r) => r.link).toList(), [
        null,
        const WebLink('https://example.org/lesson'),
      ]);
      expect(s.elements[1], isA<GroupElement>());
      expect(s.elements[1].link, const JumpLink(SlideJump.last));
    });
  });

  group('finding the link under a point', () {
    test('front-most first; a turned shape is hit where it is drawn', () {
      final slide = SlideModel(
        elements: [
          _button(
            const ui.Rect.fromLTWH(0, 0, 2000, 2000),
            const JumpLink(SlideJump.first),
          ),
          _button(
            const ui.Rect.fromLTWH(1000, 1000, 2000, 2000),
            const JumpLink(SlideJump.last),
          ),
          // A long thin bar turned 90°: it stands up, 1000 wide, 4000 high.
          _button(
            const ui.Rect.fromLTWH(10000, 5000, 4000, 1000),
            const SlideIndexLink(2),
            rotation: 90,
          ),
        ],
      );
      expect(
        linkAt(slide, const ui.Offset(500, 500)),
        const JumpLink(SlideJump.first),
      );
      expect(
        linkAt(slide, const ui.Offset(1500, 1500)),
        const JumpLink(SlideJump.last),
      );
      expect(linkAt(slide, const ui.Offset(5000, 5000)), isNull);
      // The bar's centre is (12000, 5500); turned, it reaches 2000 up and down.
      expect(
        linkAt(slide, const ui.Offset(12000, 3700)),
        const SlideIndexLink(2),
      );
      expect(
        linkAt(slide, const ui.Offset(10200, 5500)),
        isNull,
        reason: 'where it was before turning',
      );
      // A little room for fingers.
      expect(linkAt(slide, const ui.Offset(2050, 100)), isNull);
      expect(
        linkAt(slide, const ui.Offset(2050, 100), slop: 100),
        const JumpLink(SlideJump.first),
      );
    });

    test("a group's children first, then the group's own link", () {
      final slide = SlideModel(
        elements: [
          GroupElement(
            box: const ui.Rect.fromLTWH(1000, 1000, 2000, 2000),
            // The children's space is half as big: everything doubles.
            childBox: const ui.Rect.fromLTWH(0, 0, 1000, 1000),
            link: const JumpLink(SlideJump.end),
            children: [
              _button(
                const ui.Rect.fromLTWH(0, 0, 500, 500),
                const SlideIndexLink(1),
              ),
            ],
          ),
        ],
      );
      expect(
        linkAt(slide, const ui.Offset(1500, 1500)),
        const SlideIndexLink(1),
      );
      expect(
        linkAt(slide, const ui.Offset(2500, 2500)),
        const JumpLink(SlideJump.end),
      );
      expect(hasLinks(slide), isTrue);
      expect(hasLinks(const SlideModel(elements: [])), isFalse);
    });

    test('only the linked words of a text are a link', () {
      // The test font: every letter is as wide as the text is tall.
      const run = TextRun(text: 'Go ', sizePt: 72); // 72 pt = 914400 EMU
      const linked = TextRun(
        text: 'here',
        sizePt: 72,
        link: WebLink('https://x.org'),
      );
      final slide = SlideModel(
        elements: [
          ShapeElement(
            box: const ui.Rect.fromLTWH(0, 0, 20 * _emu, 2 * _emu),
            geometry: const PresetGeometry('rect'),
            text: const TextBody(
              props: BodyProps(insetsEmu: (0, 0, 0, 0)),
              paragraphs: [
                TextParagraph(runs: [run, linked]),
              ],
            ),
          ),
        ],
      );
      // "Go " takes three letters (an inch each); "here" the next four.
      expect(linkAt(slide, const ui.Offset(1.5 * _emu, 0.5 * _emu)), isNull);
      expect(
        linkAt(slide, const ui.Offset(4.5 * _emu, 0.5 * _emu)),
        const WebLink('https://x.org'),
      );
      expect(linkAt(slide, const ui.Offset(8.5 * _emu, 0.5 * _emu)), isNull);
      expect(
        linkAt(slide, const ui.Offset(4.5 * _emu, 1.8 * _emu)),
        isNull,
        reason: 'below the line',
      );
    });
  });

  group('the slide pane', () {
    // Slide 1: a button to the last slide, a web link, an "end show" button.
    // 800 x 600 pane: the 16:9 slide is 800 x 450, 75 from the top.
    final deck = _deck([
      SlideModel(
        elements: [
          _button(
            const ui.Rect.fromLTWH(0, 0, 2 * _emu, _emu),
            const JumpLink(SlideJump.last),
          ),
          _button(
            const ui.Rect.fromLTWH(4 * _emu, 0, 2 * _emu, _emu),
            const WebLink('https://example.org'),
          ),
          _button(
            const ui.Rect.fromLTWH(8 * _emu, 0, 2 * _emu, _emu),
            const JumpLink(SlideJump.end),
          ),
        ],
      ),
      const SlideModel(elements: []),
      SlideModel(
        elements: [
          _button(
            const ui.Rect.fromLTWH(0, 0, 2 * _emu, _emu),
            const JumpLink(SlideJump.lastViewed),
          ),
        ],
      ),
      const SlideModel(elements: []),
    ]);
    // A point of the slide (EMU) on the screen.
    ui.Offset onScreen(double x, double y) =>
        ui.Offset(x / 12192000 * 800, 75 + y / 6858000 * 450);
    final button = onScreen(_emu, _emu / 2);
    final web = onScreen(5.0 * _emu, _emu / 2);
    final end = onScreen(9.0 * _emu, _emu / 2);
    const empty = ui.Offset(400, 400);

    Future<
      ({
        SlideSession session,
        ToolController tools,
        List<String> opened,
        List<String> calls,
      })
    >
    pump(WidgetTester tester, {required bool clean}) async {
      final session = (await tester.runAsync(() async {
        final dir = await Directory.systemTemp.createTemp('links');
        final path = '${dir.path}/deck.pptx';
        await File(path).writeAsBytes(List.generate(100, (i) => i));
        return SlideSession.open(
          path,
          opener: (_) async => SlideDeck.of(deck),
          notes: MemoryPdfNotesStore(),
        );
      }))!;
      final tools = ToolController()..choose(Tool.pen);
      final opened = <String>[], calls = <String>[];
      tester.view.physicalSize = const ui.Size(800, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SlidePane(
              session: session,
              tools: tools,
              selection: Selection(),
              edits: EditRequests(),
              clean: clean,
              onToggleClean: () => calls.add('toggle'),
              onEndShow: () => calls.add('end'),
              openUrl: (url) async => opened.add(url),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return (session: session, tools: tools, opened: opened, calls: calls);
    }

    testWidgets('clean show: a tap goes on; a line is written, not a tap', (
      tester,
    ) async {
      final r = await pump(tester, clean: true);
      expect(find.byKey(const ValueKey('pdf-page-next')), findsNothing);
      expect(find.byKey(const ValueKey('slides-show-buttons')), findsOneWidget);
      await tester.tapAt(empty);
      await tester.pump();
      expect(r.session.current, 1);
      expect(r.session.content.items, isEmpty, reason: 'no dot from the pen');
      // A line with the pen: written, the slide stays.
      final g = await tester.startGesture(const ui.Offset(200, 300));
      await g.moveTo(const ui.Offset(300, 320));
      await g.moveTo(const ui.Offset(400, 300));
      await g.up();
      await tester.pump();
      expect(r.session.current, 1);
      expect(r.session.content.items, hasLength(1));
      // A touch held down too long is not a tap: it leaves a dot.
      final hold = await tester.createGesture();
      await hold.down(empty);
      await hold.up(timeStamp: const Duration(milliseconds: 700));
      await tester.pump();
      expect(r.session.current, 1);
      expect(r.session.content.items, hasLength(2));
      // Two fingers at once: not a tap either.
      final a = await tester.startGesture(
        const ui.Offset(300, 300),
        pointer: 7,
      );
      final b = await tester.startGesture(
        const ui.Offset(500, 300),
        pointer: 8,
      );
      await a.up();
      await b.up();
      await tester.pump();
      expect(r.session.current, 1);
      // The last slide stays the last.
      r.session.goTo(3);
      await tester.tapAt(empty);
      await tester.pump();
      expect(r.session.current, 3);
      // The faint button brings the buttons back.
      await tester.tap(find.byKey(const ValueKey('slides-show-buttons')));
      expect(r.calls, ['toggle']);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets("clean show: the slide's buttons and links work", (
      tester,
    ) async {
      final r = await pump(tester, clean: true);
      await tester.tapAt(web);
      await tester.pump();
      expect(r.opened, ['https://example.org']);
      expect(r.session.current, 0, reason: 'a link does not turn the slide');
      await tester.tapAt(end);
      expect(r.calls, ['end']);
      await tester.tapAt(button);
      await tester.pump();
      expect(r.session.current, 3, reason: 'to the last slide');
      r.session.goTo(2);
      await tester.pump();
      await tester.tapAt(button); // "last slide viewed": the 4th
      await tester.pump();
      expect(r.session.current, 3);
      expect(r.session.content.items, isEmpty);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets(
      'with the buttons: the pen writes on links; hand and select follow them',
      (tester) async {
        final r = await pump(tester, clean: false);
        expect(
          find.byKey(const ValueKey('slides-hide-buttons')),
          findsOneWidget,
        );
        await tester.tapAt(button);
        await tester.pump();
        expect(r.session.current, 0);
        expect(r.session.content.items, hasLength(1), reason: "the pen's dot");
        await tester.tapAt(empty);
        await tester.pump();
        expect(
          r.session.current,
          0,
          reason: 'a tap is a dot, not the next slide',
        );

        r.tools.choose(Tool.hand);
        await tester.tapAt(web);
        await tester.pump();
        expect(r.opened, ['https://example.org']);

        // The select tool: writing under the finger is chosen, not followed.
        r.tools.choose(Tool.select);
        await tester.tapAt(button);
        await tester.pump();
        expect(r.session.current, 0);
        r.session.content.clear();
        await tester.tapAt(button);
        await tester.pump();
        expect(r.session.current, 3);

        // The hide button.
        await tester.tap(find.byKey(const ValueKey('slides-hide-buttons')));
        expect(r.calls, ['toggle']);
        await tester.pump(const Duration(seconds: 2));
      },
    );

    testWidgets('a mouse click is a tap; the right button is not', (
      tester,
    ) async {
      final r = await pump(tester, clean: true);
      await tester.tapAt(empty, kind: PointerDeviceKind.mouse);
      await tester.pump();
      expect(r.session.current, 1);
      await tester.tapAt(
        empty,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await tester.pump();
      expect(r.session.current, 1);
      await tester.pump(const Duration(seconds: 2));
    });
  });
}
