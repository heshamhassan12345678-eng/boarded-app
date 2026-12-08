"""Makes the PowerPoint decks Boarded's slide reader is tested with.

    pip install -r tool/slides/requirements.txt
    python3 tool/slides/make_decks.py            # writes test/slides/data/*.pptx

The decks are committed, so the tests need no Python. Run this again only when a
deck should change. Each deck is small and covers one part of the reader; things
python-pptx cannot make are written into the XML directly (see `_xml`).
"""

import copy
import io
import os
import sys

from lxml import etree
from PIL import Image
from pptx import Presentation
from pptx.dml.color import RGBColor
from pptx.enum.dml import MSO_LINE_DASH_STYLE, MSO_THEME_COLOR
from pptx.enum.shapes import MSO_CONNECTOR, MSO_SHAPE
from pptx.enum.text import MSO_ANCHOR, PP_ALIGN
from pptx.oxml.ns import qn
from pptx.util import Emu, Pt

OUT = os.path.join(os.path.dirname(__file__), '..', '..', 'test', 'slides', 'data')
A = 'http://schemas.openxmlformats.org/drawingml/2006/main'

WIDE = (Emu(12192000), Emu(6858000))  # 16:9
FOUR_THREE = (Emu(9144000), Emu(6858000))
A4_PORTRAIT = (Emu(7560000), Emu(10692000))


def deck(size=WIDE):
    p = Presentation()
    p.slide_width, p.slide_height = size
    return p


def layout(p, name):
    return next(l for l in p.slide_layouts if l.name == name)


def _xml(fragment):
    """An element from DrawingML text (the `a:` prefix is declared here)."""
    return etree.fromstring(f'<root xmlns:a="{A}">{fragment}</root>')[0]


def png(colours, size=(64, 64)):
    """A PNG of four quadrants: top-left, top-right, bottom-left, bottom-right."""
    w, h = size
    img = Image.new('RGB', size)
    for i, c in enumerate(colours):
        x0, y0 = (i % 2) * w // 2, (i // 2) * h // 2
        img.paste(c, (x0, y0, x0 + w // 2, y0 + h // 2))
    out = io.BytesIO()
    img.save(out, 'PNG')
    out.seek(0)
    return out


def save(p, name):
    p.save(os.path.join(OUT, f'{name}.pptx'))
    print('wrote', name)


def text_deck():
    p = deck()
    s = p.slides.add_slide(layout(p, 'Title Slide'))
    s.shapes.title.text = 'Fractions'  # size from the master's title style
    s.placeholders[1].text = 'Week 3'

    s = p.slides.add_slide(layout(p, 'Title and Content'))
    s.shapes.title.text = 'Adding fractions'
    body = s.placeholders[1].text_frame
    body.text = 'Same denominator'
    for level, words in [(1, 'Add the tops'), (2, 'Keep the bottom'), (0, 'Different denominators')]:
        para = body.add_paragraph()
        para.text, para.level = words, level
    para = body.add_paragraph()
    for words, style in [('bold ', 'b'), ('italic ', 'i'), ('underline ', 'u'), ('strike ', 's'), ('red', 'c')]:
        r = para.add_run()
        r.text = words
        if style == 'b':
            r.font.bold = True
        elif style == 'i':
            r.font.italic = True
        elif style == 'u':
            r.font.underline = True
        elif style == 's':
            r._r.get_or_add_rPr().set('strike', 'sngStrike')
        else:
            r.font.color.rgb = RGBColor(0xC0, 0x00, 0x00)
    centred = body.add_paragraph()
    centred.text, centred.alignment = 'In the middle', PP_ALIGN.CENTER

    s = p.slides.add_slide(layout(p, 'Blank'))
    box = s.shapes.add_textbox(Emu(914400), Emu(914400), Emu(4572000), Emu(2286000))
    tf = box.text_frame
    tf.text = 'Third'
    for words in ['Fourth', 'Fifth']:
        tf.add_paragraph().text = words
    for para in tf.paragraphs:
        pPr = para._p.get_or_add_pPr()
        pPr.set('marL', '342900')
        pPr.set('indent', '-342900')
        pPr.append(_xml('<a:buAutoNum type="arabicPeriod" startAt="3"/>'))
    shrunk = s.shapes.add_textbox(Emu(6096000), Emu(914400), Emu(4572000), Emu(1143000))
    shrunk.text_frame.text = 'Shrunk to fit ' * 6
    shrunk.text_frame.word_wrap = True
    bodyPr = shrunk.text_frame._txBody.find(qn('a:bodyPr'))
    for child in list(bodyPr):
        bodyPr.remove(child)
    bodyPr.append(_xml('<a:normAutofit fontScale="62500" lnSpcReduction="20000"/>'))
    low = s.shapes.add_textbox(Emu(914400), Emu(4114800), Emu(4572000), Emu(2286000))
    low.text_frame.text = 'At the bottom'
    low.text_frame.vertical_anchor = MSO_ANCHOR.BOTTOM
    save(p, 'text')


def arabic_deck():
    p = deck()
    s = p.slides.add_slide(layout(p, 'Title and Content'))
    s.shapes.title.text = 'الكسور'
    body = s.placeholders[1].text_frame
    body.text = 'اجمع البسطين'
    body.add_paragraph().text = 'واترك المقام'
    for frame in (s.shapes.title.text_frame, body):
        for para in frame.paragraphs:
            para._p.get_or_add_pPr().set('rtl', '1')
            for r in para.runs:
                rPr = r._r.get_or_add_rPr()
                rPr.set('lang', 'ar-SA')
                rPr.append(_xml('<a:cs typeface="+mn-cs"/>'))
    save(p, 'arabic')


def shapes_deck():
    p = deck()
    s = p.slides.add_slide(layout(p, 'Blank'))
    x = Emu(457200)
    for kind, colour in [
        (MSO_SHAPE.RECTANGLE, (0xFF, 0x00, 0x00)),
        (MSO_SHAPE.OVAL, (0x00, 0x70, 0xC0)),
        (MSO_SHAPE.ROUNDED_RECTANGLE, (0x00, 0xB0, 0x50)),
        (MSO_SHAPE.RIGHT_ARROW, (0xFF, 0xC0, 0x00)),
        (MSO_SHAPE.STAR_5_POINT, (0x70, 0x30, 0xA0)),
        (MSO_SHAPE.RECTANGULAR_CALLOUT, (0xED, 0x7D, 0x31)),
    ]:
        sh = s.shapes.add_shape(kind, x, Emu(914400), Emu(1600200), Emu(1143000))
        sh.fill.solid()
        sh.fill.fore_color.rgb = RGBColor(*colour)
        sh.line.fill.background()  # no outline
        x += Emu(1828800)

    s = p.slides.add_slide(layout(p, 'Blank'))
    turned = s.shapes.add_shape(MSO_SHAPE.RIGHT_ARROW, Emu(914400), Emu(914400), Emu(2743200), Emu(914400))
    turned.rotation = 30
    turned._element.spPr.find(qn('a:xfrm')).set('flipH', '1')
    dashed = s.shapes.add_shape(MSO_SHAPE.RECTANGLE, Emu(4572000), Emu(914400), Emu(2286000), Emu(1371600))
    dashed.fill.background()
    dashed.line.width = Pt(2.25)
    dashed.line.color.rgb = RGBColor(0, 0, 0)
    dashed.line.dash_style = MSO_LINE_DASH_STYLE.DASH
    shaded = s.shapes.add_shape(MSO_SHAPE.RECTANGLE, Emu(7772400), Emu(914400), Emu(2743200), Emu(1371600))
    shaded.fill.gradient()
    shaded.fill.gradient_angle = 0
    stops = shaded.fill.gradient_stops
    stops[0].color.rgb, stops[0].position = RGBColor(0xFF, 0xFF, 0xFF), 0
    stops[1].color.rgb, stops[1].position = RGBColor(0x00, 0x00, 0xFF), 1.0
    arrow = s.shapes.add_connector(MSO_CONNECTOR.STRAIGHT, Emu(914400), Emu(4114800), Emu(5486400), Emu(4114800))
    arrow.line.width = Pt(3)
    arrow.line.color.rgb = RGBColor(0, 0, 0)
    arrow.line._get_or_add_ln().append(_xml('<a:tailEnd type="triangle"/>'))
    group = s.shapes.add_group_shape()
    for i in range(2):
        child = group.shapes.add_shape(
            MSO_SHAPE.OVAL, Emu(6400800 + i * 1371600), Emu(3657600), Emu(1143000), Emu(1143000)
        )
        child.fill.solid()
        child.fill.fore_color.rgb = RGBColor(0x00, 0x80, 0x00)
    save(p, 'shapes')


def pictures_deck():
    p = deck()
    s = p.slides.add_slide(layout(p, 'Blank'))
    four = [(255, 0, 0), (0, 255, 0), (0, 0, 255), (255, 255, 0)]
    s.shapes.add_picture(png(four), Emu(457200), Emu(457200), Emu(2743200), Emu(2743200))
    cropped = s.shapes.add_picture(png(four), Emu(3657600), Emu(457200), Emu(2743200), Emu(2743200))
    cropped.crop_left, cropped.crop_right = 0.1, 0.2
    photo = io.BytesIO()
    Image.new('RGB', (64, 48), (200, 120, 40)).save(photo, 'JPEG', quality=90)
    photo.seek(0)
    s.shapes.add_picture(photo, Emu(6858000), Emu(457200), Emu(2743200), Emu(2057400))
    big = png([(10, 10, 10), (250, 250, 250), (250, 250, 250), (10, 10, 10)], size=(5000, 4000))
    s.shapes.add_picture(big, Emu(457200), Emu(3657600), Emu(2286000), Emu(1828800))
    save(p, 'pictures')


def tables_deck():
    p = deck()
    s = p.slides.add_slide(layout(p, 'Title Only'))
    s.shapes.title.text = 'Fractions table'
    t = s.shapes.add_table(4, 3, Emu(914400), Emu(1828800), Emu(6858000), Emu(2743200)).table
    for r in range(4):
        for c in range(3):
            t.cell(r, c).text = f'{r + 1}/{c + 2}'
    t.cell(1, 0).merge(t.cell(1, 1))  # gridSpan 2
    t.cell(2, 2).merge(t.cell(3, 2))  # rowSpan 2
    own = t.cell(3, 0)
    own.fill.solid()
    own.fill.fore_color.rgb = RGBColor(0xFF, 0xFF, 0x00)
    save(p, 'tables')


def theme_deck():
    p = deck()
    l = layout(p, 'Title Only')
    bg = l.background.fill
    bg.gradient()
    bg.gradient_angle = 90
    bg.gradient_stops[0].color.rgb = RGBColor(0xFF, 0xFF, 0xFF)
    bg.gradient_stops[1].color.rgb = RGBColor(0xDD, 0xEE, 0xFF)
    s = p.slides.add_slide(l)
    s.shapes.title.text = 'Theme colours'
    for i, brightness in enumerate([0, -0.25, 0.4]):
        sh = s.shapes.add_shape(MSO_SHAPE.RECTANGLE, Emu(914400 + i * 2286000), Emu(2286000), Emu(1828800), Emu(1371600))
        sh.fill.solid()
        sh.fill.fore_color.theme_color = MSO_THEME_COLOR.ACCENT_1
        sh.fill.fore_color.brightness = brightness

    s = p.slides.add_slide(l)
    s.shapes.title.text = 'A picture behind'
    _, rid = s.part.get_or_add_image_part(png([(250, 230, 200)] * 4))
    cSld = s._element.find(qn('p:cSld'))
    bg_xml = etree.fromstring(
        '<p:bg xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" '
        f'xmlns:a="{A}" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        f'<p:bgPr><a:blipFill><a:blip r:embed="{rid}"/><a:stretch><a:fillRect/></a:stretch></a:blipFill>'
        '<a:effectLst/></p:bgPr></p:bg>'
    )
    cSld.insert(0, bg_xml)
    save(p, 'theme')


def hidden_deck():
    p = deck()
    for words in ['One', 'Two (hidden)', 'Three']:
        s = p.slides.add_slide(layout(p, 'Title Only'))
        s.shapes.title.text = words
    p.slides[1]._element.set('show', '0')
    save(p, 'hidden')


def sized_deck(name, size):
    p = deck(size)
    s = p.slides.add_slide(layout(p, 'Title Slide'))
    s.shapes.title.text = name
    p.slides.add_slide(layout(p, 'Blank'))
    save(p, name)


def main():
    os.makedirs(OUT, exist_ok=True)
    text_deck()
    arabic_deck()
    shapes_deck()
    pictures_deck()
    tables_deck()
    theme_deck()
    hidden_deck()
    sized_deck('sizes-4x3', FOUR_THREE)
    sized_deck('sizes-a4-portrait', A4_PORTRAIT)
    return 0


if __name__ == '__main__':
    sys.exit(main())
